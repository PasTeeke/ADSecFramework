function Enter-ADSFMission {
    <#
    .SYNOPSIS
        Ouvre une session de travail sur la mission d'un client.
    .DESCRIPTION
        Charge le profil client, crée le dossier de session
        <OutputRoot>\<Client>\<Mission>\<RunId>, ouvre le journal chaîné, puis exécute dans
        l'ordre les contrôles suivants, chacun journalisé :
          1. Intégrité du framework : compromise ou non vérifiable, les modes d'écriture sont
             refusés (ADSF.CORE.020 / 021) ; en lecture, simple avertissement.
          2. Dates : hors de la période de mission, les modes du profil Privilégié sont refusés
             (ADSF.CORE.010) ; l'audit et la simulation continuent avec un avertissement.
          3. Profil : profil demandé supérieur à celui de la fiche (ADSF.CORE.015), profil
             Privilégié sans référence d'autorisation (ADSF.CORE.011), mode Preparation, Apply ou
             Verify en profil Standard (ADSF.CORE.012) : refus.
          4. Annuaire : DC joignable, lecture du domaine et de la forêt (ADSF.CORE.002).
          5. Périmètre : domaine hors de Mission.Scope.Domains, refus (ADSF.CORE.013).
          6. Moindre privilège : compte membre d'un groupe privilégié en profil Standard, ou
             compte non administrateur en profil Privilégié : avertissement.
          7. Machine : profil Privilégié hors poste d'administration Tier 0 ou DC du client :
             refus sans -AcknowledgeUntrustedHost (ADSF.CORE.014) ; avec, avertissement et
             acquittement journalisé, sauf si Security.PawEnforcement vaut Block.
          8. Sessions précédentes restées ouvertes : avertissement.
        Si un contrôle échoue, le journal est fermé et l'erreur du premier échec est levée ;
        la liste complète des contrôles est dans TargetObject de l'erreur et dans le journal.
        Avec -WhatIf, les contrôles sont exécutés sans rien créer ni ouvrir.
    .PARAMETER Client
        Nom du client (profil <ProfilesPath>\<Client>.psd1).
    .PARAMETER ProfilePath
        Chemin explicite du profil client.
    .PARAMETER Mode
        Audit (défaut), Simulation, Verify, Preparation ou Apply.
    .PARAMETER ExecutionProfile
        Standard (défaut) ou Privileged.
    .PARAMETER Server
        Contrôleur de domaine à utiliser ; sinon PreferredDC du profil, sinon découverte.
    .PARAMETER Credential
        Identifiants du compte fourni par le client. Gardés en mémoire pour la session, jamais écrits.
    .PARAMETER AcknowledgeUntrustedHost
        Acquitte l'usage du profil Privilégié depuis une machine non approuvée, après accord écrit du client.
    .PARAMETER SettingsPath
        Fichier de paramètres à utiliser.
    .EXAMPLE
        Enter-ADSFMission -Client 'ClientA' -Credential (Get-Credential 'CORP\audit.presta')
    .EXAMPLE
        Enter-ADSFMission -Client 'ClientA' -Mode Apply -ExecutionProfile Privileged
    .OUTPUTS
        ADSF.Context
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low', DefaultParameterSetName = 'Client')]
    [OutputType('ADSF.Context')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Client', Position = 0)]
        [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$')]
        [string]$Client,

        [Parameter(Mandatory, ParameterSetName = 'Path')]
        [string]$ProfilePath,

        [ValidateSet('Audit', 'Simulation', 'Verify', 'Preparation', 'Apply')]
        [string]$Mode = 'Audit',

        [ValidateSet('Standard', 'Privileged')]
        [string]$ExecutionProfile = 'Standard',

        [string]$Server,

        [System.Management.Automation.PSCredential]
        [System.Management.Automation.Credential()]
        $Credential = [System.Management.Automation.PSCredential]::Empty,

        [switch]$AcknowledgeUntrustedHost,

        [string]$SettingsPath
    )

    if ($null -ne $script:ADSFContext) {
        $record = New-ADSFErrorRecord -Code 'ADSF.CORE.004' -MessageData @($script:ADSFContext.RunId)
        $PSCmdlet.ThrowTerminatingError($record)
    }

    try {
        $settingParameters = @{}
        if (-not [string]::IsNullOrEmpty($SettingsPath)) {
            $settingParameters['Path'] = $SettingsPath
        }
        $settings = Get-ADSFSetting @settingParameters
        if ($PSCmdlet.ParameterSetName -eq 'Client') {
            $clientProfile = Get-ADSFClientProfile -Client $Client -Settings $settings
        }
        else {
            $clientProfile = Get-ADSFClientProfile -Path $ProfilePath -Settings $settings
        }
    }
    catch {
        $PSCmdlet.ThrowTerminatingError($_)
    }

    $mission = $clientProfile.Mission
    $runId = New-ADSFIdentifier -Prefix 'RUN'
    $missionPath = Join-Path -Path (Join-Path -Path $settings.OutputRoot -ChildPath $clientProfile.Client) -ChildPath $mission.Reference
    $runPath = Join-Path -Path $missionPath -ChildPath $runId
    $logPath = Join-Path -Path $runPath -ChildPath 'adsf.log.jsonl'
    $isWriteMode = $script:WriteModes -contains $Mode
    $isPrivilegedMode = $script:PrivilegedModes -contains $Mode
    $culture = [System.Globalization.CultureInfo]::InvariantCulture

    $createOutput = $PSCmdlet.ShouldProcess($runPath, $script:Strings.ShouldProcessEnter)
    if ($createOutput) {
        $null = New-Item -Path $runPath -ItemType Directory -Force -ErrorAction Stop
        $missionInfo = [ordered]@{
            Client        = $clientProfile.Client
            Reference     = $mission.Reference
            Mandate       = $mission.Mandate
            StartDate     = $mission.StartDate.ToString('yyyy-MM-dd', $culture)
            EndDate       = $mission.EndDate.ToString('yyyy-MM-dd', $culture)
            RetentionDays = $mission.RetentionDays
            ProfileHash   = $clientProfile.FileHash
            UpdatedAt     = Get-ADSFUtcTimestamp
        }
        Write-ADSFJsonFile -Path (Join-Path -Path $missionPath -ChildPath 'mission.json') -InputObject $missionInfo
        $logParameters = @{
            RunId          = $runId
            Path           = $logPath
            Client         = $clientProfile.Client
            Mission        = $mission.Reference
            MinimumLevel   = [string]$settings.Logging['MinimumLevel']
            EnableEventLog = [bool]$settings.Logging['EnableEventLog']
            Confirm        = $false
        }
        $null = Start-ADSFLogSession @logParameters
        Write-ADSFLog -Module 'ADSF.Core' -Action 'Mission.Enter.Start' -Message ('Mode {0}, profil {1}' -f $Mode, $ExecutionProfile) -Data ([ordered]@{
                Mode             = $Mode
                ExecutionProfile = $ExecutionProfile
                ProfilePath      = $clientProfile.Path
                ProfileHash      = $clientProfile.FileHash
                SettingsPath     = $settings.SourcePath
                HasCredential    = ($Credential -ne [System.Management.Automation.PSCredential]::Empty)
            })
    }

    $checks = [System.Collections.Generic.List[object]]::new()

    # 1. Intégrité du framework
    $integrity = Test-ADSFIntegrity
    if ($integrity.Status -eq 'Pass') {
        $result = New-ADSFValidationResult -Name 'FrameworkIntegrity' -Status 'Pass' -Message ($script:Strings.CheckIntegrityOk -f $integrity.Message) -Target $integrity.Target
    }
    elseif ($integrity.Status -eq 'Fail') {
        $status = 'Warn'
        if ($isWriteMode) { $status = 'Fail' }
        $result = New-ADSFValidationResult -Name 'FrameworkIntegrity' -Status $status -Message ($script:Strings.CheckIntegrityBroken -f $integrity.Message) -Target $integrity.Target -Code 'ADSF.CORE.020' -Errors $integrity.Errors
    }
    else {
        $status = 'Warn'
        if ($isWriteMode -and [bool]$settings.Security['RequireIntegrityForWrite']) { $status = 'Fail' }
        $result = New-ADSFValidationResult -Name 'FrameworkIntegrity' -Status $status -Message ($script:Strings.CheckIntegrityUnverified -f $integrity.Message) -Target $integrity.Target -Code 'ADSF.CORE.021'
    }
    Add-ADSFCheckResult -Checks $checks -Result $result

    # 2. Dates de mission
    $today = (Get-Date).Date
    $start = $mission.StartDate.ToString('yyyy-MM-dd', $culture)
    $end = $mission.EndDate.ToString('yyyy-MM-dd', $culture)
    if ($today -ge $mission.StartDate.Date -and $today -le $mission.EndDate.Date) {
        $result = New-ADSFValidationResult -Name 'MissionDates' -Status 'Pass' -Message ($script:Strings.CheckDatesOk -f $start, $end)
    }
    else {
        $status = 'Warn'
        if ($isPrivilegedMode -or $ExecutionProfile -eq 'Privileged') { $status = 'Fail' }
        $result = New-ADSFValidationResult -Name 'MissionDates' -Status $status -Message ($script:Strings.CheckDatesOutside -f $start, $end) -Code 'ADSF.CORE.010'
    }
    Add-ADSFCheckResult -Checks $checks -Result $result

    # 3. Profil d'exécution et mode
    if ($ExecutionProfile -eq 'Privileged' -and $mission.ExecutionProfile -ne 'Privileged') {
        $message = (New-ADSFErrorRecord -Code 'ADSF.CORE.015' -MessageData @($ExecutionProfile, $mission.ExecutionProfile)).Exception.Message
        $result = New-ADSFValidationResult -Name 'ExecutionProfile' -Status 'Fail' -Message $message -Code 'ADSF.CORE.015'
    }
    elseif ($ExecutionProfile -eq 'Privileged' -and [string]::IsNullOrWhiteSpace([string]$mission.PrivilegedApproval)) {
        $message = (New-ADSFErrorRecord -Code 'ADSF.CORE.011').Exception.Message
        $result = New-ADSFValidationResult -Name 'ExecutionProfile' -Status 'Fail' -Message $message -Code 'ADSF.CORE.011'
    }
    elseif ($isPrivilegedMode -and $ExecutionProfile -ne 'Privileged') {
        $message = (New-ADSFErrorRecord -Code 'ADSF.CORE.012' -MessageData @($Mode)).Exception.Message
        $result = New-ADSFValidationResult -Name 'ExecutionProfile' -Status 'Fail' -Message $message -Code 'ADSF.CORE.012'
    }
    else {
        $result = New-ADSFValidationResult -Name 'ExecutionProfile' -Status 'Pass' -Message ($script:Strings.CheckProfileOk -f $ExecutionProfile, $Mode)
    }
    Add-ADSFCheckResult -Checks $checks -Result $result

    # 4. Annuaire
    if ($Credential -ne [System.Management.Automation.PSCredential]::Empty) {
        $script:ADSFCredential = $Credential
    }
    $domain = $null
    $forestRootSid = $null
    $forestRootDomain = $null
    $domainController = $Server
    try {
        if ([string]::IsNullOrEmpty($domainController)) {
            $domainController = $clientProfile.Domain.PreferredDC
        }
        if ([string]::IsNullOrEmpty($domainController)) {
            $domainController = Find-ADSFDomainController -DomainName $clientProfile.Domain.Fqdn
        }
        $domain = Get-ADSFDirectoryDomain -Server $domainController -Identity $clientProfile.Domain.Fqdn
        $forest = Get-ADSFDirectoryForest -Server $domainController
        $forestRootDomain = $forest.RootDomain
        $forestRootSid = $domain.DomainSid
        if (-not [string]::Equals($forest.RootDomain, $domain.DNSRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
            $forestRootSid = (Get-ADSFDirectoryDomain -Server $forest.RootDomain -Identity $forest.RootDomain).DomainSid
        }
        $result = New-ADSFValidationResult -Name 'Directory' -Status 'Pass' -Message ($script:Strings.CheckDirectoryOk -f $domain.DNSRoot, $domainController, $domain.DomainMode) -Target $domainController
    }
    catch {
        $message = (New-ADSFErrorRecord -Code 'ADSF.CORE.002' -MessageData @($clientProfile.Domain.Fqdn, $_.Exception.Message)).Exception.Message
        $result = New-ADSFValidationResult -Name 'Directory' -Status 'Fail' -Message $message -Target $domainController -Code 'ADSF.CORE.002'
        $domain = $null
    }
    Add-ADSFCheckResult -Checks $checks -Result $result

    $account = $null
    $executionHost = $null
    if ($null -ne $domain) {
        # 5. Périmètre
        $inScope = $false
        foreach ($scopeDomain in @($mission.Scope.Domains)) {
            if ([string]::Equals([string]$scopeDomain, $domain.DNSRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
                $inScope = $true
            }
        }
        if ($inScope) {
            $result = New-ADSFValidationResult -Name 'MissionScope' -Status 'Pass' -Message ($script:Strings.CheckScopeOk -f $domain.DNSRoot) -Target $domain.DNSRoot
        }
        else {
            $message = (New-ADSFErrorRecord -Code 'ADSF.CORE.013' -MessageData @($domain.DNSRoot, (@($mission.Scope.Domains) -join ', '))).Exception.Message
            $result = New-ADSFValidationResult -Name 'MissionScope' -Status 'Fail' -Message $message -Target $domain.DNSRoot -Code 'ADSF.CORE.013'
        }
        Add-ADSFCheckResult -Checks $checks -Result $result

        # 6. Moindre privilège
        $accountName = Resolve-ADSFExecutionAccountName -Credential $Credential -DomainNetBIOSName $domain.NetBIOSName
        if ([string]::IsNullOrEmpty($accountName)) {
            $result = New-ADSFValidationResult -Name 'LeastPrivilege' -Status 'Warn' -Message $script:Strings.CheckAccountUnknown
        }
        else {
            try {
                $account = Get-ADSFDirectoryAccount -Identity $accountName -Server $domainController -DomainSid $domain.DomainSid
            }
            catch {
                Write-Verbose -Message $_.Exception.Message
                $account = $null
            }
            if ($null -eq $account) {
                $result = New-ADSFValidationResult -Name 'LeastPrivilege' -Status 'Warn' -Message ($script:Strings.CheckAccountNotFound -f $accountName) -Target $accountName
            }
            else {
                $privilegedMap = Get-ADSFPrivilegedSidMap -DomainSid $domain.DomainSid -ForestRootDomainSid $forestRootSid
                $labels = [System.Collections.Generic.List[string]]::new()
                $keys = [System.Collections.Generic.List[string]]::new()
                foreach ($sid in @(@($account.Sid) + @($account.GroupSids))) {
                    if ($privilegedMap.ContainsKey($sid) -and -not $keys.Contains($privilegedMap[$sid])) {
                        $keys.Add($privilegedMap[$sid])
                        $labels.Add([string]$script:Strings.PrivilegedLabels[$privilegedMap[$sid]])
                    }
                }
                $account | Add-Member -NotePropertyName 'PrivilegedGroups' -NotePropertyValue $labels.ToArray() -Force
                $isAdministrator = $keys.Contains('D-512') -or $keys.Contains('F-519') -or $keys.Contains('B-544') -or $keys.Contains('D-500')
                if ($ExecutionProfile -eq 'Standard' -and $labels.Count -gt 0) {
                    $result = New-ADSFValidationResult -Name 'LeastPrivilege' -Status 'Warn' -Message ($script:Strings.CheckAccountStandardPrivileged -f $accountName, ($labels -join ', ')) -Target $accountName
                }
                elseif ($ExecutionProfile -eq 'Standard') {
                    $result = New-ADSFValidationResult -Name 'LeastPrivilege' -Status 'Pass' -Message ($script:Strings.CheckAccountStandardOk -f $accountName) -Target $accountName
                }
                elseif (-not $isAdministrator) {
                    $result = New-ADSFValidationResult -Name 'LeastPrivilege' -Status 'Warn' -Message ($script:Strings.CheckAccountPrivilegedMissing -f $accountName) -Target $accountName
                }
                else {
                    $result = New-ADSFValidationResult -Name 'LeastPrivilege' -Status 'Pass' -Message ($script:Strings.CheckAccountPrivilegedOk -f $accountName, ($labels -join ', ')) -Target $accountName
                }
            }
        }
        Add-ADSFCheckResult -Checks $checks -Result $result

        # 7. Machine d'exécution
        $namingConvention = Get-ADSFNamingConvention -ClientProfile $clientProfile
        $executionHost = Get-ADSFExecutionHost -DomainDns $domain.DNSRoot -DomainDistinguishedName $domain.DistinguishedName -Server $domainController -NamingConvention $namingConvention
        $hostDescription = $script:Strings.HostNotJoined
        if ($executionHost.DomainJoined) {
            $hostDescription = $script:Strings.HostDomainJoined -f $executionHost.JoinedDomain
        }
        if ($ExecutionProfile -ne 'Privileged') {
            $result = New-ADSFValidationResult -Name 'ExecutionHost' -Status 'Pass' -Message ($script:Strings.CheckHostStandard -f $executionHost.ComputerName, $hostDescription) -Target $executionHost.ComputerName
        }
        elseif ($executionHost.IsTrustedTier0Host) {
            $result = New-ADSFValidationResult -Name 'ExecutionHost' -Status 'Pass' -Message ($script:Strings.CheckHostTrusted -f $executionHost.ComputerName) -Target $executionHost.ComputerName
        }
        elseif ([string]$settings.Security['PawEnforcement'] -eq 'Block') {
            $message = (New-ADSFErrorRecord -Code 'ADSF.CORE.014' -MessageData @($executionHost.ComputerName, $script:Strings.CheckHostBlocked)).Exception.Message
            $result = New-ADSFValidationResult -Name 'ExecutionHost' -Status 'Fail' -Message $message -Target $executionHost.ComputerName -Code 'ADSF.CORE.014'
        }
        elseif ($AcknowledgeUntrustedHost) {
            $message = $script:Strings.MissionAcknowledgement -f ('{0}, {1}' -f $executionHost.ComputerName, $hostDescription)
            $result = New-ADSFValidationResult -Name 'ExecutionHost' -Status 'Warn' -Message $message -Target $executionHost.ComputerName -Code 'ADSF.CORE.014'
        }
        else {
            $message = (New-ADSFErrorRecord -Code 'ADSF.CORE.014' -MessageData @($executionHost.ComputerName, $script:Strings.CheckHostAckRequired)).Exception.Message
            $result = New-ADSFValidationResult -Name 'ExecutionHost' -Status 'Fail' -Message $message -Target $executionHost.ComputerName -Code 'ADSF.CORE.014'
        }
        Add-ADSFCheckResult -Checks $checks -Result $result
    }

    # 8. Sessions précédentes restées ouvertes
    $leftovers = @(Get-ADSFOpenRunFolder -MissionPath $missionPath -ExcludeRunId $runId)
    if ($leftovers.Count -gt 0) {
        $result = New-ADSFValidationResult -Name 'PreviousSessions' -Status 'Warn' -Message ($script:Strings.CheckLeftoverFound -f ($leftovers -join ', ')) -Target $missionPath
    }
    else {
        $result = New-ADSFValidationResult -Name 'PreviousSessions' -Status 'Pass' -Message $script:Strings.CheckLeftoverNone -Target $missionPath
    }
    Add-ADSFCheckResult -Checks $checks -Result $result

    # Décision
    $failures = @($checks | Where-Object -FilterScript { $_.Status -eq 'Fail' })
    if ($failures.Count -gt 0) {
        # Chaque échec est présenté sous la forme « [code] message », sans doubler un code déjà présent.
        $summary = ($failures | ForEach-Object -Process {
                $text = [regex]::Replace([string]$_.Message, '^\[ADSF\.[A-Z]+\.\d{3}\]\s*', '')
                if ([string]::IsNullOrEmpty([string]$_.Code)) { $text } else { '[{0}] {1}' -f $_.Code, $text }
            }) -join $script:Strings.IssueSeparator
        Write-ADSFLog -Level 'Error' -Module 'ADSF.Core' -Action 'Mission.Enter.Refused' -Message ($script:Strings.MissionEnterRefused -f $summary) -Data ([ordered]@{
                Codes = @($failures | ForEach-Object -Process { $_.Code })
            })
        if ($createOutput) {
            $null = Stop-ADSFLogSession -Confirm:$false
            Write-ADSFJsonFile -Path (Join-Path -Path $runPath -ChildPath 'session.json') -InputObject ([ordered]@{
                    RunId     = $runId
                    Client    = $clientProfile.Client
                    Mission   = $mission.Reference
                    Mode      = $Mode
                    Profile   = $ExecutionProfile
                    StartedAt = Get-ADSFUtcTimestamp
                    Closed    = $true
                    Refused   = $true
                    Codes     = @($failures | ForEach-Object -Process { $_.Code })
                })
        }
        $script:ADSFCredential = $null
        # L'erreur porte le code du premier contrôle en échec et le message de tous les échecs.
        $code = [string]$failures[0].Code
        if ([string]::IsNullOrEmpty($code)) {
            $code = 'ADSF.CORE.005'
        }
        $category = (New-ADSFErrorRecord -Code $code).CategoryInfo.Category
        $exception = New-Object -TypeName System.Exception -ArgumentList ($script:Strings.MissionEnterRefused -f $summary)
        $record = New-Object -TypeName System.Management.Automation.ErrorRecord -ArgumentList $exception, $code, $category, $checks.ToArray()
        $PSCmdlet.ThrowTerminatingError($record)
    }

    $accountSummary = $null
    if ($null -ne $account) {
        $accountSummary = [pscustomobject]@{
            SamAccountName    = $account.SamAccountName
            UserPrincipalName = $account.UserPrincipalName
            DistinguishedName = $account.DistinguishedName
            Sid               = $account.Sid
            PrivilegedGroups  = @($account.PrivilegedGroups)
            GroupSource       = $account.GroupSource
        }
    }

    $outputPath = $null
    $loggedPath = $null
    if ($createOutput) {
        $outputPath = $runPath
        $loggedPath = $logPath
    }

    $context = [pscustomobject]@{
        PSTypeName              = 'ADSF.Context'
        RunId                   = $runId
        Client                  = $clientProfile.Client
        MissionReference        = $mission.Reference
        Mission                 = $mission
        Mode                    = $Mode
        ExecutionProfile        = $ExecutionProfile
        Domain                  = $domain.DNSRoot
        NetBIOSName             = $domain.NetBIOSName
        DomainSid               = $domain.DomainSid
        DomainDistinguishedName = $domain.DistinguishedName
        DomainMode              = $domain.DomainMode
        ForestRootDomain        = $forestRootDomain
        ForestRootDomainSid     = $forestRootSid
        Server                  = $domainController
        PdcEmulator             = $domain.PdcEmulator
        Account                 = $accountSummary
        ExecutionHost           = $executionHost
        MissionPath             = $missionPath
        OutputPath              = $outputPath
        LogPath                 = $loggedPath
        Settings                = $settings
        Profile                 = $clientProfile
        StartedAt               = Get-ADSFUtcTimestamp
        Checks                  = $checks.ToArray()
        HasCredential           = ($null -ne $script:ADSFCredential)
        IsWhatIf                = (-not $createOutput)
    }

    if (-not $createOutput) {
        $script:ADSFCredential = $null
        Write-Verbose -Message $script:Strings.MissionEnterWhatIf
        return $context
    }

    Write-ADSFJsonFile -Path (Join-Path -Path $runPath -ChildPath 'session.json') -InputObject ([ordered]@{
            RunId            = $runId
            Client           = $clientProfile.Client
            Mission          = $mission.Reference
            Mode             = $Mode
            ExecutionProfile = $ExecutionProfile
            Domain           = $domain.DNSRoot
            Server           = $domainController
            Account          = $(if ($null -ne $accountSummary) { $accountSummary.SamAccountName } else { $null })
            Host             = $executionHost.ComputerName
            StartedAt        = $context.StartedAt
            Closed           = $false
            Checks           = @($checks | ForEach-Object -Process { [ordered]@{ Name = $_.Name; Status = $_.Status; Code = $_.Code } })
        })

    $script:ADSFContext = $context
    Write-ADSFLog -Module 'ADSF.Core' -Action 'Mission.Enter' -Message ($script:Strings.MissionEnter -f $context.Client, $context.MissionReference, $Mode, $ExecutionProfile, $domainController)
    return $context
}
