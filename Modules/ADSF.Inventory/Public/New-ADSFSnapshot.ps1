function New-ADSFSnapshot {
    <#
    .SYNOPSIS
        Collecte le domaine de la session en lecture seule et écrit son snapshot.
    .DESCRIPTION
        Exige une session ouverte par Enter-ADSFMission. Lit la topologie (Get-ADSFTopology),
        puis lance les collections dans l'ordre de Get-ADSFCollection et écrit, dans
        <dossier de session>\Snapshot\<SnapshotId>\ :
          <collection>.ndjson  un enregistrement par ligne :
                               {"Type":...,"Id":...,"Forest":...,"Domain":...,"Data":{...}},
                               lignes triées par type puis par Id ;
          manifest.json        version de schéma, identifiant, client, mission, forêt, domaine,
                               DC, compte, profil, périmètre, dates et, pour chaque collection :
                               fichier, statut, cause, nombre d'objets, durée, empreinte SHA-256.
        La fin de collecte est journalisée avec l'empreinte du manifeste : Test-ADSFSnapshot
        -LogPath détecte ainsi un snapshot réécrit avec son manifeste.

        Statut d'une collection : Collected ; Partial (lue en partie, cause indiquée) ;
        NotEvaluated (illisible : droit manquant, conteneur ou SYSVOL inaccessible, cause
        indiquée, erreur non bloquante ADSF.INV.001) ; Skipped (non demandée). Sans topologie,
        rien n'est collecté et ADSF.DISC.001 est levée.

        Périmètre : avec Mission.Scope.OUs, les OU, comptes, groupes, liens de GPO et ACL d'OU
        sont lus sous ces OU. Le domaine, la forêt, l'OU des contrôleurs de domaine et les
        identités privilégiées bien connues sont toujours lus. Aucun attribut de secret n'est
        demandé ; la SACL n'est pas lue ; un cpassword du SYSVOL est signalé, jamais copié.
    .PARAMETER Collection
        Collections à lancer ; par défaut, toutes.
    .EXAMPLE
        Enter-ADSFMission -Client 'ClientA' -Credential (Get-Credential 'CORP\audit')
        New-ADSFSnapshot
    .EXAMPLE
        New-ADSFSnapshot -Collection 'users', 'groups' | Select-Object -ExpandProperty Collections
    .OUTPUTS
        ADSF.Snapshot
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType('ADSF.Snapshot')]
    param(
        [ValidateSet('topology', 'trusts', 'passwordpolicies', 'ous', 'users', 'computers', 'groups', 'serviceaccounts',
            'gpos', 'gpolinks', 'sysvol', 'acls', 'permissions', 'tier0hints')]
        [string[]]$Collection
    )

    $context = Get-ADSFContext -ErrorAction SilentlyContinue
    if ($null -eq $context -or [string]::IsNullOrEmpty([string]$context.OutputPath)) {
        $record = New-ADSFErrorRecord -Code 'ADSF.CORE.003'
        $PSCmdlet.ThrowTerminatingError($record)
    }

    $snapshotId = New-ADSFSnapshotId
    $snapshotPath = Join-Path -Path (Join-Path -Path ([string]$context.OutputPath) -ChildPath $script:SnapshotFolderName) -ChildPath $snapshotId
    $selected = @($script:Collections | Where-Object -FilterScript { $null -eq $Collection -or @($Collection) -contains $_.Name })
    if (-not $PSCmdlet.ShouldProcess($snapshotPath, $script:Strings.ShouldProcessSnapshot)) {
        return
    }

    $startedAt = Get-ADSFUtcTimestamp
    $scopeOUs = @()
    $mission = Get-ADSFRawValue -InputObject $context -Name 'Mission'
    $configuredOUs = Get-ADSFRawValue -InputObject (Get-ADSFRawValue -InputObject $mission -Name 'Scope') -Name 'OUs'
    if ($null -ne $configuredOUs) {
        $scopeOUs = @($configuredOUs | Where-Object -FilterScript { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object -Process { [string]$_ })
    }
    Write-ADSFLog -Module 'ADSF.Inventory' -Action 'Inventory.Start' -Message ($script:Strings.SnapshotStart -f $snapshotId, $selected.Count, $context.Server) -Data ([ordered]@{
            SnapshotId  = $snapshotId
            Collections = @($selected | ForEach-Object -Process { $_.Name })
            ScopeOUs    = $scopeOUs
        })

    # Sans try, une erreur levée par Get-ADSFTopology ne terminerait que cette instruction.
    try {
        $topology = Get-ADSFTopology -Context $context
    }
    catch {
        $PSCmdlet.ThrowTerminatingError($_)
    }
    $schemaAttributes = @{}
    foreach ($name in @($topology.SchemaAttributes)) {
        $schemaAttributes[[string]$name] = $true
    }
    $state = @{
        Server                     = [string]$topology.Server
        Forest                     = [string]$topology.Forest
        Domain                     = [string]$topology.Domain
        DomainDN                   = [string]$topology.DomainDistinguishedName
        DomainSid                  = [string]$topology.DomainSid
        ForestRootSid              = [string]$topology.ForestRootDomainSid
        ConfigNC                   = [string]$topology.ConfigurationNamingContext
        SchemaNC                   = [string]$topology.SchemaNamingContext
        DomainControllersContainer = [string]$topology.DomainControllersContainer
        ScopeOUs                   = $scopeOUs
        WellKnown                  = Get-ADSFWellKnownSidMap -DomainSid ([string]$topology.DomainSid) -ForestRootDomainSid ([string]$topology.ForestRootDomainSid)
        SchemaAttributes           = $schemaAttributes
        Topology                   = $topology
        Partial                    = $null
    }

    $null = New-Item -Path $snapshotPath -ItemType Directory -Force -WhatIf:$false -Confirm:$false
    $results = [System.Collections.Generic.List[object]]::new()
    foreach ($definition in $script:Collections) {
        $entry = [ordered]@{
            Name        = $definition.Name
            File        = $null
            Status      = 'Skipped'
            Cause       = $null
            RecordCount = 0
            RecordTypes = [ordered]@{}
            DurationMs  = 0
            Sha256      = $null
        }
        if ($selected -notcontains $definition) {
            $results.Add($entry)
            continue
        }
        $state.Partial = $null
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        try {
            $records = @(& $definition.Function -State $state)
            $file = '{0}.ndjson' -f $definition.Name
            $written = Write-ADSFCollectionFile -Path (Join-Path -Path $snapshotPath -ChildPath $file) -Records $records
            $entry.File = $file
            $entry.RecordCount = $written.Count
            $entry.RecordTypes = $written.Types
            $entry.Sha256 = $written.Sha256
            $entry.Status = 'Collected'
            if (-not [string]::IsNullOrEmpty([string]$state.Partial)) {
                $entry.Status = 'Partial'
                $entry.Cause = [string]$state.Partial
            }
            $watch.Stop()
            $entry.DurationMs = [long]$watch.ElapsedMilliseconds
            $level = 'Info'
            if ($entry.Status -eq 'Partial') {
                $level = 'Warning'
            }
            Write-ADSFLog -Level $level -Module 'ADSF.Inventory' -Action 'Inventory.Collection' -Message ($script:Strings.CollectionDone -f $definition.Name, $entry.Status, $entry.RecordCount, $entry.DurationMs) -Data ([ordered]@{
                    SnapshotId  = $snapshotId
                    Collection  = $definition.Name
                    Status      = $entry.Status
                    RecordCount = $entry.RecordCount
                    Sha256      = $entry.Sha256
                })
        }
        catch {
            $watch.Stop()
            $entry.Status = 'NotEvaluated'
            $entry.Cause = $_.Exception.Message
            $entry.DurationMs = [long]$watch.ElapsedMilliseconds
            Write-ADSFLog -Level Error -Module 'ADSF.Inventory' -Action 'Inventory.Collection' -Message ($script:Strings.CollectionNotEvaluated -f $definition.Name, $entry.Cause) -Data ([ordered]@{
                    SnapshotId = $snapshotId
                    Collection = $definition.Name
                    Status     = 'NotEvaluated'
                    Code       = 'ADSF.INV.001'
                })
            $record = New-ADSFErrorRecord -Code 'ADSF.INV.001' -MessageData @($definition.Name, $entry.Cause) -TargetObject $definition.Name -Exception $_.Exception
            $PSCmdlet.WriteError($record)
        }
        $results.Add($entry)
    }

    $status = 'Complete'
    if (@($results | Where-Object -FilterScript { $_.Status -eq 'Partial' -or $_.Status -eq 'NotEvaluated' }).Count -gt 0) {
        $status = 'Partial'
    }
    $frameworkVersion = $null
    if ($null -ne $ExecutionContext.SessionState.Module) {
        $frameworkVersion = $ExecutionContext.SessionState.Module.Version.ToString()
    }
    $account = Get-ADSFRawValue -InputObject $context -Name 'Account'
    $manifest = [ordered]@{
        SchemaVersion    = $script:SnapshotSchemaVersion
        SnapshotId       = $snapshotId
        RunId            = [string]$context.RunId
        Client           = [string]$context.Client
        Mission          = [string]$context.MissionReference
        Forest           = $state.Forest
        Domain           = $state.Domain
        DomainSid        = $state.DomainSid
        Server           = $state.Server
        Account          = $(if ($null -ne $account) { [string](Get-ADSFRawValue -InputObject $account -Name 'SamAccountName') } else { $null })
        ExecutionProfile = [string](Get-ADSFRawValue -InputObject $context -Name 'ExecutionProfile')
        ScopeOUs         = $scopeOUs
        FrameworkVersion = $frameworkVersion
        StartedAt        = $startedAt
        CompletedAt      = Get-ADSFUtcTimestamp
        Status           = $status
        Collections      = $results.ToArray()
    }
    $manifestPath = Join-Path -Path $snapshotPath -ChildPath $script:ManifestFileName
    Write-ADSFInventoryJsonFile -Path $manifestPath -InputObject $manifest
    $manifestSha256 = Get-ADSFFileSha256 -Path $manifestPath

    $level = 'Info'
    if ($status -ne 'Complete') {
        $level = 'Warning'
    }
    $total = (@($results | ForEach-Object -Process { [long]$_.RecordCount }) | Measure-Object -Sum).Sum
    Write-ADSFLog -Level $level -Module 'ADSF.Inventory' -Action 'Inventory.Complete' -Message ($script:Strings.SnapshotComplete -f $snapshotId, $total, $status, $manifestSha256) -Target $snapshotPath -Data ([ordered]@{
            SnapshotId     = $snapshotId
            Status         = $status
            ManifestSha256 = $manifestSha256
        })

    # Objets plutôt que dictionnaires : affichage en tableau, Compare-Object -Property et accès
    # identiques à ceux du manifeste relu par Import-ADSFSnapshot -Manifest.
    $result = [pscustomobject]$manifest
    $result.Collections = @($results | ForEach-Object -Process {
            $item = [pscustomobject]$_
            $item.RecordTypes = [pscustomobject]$_.RecordTypes
            $item.PSObject.TypeNames.Insert(0, 'ADSF.SnapshotCollection')
            $item
        })
    $result.PSObject.TypeNames.Insert(0, 'ADSF.Snapshot')
    $result | Add-Member -MemberType NoteProperty -Name 'Path' -Value $snapshotPath
    $result | Add-Member -MemberType NoteProperty -Name 'ManifestPath' -Value $manifestPath
    $result | Add-Member -MemberType NoteProperty -Name 'ManifestSha256' -Value $manifestSha256
    return $result
}
