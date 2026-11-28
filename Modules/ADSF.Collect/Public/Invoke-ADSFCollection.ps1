function Invoke-ADSFCollection {
    <#
    .SYNOPSIS
        Collecte l'annuaire en lecture seule et écrit l'instantané de la session de mission.
    .DESCRIPTION
        Exige une session ouverte par Enter-ADSFMission. Lit le RootDSE et le domaine du DC de
        la session, détecte les attributs facultatifs du schéma (LAPS, RBCD, Key Credential,
        gMSA), puis lance les collecteurs dans l'ordre de Get-ADSFCollector.

        Résultat, dans le dossier de la session :
          snapshot.ndjson  un enregistrement JSON par ligne : {"Type":...,"Id":...,"Data":{...}} ;
          snapshot.json    manifeste : identifiant, client, mission, domaine, DC, périmètre,
                           état et durée de chaque collecteur, comptes par type, nombre de
                           lignes et empreinte SHA-256 du fichier de données.
        La fin de collecte est journalisée avec l'empreinte : le journal chaîné atteste
        l'instantané (Test-ADSFSnapshotIntegrity -LogPath).

        Périmètre : si la fiche de mission limite Mission.Scope.OUs, les OU, utilisateurs,
        ordinateurs, groupes et ACL d'OU sont lus sous ces OU seulement. Les objets de niveau
        domaine et forêt, l'OU des contrôleurs de domaine et les identités privilégiées bien
        connues sont toujours collectés : ils forment le Tier 0.

        Un collecteur en échec (droits insuffisants, conteneur absent) produit l'erreur non
        bloquante ADSF.COL.002 ; les autres continuent et l'instantané a le statut Partial.
        Aucun attribut de secret n'est demandé : ni mot de passe, ni mot de passe LAPS ou gMSA,
        ni clé BitLocker. La SACL des objets n'est pas lue.
    .PARAMETER Collector
        Collecteurs à lancer ; par défaut, tous.
    .PARAMETER Force
        Remplace l'instantané déjà présent dans la session.
    .EXAMPLE
        Enter-ADSFMission -Client 'ClientA' -Credential (Get-Credential 'CORP\audit')
        Invoke-ADSFCollection
    .EXAMPLE
        Invoke-ADSFCollection -Collector 'Domain', 'Users', 'Groups' -Force
    .OUTPUTS
        ADSF.Snapshot
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType('ADSF.Snapshot')]
    param(
        [ValidateSet('Forest', 'Domain', 'DomainControllers', 'Trusts', 'PasswordPolicies', 'OrganizationalUnits', 'Users',
            'Computers', 'Groups', 'ServiceAccounts', 'GroupPolicies', 'Sites', 'Acl')]
        [string[]]$Collector,

        [switch]$Force
    )

    $context = Get-ADSFContext -ErrorAction SilentlyContinue
    if ($null -eq $context -or [string]::IsNullOrEmpty([string]$context.OutputPath)) {
        $record = New-ADSFErrorRecord -Code 'ADSF.CORE.003'
        $PSCmdlet.ThrowTerminatingError($record)
    }

    $dataPath = Join-Path -Path $context.OutputPath -ChildPath $script:SnapshotFileName
    $manifestPath = Join-Path -Path $context.OutputPath -ChildPath $script:ManifestFileName
    if (-not $Force -and ((Test-Path -LiteralPath $dataPath) -or (Test-Path -LiteralPath $manifestPath))) {
        $record = New-ADSFErrorRecord -Code 'ADSF.COL.003' -MessageData @($manifestPath) -TargetObject $manifestPath
        $PSCmdlet.ThrowTerminatingError($record)
    }

    $selected = @($script:Collectors | Where-Object -FilterScript { $null -eq $Collector -or @($Collector) -contains $_.Name })
    if (-not $PSCmdlet.ShouldProcess($dataPath, $script:Strings.ShouldProcessCollect)) {
        return
    }

    $snapshotId = New-ADSFSnapshotId
    $startedAt = Get-ADSFUtcTimestamp
    $server = [string]$context.Server
    $scopeOUs = @()
    $mission = Get-ADSFRawValue -InputObject $context -Name 'Mission'
    $scope = Get-ADSFRawValue -InputObject $mission -Name 'Scope'
    $configuredOUs = Get-ADSFRawValue -InputObject $scope -Name 'OUs'
    if ($null -ne $configuredOUs) {
        $scopeOUs = @($configuredOUs | Where-Object -FilterScript { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object -Process { [string]$_ })
    }

    Write-ADSFLog -Module 'ADSF.Collect' -Action 'Collect.Start' -Message ($script:Strings.CollectStart -f $snapshotId, $selected.Count, $server) -Data ([ordered]@{
            SnapshotId = $snapshotId
            Collectors = @($selected | ForEach-Object -Process { $_.Name })
            Server     = $server
            ScopeOUs   = $scopeOUs
        })
    if ($scopeOUs.Count -gt 0) {
        Write-ADSFLog -Module 'ADSF.Collect' -Action 'Collect.Scope' -Message ($script:Strings.CollectScope -f ($scopeOUs -join ' ; '))
    }

    # Lecture préalable : sans RootDSE ni domaine, aucun collecteur ne peut fonctionner.
    try {
        Assert-ADSFCollectDirectoryModule
        $rootDse = Get-ADSFCollectRootDse -Server $server
        $domain = Get-ADSFCollectDomain -Server $server
        $schemaNC = [string](Get-ADSFRawScalar -InputObject $rootDse -Name 'schemaNamingContext')
        $probe = '(|{0})' -f (@($script:OptionalSchemaAttributes | ForEach-Object -Process { '(lDAPDisplayName={0})' -f $_ }) -join '')
        $schemaAttributes = @{}
        foreach ($attribute in Get-ADSFCollectObject -SearchBase $schemaNC -SearchScope OneLevel -LDAPFilter $probe -Properties @('lDAPDisplayName') -Server $server) {
            $displayName = [string](Get-ADSFRawScalar -InputObject $attribute -Name 'lDAPDisplayName')
            if (-not [string]::IsNullOrEmpty($displayName)) {
                $schemaAttributes[$displayName] = $true
            }
        }
    }
    catch {
        Write-ADSFLog -Level Error -Module 'ADSF.Collect' -Action 'Collect.Failed' -Message $_.Exception.Message -Data ([ordered]@{ SnapshotId = $snapshotId })
        $record = New-ADSFErrorRecord -Code 'ADSF.COL.001' -MessageData @($server, $_.Exception.Message) -TargetObject $server -Exception $_.Exception
        $PSCmdlet.ThrowTerminatingError($record)
    }

    $domainSid = [string]$context.DomainSid
    $forestRootSid = [string](Get-ADSFRawValue -InputObject $context -Name 'ForestRootDomainSid')
    $state = @{
        Server                     = $server
        DomainDN                   = [string]$context.DomainDistinguishedName
        DomainSid                  = $domainSid
        ForestRootSid              = $forestRootSid
        ConfigNC                   = [string](Get-ADSFRawScalar -InputObject $rootDse -Name 'configurationNamingContext')
        SchemaNC                   = $schemaNC
        RootDse                    = $rootDse
        Domain                     = $domain
        DomainControllersContainer = [string](Get-ADSFRawScalar -InputObject $domain -Name 'DomainControllersContainer')
        ScopeOUs                   = $scopeOUs
        WellKnown                  = Get-ADSFWellKnownSidMap -DomainSid $domainSid -ForestRootDomainSid $forestRootSid
        SchemaAttributes           = $schemaAttributes
    }

    $temporaryPath = $dataPath + '.tmp'
    $counts = @{}
    $lineCount = 0
    $collectorResults = [System.Collections.Generic.List[object]]::new()
    $writer = New-Object -TypeName System.IO.StreamWriter -ArgumentList $temporaryPath, $false, $script:Utf8NoBom
    $writer.NewLine = "`n"
    try {
        foreach ($definition in $script:Collectors) {
            if ($selected -notcontains $definition) {
                $collectorResults.Add([ordered]@{ Name = $definition.Name; Status = 'Skipped'; RecordCount = 0; DurationMs = 0; Code = $null; Message = $null })
                continue
            }
            $watch = [System.Diagnostics.Stopwatch]::StartNew()
            try {
                $records = @(& $definition.Function -State $state)
                foreach ($item in $records) {
                    $writer.WriteLine((ConvertTo-Json -InputObject $item -Compress -Depth 8))
                    $lineCount++
                    $type = [string]$item.Type
                    if ($counts.ContainsKey($type)) {
                        $counts[$type]++
                    }
                    else {
                        $counts[$type] = 1
                    }
                }
                $watch.Stop()
                $collectorResults.Add([ordered]@{ Name = $definition.Name; Status = 'Success'; RecordCount = $records.Count; DurationMs = [long]$watch.ElapsedMilliseconds; Code = $null; Message = $null })
                Write-ADSFLog -Module 'ADSF.Collect' -Action 'Collect.Collector' -Message ($script:Strings.CollectorDone -f $definition.Name, $records.Count, [long]$watch.ElapsedMilliseconds) -Data ([ordered]@{
                        SnapshotId  = $snapshotId
                        Collector   = $definition.Name
                        RecordCount = $records.Count
                    })
            }
            catch {
                $watch.Stop()
                $message = $_.Exception.Message
                $collectorResults.Add([ordered]@{ Name = $definition.Name; Status = 'Failed'; RecordCount = 0; DurationMs = [long]$watch.ElapsedMilliseconds; Code = 'ADSF.COL.002'; Message = $message })
                Write-ADSFLog -Level Error -Module 'ADSF.Collect' -Action 'Collect.Collector' -Message ($script:Strings.CollectorFailed -f $definition.Name, $message) -Data ([ordered]@{
                        SnapshotId = $snapshotId
                        Collector  = $definition.Name
                        Code       = 'ADSF.COL.002'
                    })
                $record = New-ADSFErrorRecord -Code 'ADSF.COL.002' -MessageData @($definition.Name, $message) -TargetObject $definition.Name -Exception $_.Exception
                $PSCmdlet.WriteError($record)
            }
        }
    }
    finally {
        $writer.Dispose()
    }

    foreach ($existing in @($dataPath, $manifestPath)) {
        if (Test-Path -LiteralPath $existing) {
            Remove-Item -LiteralPath $existing -Force -Confirm:$false -WhatIf:$false
        }
    }
    Move-Item -LiteralPath $temporaryPath -Destination $dataPath -Confirm:$false -WhatIf:$false
    $sha256 = Get-ADSFFileSha256 -Path $dataPath

    $status = 'Complete'
    if (@($collectorResults | Where-Object -FilterScript { $_.Status -eq 'Failed' }).Count -gt 0) {
        $status = 'Partial'
    }
    $recordCounts = [ordered]@{}
    foreach ($type in @($counts.Keys | Sort-Object)) {
        $recordCounts[$type] = $counts[$type]
    }
    $frameworkVersion = $null
    $module = $ExecutionContext.SessionState.Module
    if ($null -ne $module) {
        $frameworkVersion = $module.Version.ToString()
    }

    $manifest = [ordered]@{
        FormatVersion    = $script:SnapshotFormatVersion
        SnapshotId       = $snapshotId
        RunId            = [string]$context.RunId
        Client           = [string]$context.Client
        Mission          = [string]$context.MissionReference
        Domain           = [string]$context.Domain
        DomainSid        = $domainSid
        Server           = $server
        Account          = $(if ($null -ne $context.Account) { [string]$context.Account.SamAccountName } else { $null })
        ScopeOUs         = $scopeOUs
        FrameworkVersion = $frameworkVersion
        StartedAt        = $startedAt
        CompletedAt      = Get-ADSFUtcTimestamp
        Status           = $status
        Collectors       = $collectorResults.ToArray()
        RecordCounts     = $recordCounts
        DataFile         = $script:SnapshotFileName
        LineCount        = $lineCount
        Sha256           = $sha256
    }
    Write-ADSFCollectJsonFile -Path $manifestPath -InputObject $manifest

    $level = 'Info'
    if ($status -ne 'Complete') {
        $level = 'Warning'
    }
    Write-ADSFLog -Level $level -Module 'ADSF.Collect' -Action 'Collect.Complete' -Message ($script:Strings.CollectComplete -f $snapshotId, $lineCount, $status, $sha256) -Target $dataPath -Data ([ordered]@{
            SnapshotId = $snapshotId
            Status     = $status
            LineCount  = $lineCount
            Sha256     = $sha256
        })

    $result = [pscustomobject]$manifest
    $result.PSObject.TypeNames.Insert(0, 'ADSF.Snapshot')
    $result | Add-Member -MemberType NoteProperty -Name 'Path' -Value $dataPath
    $result | Add-Member -MemberType NoteProperty -Name 'ManifestPath' -Value $manifestPath
    return $result
}
