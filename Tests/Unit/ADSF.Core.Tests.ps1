#Requires -Version 5.1
# Tests unitaires d'ADSF.Core. L'annuaire est simulé : les fonctions privées de
# Private/DirectoryAccess.ps1 sont remplacées par des Mock, aucun contrôleur de domaine
# n'est contacté. Les tests passent sous Windows comme sous Linux.

BeforeAll {
    $repositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'ADSecFramework.psd1') -Force
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'Tests/Helpers/ADSF.TestHelpers.psm1') -Force
    Disable-ADSFTestWarning
    $script:Utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
    $script:Credential = New-ADSFTestCredential

    # Simule l'annuaire à partir de $script:Directory et la machine d'exécution à partir de
    # $script:SystemInfo / $script:ComputerDn. À appeler dans un BeforeAll.
    function script:Register-DirectoryMock {
        Mock -ModuleName 'ADSF.Core' -CommandName 'Find-ADSFDomainController' -MockWith { $script:Directory.DomainController }
        Mock -ModuleName 'ADSF.Core' -CommandName 'Get-ADSFDirectoryDomain' -MockWith { $script:Directory.Domain }
        Mock -ModuleName 'ADSF.Core' -CommandName 'Get-ADSFDirectoryForest' -MockWith { $script:Directory.Forest }
        Mock -ModuleName 'ADSF.Core' -CommandName 'Get-ADSFDirectoryAccount' -MockWith { $script:Directory.Account }
        Mock -ModuleName 'ADSF.Core' -CommandName 'Find-ADSFDirectoryObjectBySid' -MockWith {
            param($Sid)
            [pscustomobject]@{
                Sid               = $Sid
                SamAccountName    = 'Nom-{0}' -f @($Sid -split '-')[-1]
                Name              = 'Nom-{0}' -f @($Sid -split '-')[-1]
                DistinguishedName = 'CN=Nom-{0},CN=Users,DC=corp,DC=exemple,DC=fr' -f @($Sid -split '-')[-1]
                ObjectClass       = 'group'
            }
        }
        Mock -ModuleName 'ADSF.Core' -CommandName 'Get-ADSFComputerSystemInfo' -MockWith { $script:SystemInfo }
        Mock -ModuleName 'ADSF.Core' -CommandName 'Get-ADSFDirectoryComputer' -MockWith {
            [pscustomobject]@{ DistinguishedName = $script:ComputerDn; DNSHostName = 'poste.corp.exemple.fr' }
        }
    }

    function script:Register-IntegrityPassMock {
        Mock -ModuleName 'ADSF.Core' -CommandName 'Test-ADSFIntegrity' -MockWith {
            New-ADSFValidationResult -Name 'FrameworkIntegrity' -Status 'Pass' -Message 'Intégrité simulée.' -Target 'simulation'
        }
    }

    function script:Close-TestMission {
        $context = InModuleScope -ModuleName 'ADSF.Core' -ScriptBlock { $script:ADSFContext }
        if ($null -ne $context) {
            $null = Exit-ADSFMission -Confirm:$false
        }
        InModuleScope -ModuleName 'ADSF.Logging' -ScriptBlock { $script:ADSFLogSession = $null }
    }

    function script:Get-RefusalCheck {
        param([scriptblock]$Action)
        try {
            & $Action
        }
        catch {
            return [pscustomobject]@{ ErrorId = $_.FullyQualifiedErrorId; Checks = @($_.TargetObject); Message = $_.Exception.Message }
        }
        throw 'Ouverture de session acceptée alors qu''un refus était attendu.'
    }
}

AfterAll {
    Enable-ADSFTestWarning
    Remove-Module -Name 'ADSecFramework', 'ADSF.TestHelpers' -Force -ErrorAction SilentlyContinue
}

Describe 'Sessions de mission - profil Standard' {
    BeforeAll {
        $script:Environment = New-ADSFTestEnvironment -Root (Join-Path -Path $TestDrive -ChildPath 'standard')
        $script:Directory = Get-ADSFTestDirectoryData
        $script:SystemInfo = $null
        $script:ComputerDn = $null
        Register-DirectoryMock
    }

    AfterEach {
        Close-TestMission
        $script:Directory = Get-ADSFTestDirectoryData
    }

    It 'ouvre une session Audit avec les huit contrôles' {
        $context = Enter-ADSFMission -Client 'ClientA' -Credential $script:Credential -SettingsPath $script:Environment.SettingsPath -WarningAction SilentlyContinue
        $context.RunId | Should -Match '^RUN-\d{8}-\d{6}-[0-9a-f]{4}$'
        $context.Mode | Should -Be 'Audit'
        $context.ExecutionProfile | Should -Be 'Standard'
        $context.Domain | Should -Be 'corp.exemple.fr'
        $context.DomainSid | Should -Be $script:Directory.DomainSid
        $context.Server | Should -Be 'dc01.corp.exemple.fr'
        $context.HasCredential | Should -BeTrue
        $context.IsWhatIf | Should -BeFalse
        @($context.Checks.Name) | Should -Be @('FrameworkIntegrity', 'MissionDates', 'ExecutionProfile', 'Directory', 'MissionScope', 'LeastPrivilege', 'ExecutionHost', 'PreviousSessions')
        @($context.Checks | Where-Object -FilterScript { $_.Status -eq 'Fail' }) | Should -BeNullOrEmpty
        ($context.Checks | Where-Object -FilterScript { $_.Name -eq 'LeastPrivilege' }).Status | Should -Be 'Pass'
        Test-Path -LiteralPath (Join-Path -Path $context.MissionPath -ChildPath 'mission.json') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path -Path $context.OutputPath -ChildPath 'session.json') | Should -BeTrue
        Test-Path -LiteralPath $context.LogPath | Should -BeTrue
        (Get-ADSFContext).RunId | Should -Be $context.RunId
    }

    It 'refuse une deuxième session tant que la première est ouverte' {
        $null = Enter-ADSFMission -Client 'ClientA' -Credential $script:Credential -SettingsPath $script:Environment.SettingsPath -WarningAction SilentlyContinue
        { Enter-ADSFMission -Client 'ClientA' -Credential $script:Credential -SettingsPath $script:Environment.SettingsPath } | Should -Throw -ErrorId 'ADSF.CORE.004*'
    }

    It 'archive la session à la fermeture, avec un journal intègre' {
        $context = Enter-ADSFMission -Client 'ClientA' -Credential $script:Credential -SettingsPath $script:Environment.SettingsPath -WarningAction SilentlyContinue
        $summary = Exit-ADSFMission -Confirm:$false
        $summary.RunId | Should -Be $context.RunId
        Test-Path -LiteralPath $summary.ArchivePath | Should -BeTrue
        $expected = [System.IO.File]::ReadAllText($summary.ArchivePath + '.sha256', $script:Utf8NoBom)
        $expected | Should -BeLike ('{0}  {1}.zip*' -f $summary.ArchiveSha256, $context.RunId)
        (Get-FileHash -LiteralPath $summary.ArchivePath -Algorithm SHA256).Hash.ToLowerInvariant() | Should -Be $summary.ArchiveSha256
        (Test-ADSFLogIntegrity -Path $summary.LogPath).Status | Should -Be 'Pass'
        $session = [System.IO.File]::ReadAllText((Join-Path -Path $context.OutputPath -ChildPath 'session.json'), $script:Utf8NoBom) | ConvertFrom-Json
        $session.Closed | Should -BeTrue
        $session.FinalHash | Should -Be $summary.FinalHash
        Get-ADSFContext -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
    }

    It 'supprime les données en clair avec -RemoveOutput et garde l''archive' {
        $context = Enter-ADSFMission -Client 'ClientA' -Credential $script:Credential -SettingsPath $script:Environment.SettingsPath -WarningAction SilentlyContinue
        $summary = Exit-ADSFMission -RemoveOutput -Confirm:$false
        $summary.OutputRemoved | Should -BeTrue
        Test-Path -LiteralPath $context.OutputPath | Should -BeFalse
        Test-Path -LiteralPath $summary.ArchivePath | Should -BeTrue
        $purges = @([System.IO.File]::ReadAllLines((Join-Path -Path $script:Environment.OutputRoot -ChildPath 'purges.jsonl'), $script:Utf8NoBom))
        ($purges[-1] | ConvertFrom-Json).Label | Should -Be $context.RunId
    }

    It 'lève ADSF.CORE.003 à la fermeture sans session' {
        { Exit-ADSFMission -Confirm:$false } | Should -Throw -ErrorId 'ADSF.CORE.003*'
    }

    It 'avertit quand le compte Standard est membre d''un groupe privilégié' {
        $script:Directory = Get-ADSFTestDirectoryData -PrivilegedRid 512, 551
        $context = Enter-ADSFMission -Client 'ClientA' -Credential $script:Credential -SettingsPath $script:Environment.SettingsPath -WarningAction SilentlyContinue
        $check = $context.Checks | Where-Object -FilterScript { $_.Name -eq 'LeastPrivilege' }
        $check.Status | Should -Be 'Warn'
        @($context.Account.PrivilegedGroups).Count | Should -Be 2
    }

    It 'refuse le profil Privilégié absent de la fiche de mission (ADSF.CORE.015)' {
        $refusal = Get-RefusalCheck { Enter-ADSFMission -Client 'ClientA' -ExecutionProfile 'Privileged' -AcknowledgeUntrustedHost -Credential $script:Credential -SettingsPath $script:Environment.SettingsPath }
        ($refusal.Checks | Where-Object -FilterScript { $_.Name -eq 'ExecutionProfile' }).Code | Should -Be 'ADSF.CORE.015'
        Get-ADSFContext -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
    }

    It 'refuse un mode d''écriture en profil Standard (ADSF.CORE.012)' {
        Register-IntegrityPassMock
        $refusal = Get-RefusalCheck { Enter-ADSFMission -Client 'ClientA' -Mode 'Preparation' -Credential $script:Credential -SettingsPath $script:Environment.SettingsPath }
        $refusal.ErrorId | Should -BeLike 'ADSF.CORE.012*'
    }

    It 'consigne la session refusée comme fermée, journal compris' {
        $null = Get-RefusalCheck { Enter-ADSFMission -Client 'ClientA' -Mode 'Apply' -Credential $script:Credential -SettingsPath $script:Environment.SettingsPath }
        $missionPath = Join-Path -Path (Join-Path -Path $script:Environment.OutputRoot -ChildPath 'ClientA') -ChildPath 'M-2026-014'
        $refused = @(Get-ChildItem -LiteralPath $missionPath -Directory | ForEach-Object -Process {
                $session = [System.IO.File]::ReadAllText((Join-Path -Path $_.FullName -ChildPath 'session.json'), $script:Utf8NoBom) | ConvertFrom-Json
                if ($session.PSObject.Properties.Name -contains 'Refused' -and $session.Refused) {
                    [pscustomobject]@{ Session = $session; Log = (Join-Path -Path $_.FullName -ChildPath 'adsf.log.jsonl') }
                }
            })
        $refused.Count | Should -BeGreaterThan 0
        $refused[-1].Session.Closed | Should -BeTrue
        (Test-ADSFLogIntegrity -Path $refused[-1].Log).Status | Should -Be 'Pass'
        @(Get-ADSFLog -Path $refused[-1].Log -Level 'Error').Action | Should -Contain 'Mission.Enter.Refused'
    }

    It 'refuse un domaine hors périmètre (ADSF.CORE.013)' {
        $script:Directory.Domain.DNSRoot = 'autre.exemple.fr'
        $refusal = Get-RefusalCheck { Enter-ADSFMission -Client 'ClientA' -Credential $script:Credential -SettingsPath $script:Environment.SettingsPath }
        $refusal.ErrorId | Should -BeLike 'ADSF.CORE.013*'
    }

    It 'refuse un annuaire injoignable (ADSF.CORE.002)' {
        Mock -ModuleName 'ADSF.Core' -CommandName 'Find-ADSFDomainController' -MockWith { throw 'Aucun contrôleur de domaine trouvé.' }
        $refusal = Get-RefusalCheck { Enter-ADSFMission -Client 'ClientA' -Credential $script:Credential -SettingsPath $script:Environment.SettingsPath }
        $refusal.ErrorId | Should -BeLike 'ADSF.CORE.002*'
        @($refusal.Checks.Name) | Should -Not -Contain 'MissionScope'
    }

    It 'signale une session précédente restée ouverte' {
        $first = Enter-ADSFMission -Client 'ClientA' -Credential $script:Credential -SettingsPath $script:Environment.SettingsPath -WarningAction SilentlyContinue
        # Simule un arrêt brutal : la session reste marquée ouverte sur disque.
        InModuleScope -ModuleName 'ADSF.Core' -ScriptBlock { $script:ADSFContext = $null }
        InModuleScope -ModuleName 'ADSF.Logging' -ScriptBlock { $script:ADSFLogSession = $null }
        $second = Enter-ADSFMission -Client 'ClientA' -Credential $script:Credential -SettingsPath $script:Environment.SettingsPath -WarningAction SilentlyContinue
        $check = $second.Checks | Where-Object -FilterScript { $_.Name -eq 'PreviousSessions' }
        $check.Status | Should -Be 'Warn'
        $check.Message | Should -BeLike ('*{0}*' -f $first.RunId)
    }

    It 'ne crée aucun fichier avec -WhatIf' {
        $before = @(Get-ChildItem -LiteralPath $script:Environment.Root -Recurse -File).Count
        $context = Enter-ADSFMission -Client 'ClientA' -Credential $script:Credential -SettingsPath $script:Environment.SettingsPath -WhatIf -WarningAction SilentlyContinue
        $context.IsWhatIf | Should -BeTrue
        $context.OutputPath | Should -BeNullOrEmpty
        @(Get-ChildItem -LiteralPath $script:Environment.Root -Recurse -File).Count | Should -Be $before
        Get-ADSFContext -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
    }
}

Describe 'Sessions de mission - dates de mission' {
    BeforeAll {
        $script:Directory = Get-ADSFTestDirectoryData
        $script:SystemInfo = $null
        $script:ComputerDn = $null
        Register-DirectoryMock
        Register-IntegrityPassMock
        $past = (Get-Date).Date.AddDays(-30)
        $script:Standard = New-ADSFTestEnvironment -Root (Join-Path -Path $TestDrive -ChildPath 'dates-std') -StartDate $past -EndDate $past.AddDays(10)
        $script:Privileged = New-ADSFTestEnvironment -Root (Join-Path -Path $TestDrive -ChildPath 'dates-priv') -StartDate $past -EndDate $past.AddDays(10) -ExecutionProfile 'Privileged' -PrivilegedApproval 'AUT-2026-118'
    }

    AfterEach {
        Close-TestMission
    }

    It 'avertit hors des dates de mission en profil Standard' {
        $context = Enter-ADSFMission -Client 'ClientA' -Credential $script:Credential -SettingsPath $script:Standard.SettingsPath -WarningAction SilentlyContinue
        ($context.Checks | Where-Object -FilterScript { $_.Name -eq 'MissionDates' }).Status | Should -Be 'Warn'
    }

    It 'refuse hors des dates de mission en profil Privilégié (ADSF.CORE.010)' {
        $refusal = Get-RefusalCheck { Enter-ADSFMission -Client 'ClientA' -ExecutionProfile 'Privileged' -AcknowledgeUntrustedHost -Credential $script:Credential -SettingsPath $script:Privileged.SettingsPath }
        $refusal.ErrorId | Should -BeLike 'ADSF.CORE.010*'
    }
}

Describe 'Sessions de mission - profil Privilégié' {
    BeforeAll {
        $script:Directory = Get-ADSFTestDirectoryData -PrivilegedRid 512
        $script:SystemInfo = $null
        $script:ComputerDn = $null
        Register-DirectoryMock
        Register-IntegrityPassMock
        $script:Approved = New-ADSFTestEnvironment -Root (Join-Path -Path $TestDrive -ChildPath 'priv') -ExecutionProfile 'Privileged' -PrivilegedApproval 'AUT-2026-118'
        $script:Blocked = New-ADSFTestEnvironment -Root (Join-Path -Path $TestDrive -ChildPath 'priv-block') -ExecutionProfile 'Privileged' -PrivilegedApproval 'AUT-2026-118' -PawEnforcement 'Block'
        $script:Unapproved = New-ADSFTestEnvironment -Root (Join-Path -Path $TestDrive -ChildPath 'priv-noapproval') -ExecutionProfile 'Privileged'
    }

    AfterEach {
        Close-TestMission
        $script:SystemInfo = $null
        $script:ComputerDn = $null
    }

    It 'refuse sans autorisation écrite du client (ADSF.CORE.011)' {
        $refusal = Get-RefusalCheck { Enter-ADSFMission -Client 'ClientA' -ExecutionProfile 'Privileged' -AcknowledgeUntrustedHost -Credential $script:Credential -SettingsPath $script:Unapproved.SettingsPath -WarningAction SilentlyContinue }
        $refusal.ErrorId | Should -BeLike 'ADSF.CORE.011*'
    }

    It 'refuse une machine non Tier 0 sans acquittement (ADSF.CORE.014)' {
        $refusal = Get-RefusalCheck { Enter-ADSFMission -Client 'ClientA' -ExecutionProfile 'Privileged' -Credential $script:Credential -SettingsPath $script:Approved.SettingsPath }
        $refusal.ErrorId | Should -BeLike 'ADSF.CORE.014*'
        $refusal.Message | Should -BeLike '*AcknowledgeUntrustedHost*'
    }

    It 'accepte une machine non Tier 0 avec acquittement, en avertissement' {
        $context = Enter-ADSFMission -Client 'ClientA' -ExecutionProfile 'Privileged' -AcknowledgeUntrustedHost -Credential $script:Credential -SettingsPath $script:Approved.SettingsPath -WarningAction SilentlyContinue
        $check = $context.Checks | Where-Object -FilterScript { $_.Name -eq 'ExecutionHost' }
        $check.Status | Should -Be 'Warn'
        $check.Code | Should -Be 'ADSF.CORE.014'
        ($context.Checks | Where-Object -FilterScript { $_.Name -eq 'LeastPrivilege' }).Status | Should -Be 'Pass'
    }

    It 'refuse toujours une machine non Tier 0 quand PawEnforcement vaut Block' {
        $refusal = Get-RefusalCheck { Enter-ADSFMission -Client 'ClientA' -ExecutionProfile 'Privileged' -AcknowledgeUntrustedHost -Credential $script:Credential -SettingsPath $script:Blocked.SettingsPath }
        $refusal.ErrorId | Should -BeLike 'ADSF.CORE.014*'
    }

    It 'accepte sans acquittement un poste d''administration Tier 0 du domaine cible' {
        $script:SystemInfo = [pscustomobject]@{ PartOfDomain = $true; Domain = 'corp.exemple.fr'; DomainRole = 1; OSCaption = 'Windows 11 Entreprise'; OSVersion = '10.0.26100' }
        $script:ComputerDn = 'CN=PAW01,OU=PAW,OU=Tier0,DC=corp,DC=exemple,DC=fr'
        $context = Enter-ADSFMission -Client 'ClientA' -ExecutionProfile 'Privileged' -Credential $script:Credential -SettingsPath $script:Approved.SettingsPath -WarningAction SilentlyContinue
        ($context.Checks | Where-Object -FilterScript { $_.Name -eq 'ExecutionHost' }).Status | Should -Be 'Pass'
        $context.ExecutionHost.IsTier0Paw | Should -BeTrue
    }

    It 'accepte sans acquittement un contrôleur de domaine du domaine cible' {
        $script:SystemInfo = [pscustomobject]@{ PartOfDomain = $true; Domain = 'corp.exemple.fr'; DomainRole = 5; OSCaption = 'Windows Server 2022'; OSVersion = '10.0.20348' }
        $script:ComputerDn = 'CN=DC01,OU=Domain Controllers,DC=corp,DC=exemple,DC=fr'
        $context = Enter-ADSFMission -Client 'ClientA' -ExecutionProfile 'Privileged' -Credential $script:Credential -SettingsPath $script:Approved.SettingsPath -WarningAction SilentlyContinue
        $context.ExecutionHost.IsDomainController | Should -BeTrue
        $context.ExecutionHost.IsTrustedTier0Host | Should -BeTrue
    }

    It 'ne reconnaît pas comme PAW un poste joint à un autre domaine' {
        $script:SystemInfo = [pscustomobject]@{ PartOfDomain = $true; Domain = 'prestataire.local'; DomainRole = 1; OSCaption = 'Windows 11'; OSVersion = '10.0.26100' }
        $script:ComputerDn = 'CN=PAW01,OU=PAW,OU=Tier0,DC=corp,DC=exemple,DC=fr'
        $executionHost = Get-ADSFExecutionHost -DomainDns 'corp.exemple.fr' -DomainDistinguishedName 'DC=corp,DC=exemple,DC=fr' -Server 'dc01.corp.exemple.fr'
        $executionHost.IsTargetDomain | Should -BeFalse
        $executionHost.IsTrustedTier0Host | Should -BeFalse
    }

    It 'avertit quand le compte Privilégié n''est pas administrateur' {
        $script:Directory = Get-ADSFTestDirectoryData
        try {
            $context = Enter-ADSFMission -Client 'ClientA' -ExecutionProfile 'Privileged' -AcknowledgeUntrustedHost -Credential $script:Credential -SettingsPath $script:Approved.SettingsPath -WarningAction SilentlyContinue
            ($context.Checks | Where-Object -FilterScript { $_.Name -eq 'LeastPrivilege' }).Status | Should -Be 'Warn'
        }
        finally {
            $script:Directory = Get-ADSFTestDirectoryData -PrivilegedRid 512
        }
    }
}

Describe 'Sessions de mission - intégrité et modes d''écriture' {
    BeforeAll {
        $script:Directory = Get-ADSFTestDirectoryData -PrivilegedRid 512
        $script:SystemInfo = [pscustomobject]@{ PartOfDomain = $true; Domain = 'corp.exemple.fr'; DomainRole = 1; OSCaption = 'Windows 11'; OSVersion = '10.0.26100' }
        $script:ComputerDn = 'CN=PAW01,OU=PAW,OU=Tier0,DC=corp,DC=exemple,DC=fr'
        Register-DirectoryMock
        $script:Approved = New-ADSFTestEnvironment -Root (Join-Path -Path $TestDrive -ChildPath 'write') -ExecutionProfile 'Privileged' -PrivilegedApproval 'AUT-2026-118'
        $script:Lenient = New-ADSFTestEnvironment -Root (Join-Path -Path $TestDrive -ChildPath 'write-lenient') -ExecutionProfile 'Privileged' -PrivilegedApproval 'AUT-2026-118' -RequireIntegrityForWrite $false
    }

    AfterEach {
        Close-TestMission
    }

    It 'refuse le mode Apply quand l''intégrité n''est pas vérifiable (ADSF.CORE.021)' {
        Mock -ModuleName 'ADSF.Core' -CommandName 'Test-ADSFIntegrity' -MockWith {
            New-ADSFValidationResult -Name 'FrameworkIntegrity' -Status 'Warn' -Message 'aucun manifeste' -Code 'ADSF.CORE.021'
        }
        $refusal = Get-RefusalCheck { Enter-ADSFMission -Client 'ClientA' -Mode 'Apply' -ExecutionProfile 'Privileged' -Credential $script:Credential -SettingsPath $script:Approved.SettingsPath }
        $refusal.ErrorId | Should -BeLike 'ADSF.CORE.021*'
    }

    It 'accepte le mode Apply sans intégrité si RequireIntegrityForWrite vaut $false' {
        Mock -ModuleName 'ADSF.Core' -CommandName 'Test-ADSFIntegrity' -MockWith {
            New-ADSFValidationResult -Name 'FrameworkIntegrity' -Status 'Warn' -Message 'aucun manifeste' -Code 'ADSF.CORE.021'
        }
        $context = Enter-ADSFMission -Client 'ClientA' -Mode 'Apply' -ExecutionProfile 'Privileged' -Credential $script:Credential -SettingsPath $script:Lenient.SettingsPath -WarningAction SilentlyContinue
        ($context.Checks | Where-Object -FilterScript { $_.Name -eq 'FrameworkIntegrity' }).Status | Should -Be 'Warn'
    }

    It 'refuse toujours le mode Apply avec une intégrité rompue (ADSF.CORE.020)' {
        Mock -ModuleName 'ADSF.Core' -CommandName 'Test-ADSFIntegrity' -MockWith {
            New-ADSFValidationResult -Name 'FrameworkIntegrity' -Status 'Fail' -Message 'fichier modifié' -Code 'ADSF.CORE.020'
        }
        $refusal = Get-RefusalCheck { Enter-ADSFMission -Client 'ClientA' -Mode 'Apply' -ExecutionProfile 'Privileged' -Credential $script:Credential -SettingsPath $script:Lenient.SettingsPath }
        $refusal.ErrorId | Should -BeLike 'ADSF.CORE.020*'
    }

    It 'accepte le mode Apply avec une intégrité vérifiée' {
        Register-IntegrityPassMock
        $context = Enter-ADSFMission -Client 'ClientA' -Mode 'Apply' -ExecutionProfile 'Privileged' -Credential $script:Credential -SettingsPath $script:Approved.SettingsPath -WarningAction SilentlyContinue
        @($context.Checks | Where-Object -FilterScript { $_.Status -ne 'Pass' }) | Should -BeNullOrEmpty
    }
}

Describe 'Test-ADSFPrerequisite' {
    BeforeAll {
        $script:FakeContext = [pscustomobject]@{
            Domain           = 'corp.exemple.fr'
            DomainMode       = 'Windows2016Domain'
            ExecutionProfile = 'Privileged'
            Server           = 'dc01.corp.exemple.fr'
            ExecutionHost    = [pscustomobject]@{ ComputerName = 'PAW01'; IsTrustedTier0Host = $true }
        }
    }

    It 'valide la version de PowerShell' {
        (Test-ADSFPrerequisite -Requirement 'PowerShellVersion').Status | Should -Be 'Pass'
    }

    It 'exige une session pour les contrôles liés au domaine' {
        $result = Test-ADSFPrerequisite -Requirement 'DomainLevel2016' -Context $null
        $result.Status | Should -Be 'Fail'
        $result.Code | Should -Be 'ADSF.CORE.003'
    }

    It 'contrôle le niveau fonctionnel <Mode> : <Expected>' -ForEach @(
        @{ Mode = 'Windows2012R2Domain'; Expected = 'Fail' }
        @{ Mode = 'Windows2016Domain'; Expected = 'Pass' }
        @{ Mode = 'Windows2025Domain'; Expected = 'Pass' }
        @{ Mode = 'NiveauInconnu'; Expected = 'Warn' }
    ) {
        $script:FakeContext.DomainMode = $Mode
        (Test-ADSFPrerequisite -Requirement 'DomainLevel2016' -Context $script:FakeContext).Status | Should -Be $Expected
    }

    It 'contrôle le profil Privilégié et le poste Tier 0' {
        (Test-ADSFPrerequisite -Requirement 'ExecutionProfile', 'PawHost' -Context $script:FakeContext).Status | Should -Be @('Pass', 'Pass')
        $standard = [pscustomobject]@{ ExecutionProfile = 'Standard'; ExecutionHost = [pscustomobject]@{ ComputerName = 'PC01'; IsTrustedTier0Host = $false } }
        (Test-ADSFPrerequisite -Requirement 'ExecutionProfile', 'PawHost' -Context $standard).Status | Should -Be @('Fail', 'Fail')
    }

    It 'contrôle l''accès au service ADWS du contrôleur de domaine' {
        Mock -ModuleName 'ADSF.Core' -CommandName 'Test-ADSFTcpPort' -MockWith { $true }
        (Test-ADSFPrerequisite -Requirement 'DCReachable' -Context $script:FakeContext).Status | Should -Be 'Pass'
        Mock -ModuleName 'ADSF.Core' -CommandName 'Test-ADSFTcpPort' -MockWith { $false }
        (Test-ADSFPrerequisite -Requirement 'DCReachable' -Context $script:FakeContext).Status | Should -Be 'Fail'
    }
}

Describe 'Resolve-ADSFWellKnownPrincipal' {
    BeforeAll {
        $script:Directory = Get-ADSFTestDirectoryData
        $script:SystemInfo = $null
        $script:ComputerDn = $null
        Register-DirectoryMock
        $script:Context = [pscustomobject]@{
            DomainSid           = 'S-1-5-21-1-2-3'
            ForestRootDomainSid = 'S-1-5-21-9-9-9'
            Server              = 'dc01.corp.exemple.fr'
        }
    }

    BeforeEach {
        InModuleScope -ModuleName 'ADSF.Core' -ScriptBlock { $script:PrincipalCache = @{} }
    }

    It 'résout un RID de domaine à partir du SID du domaine' {
        $principal = Resolve-ADSFWellKnownPrincipal -Rid 512 -Context $script:Context
        $principal.Sid | Should -Be 'S-1-5-21-1-2-3-512'
        $principal.Rid | Should -Be 512
        $principal.Name | Should -Be 'Nom-512'
        $principal.Source | Should -Be 'Directory'
    }

    It 'résout les groupes de forêt (518, 519, 527) à partir du domaine racine' {
        $principals = @(Resolve-ADSFWellKnownPrincipal -Rid 518, 519, 527 -Context $script:Context)
        @($principals.Sid) | Should -Be @('S-1-5-21-9-9-9-518', 'S-1-5-21-9-9-9-519', 'S-1-5-21-9-9-9-527')
    }

    It 'accepte des SID par le pipeline' {
        $principal = 'S-1-5-32-544' | Resolve-ADSFWellKnownPrincipal -Context $script:Context
        $principal.Rid | Should -Be 544
    }

    It 'met en cache les résolutions' {
        $null = Resolve-ADSFWellKnownPrincipal -Rid 512 -Context $script:Context
        $null = Resolve-ADSFWellKnownPrincipal -Rid 512 -Context $script:Context
        Should -Invoke -ModuleName 'ADSF.Core' -CommandName 'Find-ADSFDirectoryObjectBySid' -Times 1 -Exactly -Scope It
    }

    It 'lève ADSF.CORE.031 sans SID de domaine' {
        { Resolve-ADSFWellKnownPrincipal -Rid 512 -Context ([pscustomobject]@{ Server = 'dc01' }) } | Should -Throw -ErrorId 'ADSF.CORE.031*'
    }

    It 'écrit ADSF.CORE.030 pour un SID introuvable' -Skip:([System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT) {
        Mock -ModuleName 'ADSF.Core' -CommandName 'Find-ADSFDirectoryObjectBySid' -MockWith { $null }
        $result = Resolve-ADSFWellKnownPrincipal -Rid 1234 -Context $script:Context -ErrorVariable resolveErrors -ErrorAction SilentlyContinue
        $result | Should -BeNullOrEmpty
        $resolveErrors[0].FullyQualifiedErrorId | Should -BeLike 'ADSF.CORE.030*'
    }
}

Describe 'Plans' {
    BeforeAll {
        InModuleScope -ModuleName 'ADSF.Logging' -ScriptBlock { $script:ADSFLogSession = $null }
        function script:New-TestPlan {
            $plan = New-ADSFPlan -Kind 'TierPreparation' -Description 'Plan de test'
            $null = $plan | Add-ADSFPlanOperation -Type 'OU.Create' -Target @{ ParentDN = 'DC=corp,DC=exemple,DC=fr'; Name = 'Tier0' } -Precondition @{ Exists = $false } -Inverse @{ Type = 'OU.Remove'; OnlyIfEmpty = $true } -Risk 'Low' -RuleId 'ADSF-TIER-001'
            $null = $plan | Add-ADSFPlanOperation -Type 'Group.Create' -Target @{ Name = 'T0-R-AdminsAD'; Scope = 'Global' } -Risk 'Medium' -NewBatch
            $null = $plan | Add-ADSFPlanOperation -Type 'Group.AddMember' -Target @{ Group = 'T0-R-AdminsAD'; Member = 't0-dupont' } -Risk 'High'
            return $plan
        }
    }

    It 'crée un plan au statut Draft' {
        $plan = New-ADSFPlan -Kind 'TierPreparation'
        $plan.PlanId | Should -Match '^PLN-\d{8}-\d{6}-[0-9a-f]{4}$'
        $plan.Status | Should -Be 'Draft'
        $plan.Batches.Count | Should -Be 0
        $plan.PSObject.TypeNames[0] | Should -Be 'ADSF.Plan'
    }

    It 'numérote les opérations et regroupe les lots' {
        $plan = New-TestPlan
        $plan.Batches.Count | Should -Be 2
        $plan.Batches[0].Operations.Count | Should -Be 1
        $plan.Batches[1].Operations.Count | Should -Be 2
        @($plan.Batches[1].Operations.OpId) | Should -Be @('OP-0002', 'OP-0003')
        $plan.Batches[0].Operations[0].RuleIds | Should -Be @('ADSF-TIER-001')
    }

    It 'calcule une empreinte stable à l''export et à la réimportation' {
        $plan = New-TestPlan
        $hash = Get-ADSFPlanHash -Plan $plan
        $hash | Should -Match '^[0-9a-f]{64}$'
        $file = $plan | Export-ADSFPlan -Path (Join-Path -Path $TestDrive -ChildPath 'plan.json') -Force -Confirm:$false
        $imported = Import-ADSFPlan -Path $file.FullName
        Get-ADSFPlanHash -Plan $imported | Should -Be $hash
    }

    It 'exclut le statut et l''approbation de l''empreinte' {
        $plan = New-TestPlan
        $hash = Get-ADSFPlanHash -Plan $plan
        $plan.Status = 'Approved'
        $plan.Approval.By = 'RSSI'
        Get-ADSFPlanHash -Plan $plan | Should -Be $hash
    }

    It 'change d''empreinte quand une opération change' {
        $plan = New-TestPlan
        $hash = Get-ADSFPlanHash -Plan $plan
        $plan.Batches[0].Operations[0].Target['Name'] = 'Tier9'
        Get-ADSFPlanHash -Plan $plan | Should -Not -Be $hash
    }

    It 'convertit les dates en UTC canonique' {
        $plan = New-ADSFPlan -Kind 'Test'
        $when = New-Object -TypeName System.DateTime -ArgumentList 2026, 11, 21, 10, 0, 0, ([System.DateTimeKind]::Utc)
        $operation = $plan | Add-ADSFPlanOperation -Type 'Test.Date' -Target @{ When = $when }
        $operation.Target['When'] | Should -Be '2026-11-21T10:00:00.000Z'
    }

    It 'refuse une valeur interdite dans le plan : <Label>' -ForEach @(
        @{ Label = 'date ISO non canonique'; Target = @{ When = '2026-11-21T10:00:00' } }
        @{ Label = 'nom de propriété de secret'; Target = @{ Password = 'x' } }
        @{ Label = 'secret imbriqué'; Target = @{ Account = [pscustomobject]@{ ClientSecret = 'x' } } }
        @{ Label = 'SecureString'; Target = @{ Value = (New-Object -TypeName System.Security.SecureString) } }
        @{ Label = 'objet non pris en charge'; Target = @{ Value = (New-Object -TypeName System.IO.MemoryStream) } }
    ) {
        $plan = New-ADSFPlan -Kind 'Test'
        { $plan | Add-ADSFPlanOperation -Type 'Test.Refus' -Target $Target } | Should -Throw -ErrorId 'ADSF.CORE.044*'
    }

    It 'accepte les attributs qui mentionnent un secret sans en contenir' {
        $plan = New-ADSFPlan -Kind 'Test'
        $operation = $plan | Add-ADSFPlanOperation -Type 'User.Set' -Target @{ PasswordNeverExpires = $false; 'msDS-KeyVersionNumber' = 2 }
        $operation.Target['PasswordNeverExpires'] | Should -BeFalse
    }

    It 'refuse de modifier un plan approuvé (ADSF.CORE.043)' {
        $plan = New-TestPlan
        $plan.Status = 'Approved'
        { $plan | Add-ADSFPlanOperation -Type 'Test.Ajout' -Target @{ Name = 'x' } } | Should -Throw -ErrorId 'ADSF.CORE.043*'
    }

    It 'refuse d''écraser un fichier sans -Force (ADSF.CORE.042)' {
        $plan = New-TestPlan
        $path = Join-Path -Path $TestDrive -ChildPath 'existant.json'
        $null = $plan | Export-ADSFPlan -Path $path -Confirm:$false
        { $plan | Export-ADSFPlan -Path $path -Confirm:$false } | Should -Throw -ErrorId 'ADSF.CORE.042*'
    }

    It 'refuse d''exporter un plan mal formé (ADSF.CORE.040)' {
        $plan = New-TestPlan
        $plan.Kind = ''
        { $plan | Export-ADSFPlan -Path (Join-Path -Path $TestDrive -ChildPath 'invalide.json') -Force -Confirm:$false } | Should -Throw -ErrorId 'ADSF.CORE.040*'
    }

    It 'importe un plan approuvé intact et refuse un plan approuvé modifié (ADSF.CORE.041)' {
        $plan = New-TestPlan
        $hash = Get-ADSFPlanHash -Plan $plan
        $plan.Status = 'Approved'
        $plan.Approval.By = 'RSSI ClientA'
        $plan.Approval.At = '2026-11-21T10:00:00.000Z'
        $plan.Approval.PlanSha256 = $hash
        $path = Join-Path -Path $TestDrive -ChildPath 'approuve.json'
        $null = $plan | Export-ADSFPlan -Path $path -Force -Confirm:$false
        (Import-ADSFPlan -Path $path).Status | Should -Be 'Approved'
        $text = [System.IO.File]::ReadAllText($path, $script:Utf8NoBom).Replace('t0-dupont', 't0-intrus')
        [System.IO.File]::WriteAllText($path, $text, $script:Utf8NoBom)
        { Import-ADSFPlan -Path $path } | Should -Throw -ErrorId 'ADSF.CORE.041*'
    }

    It 'sérialise de façon canonique, quel que soit l''ordre des clés ou la culture' {
        InModuleScope -ModuleName 'ADSF.Core' -ScriptBlock {
            $previous = [System.Threading.Thread]::CurrentThread.CurrentCulture
            try {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('fr-FR')
                $first = ConvertTo-ADSFCanonicalJson -InputObject ([ordered]@{ b = 1.5; a = @{ d = $true; c = $null } })
                $second = ConvertTo-ADSFCanonicalJson -InputObject ([ordered]@{ a = [ordered]@{ c = $null; d = $true }; b = 1.5 })
                $first | Should -BeExactly $second
                $first | Should -Match '1\.5'
                $first | Should -Not -Match '1,5'
            }
            finally {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = $previous
            }
        }
    }
}

Describe 'Test-ADSFIntegrity' {
    BeforeEach {
        $script:Root = Join-Path -Path $TestDrive -ChildPath ('framework-{0}' -f [guid]::NewGuid().ToString('N').Substring(0, 8))
        $null = New-Item -Path (Join-Path -Path $script:Root -ChildPath 'Modules') -ItemType Directory -Force
        [System.IO.File]::WriteAllText((Join-Path -Path $script:Root -ChildPath 'ADSecFramework.psd1'), '@{}')
        [System.IO.File]::WriteAllText((Join-Path -Path (Join-Path -Path $script:Root -ChildPath 'Modules') -ChildPath 'a.ps1'), '# a')
        $lines = foreach ($relative in @('ADSecFramework.psd1', 'Modules/a.ps1')) {
            $full = Join-Path -Path $script:Root -ChildPath $relative
            '{0}  {1}' -f (Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash.ToLowerInvariant(), $relative
        }
        [System.IO.File]::WriteAllText((Join-Path -Path $script:Root -ChildPath 'ADSecFramework.sha256'), (($lines -join "`n") + "`n"), $script:Utf8NoBom)
    }

    It 'valide un manifeste conforme' {
        $result = Test-ADSFIntegrity -Path $script:Root
        $result.Status | Should -Be 'Pass'
        $result.Data['Method'] | Should -Be 'Sha256Manifest'
    }

    It 'détecte un fichier modifié' {
        [System.IO.File]::WriteAllText((Join-Path -Path (Join-Path -Path $script:Root -ChildPath 'Modules') -ChildPath 'a.ps1'), '# modifié')
        (Test-ADSFIntegrity -Path $script:Root).Status | Should -Be 'Fail'
    }

    It 'détecte un fichier ajouté' {
        [System.IO.File]::WriteAllText((Join-Path -Path (Join-Path -Path $script:Root -ChildPath 'Modules') -ChildPath 'b.ps1'), '# ajout')
        (Test-ADSFIntegrity -Path $script:Root).Status | Should -Be 'Fail'
    }

    It 'détecte un fichier supprimé' {
        Remove-Item -LiteralPath (Join-Path -Path (Join-Path -Path $script:Root -ChildPath 'Modules') -ChildPath 'a.ps1')
        (Test-ADSFIntegrity -Path $script:Root).Status | Should -Be 'Fail'
    }

    It 'avertit sans catalogue ni manifeste (copie de développement)' {
        Remove-Item -LiteralPath (Join-Path -Path $script:Root -ChildPath 'ADSecFramework.sha256')
        $result = Test-ADSFIntegrity -Path $script:Root
        $result.Status | Should -Be 'Warn'
        $result.Code | Should -Be 'ADSF.CORE.021'
    }
}

Describe 'Remove-ADSFMissionData' {
    BeforeAll {
        $script:Environment = New-ADSFTestEnvironment -Root (Join-Path -Path $TestDrive -ChildPath 'purge')
        $script:Directory = Get-ADSFTestDirectoryData
        $script:SystemInfo = $null
        $script:ComputerDn = $null
        Register-DirectoryMock

        function script:New-MissionFolder {
            param([string]$Client, [string]$Reference, [datetime]$EndDate, [int]$RetentionDays = 30)
            $path = Join-Path -Path (Join-Path -Path $script:Environment.OutputRoot -ChildPath $Client) -ChildPath $Reference
            $null = New-Item -Path (Join-Path -Path $path -ChildPath 'RUN-20250101-100000-0000') -ItemType Directory -Force
            [System.IO.File]::WriteAllText((Join-Path -Path (Join-Path -Path $path -ChildPath 'RUN-20250101-100000-0000') -ChildPath 'snapshot.ndjson'), '{}')
            $info = [ordered]@{
                Client        = $Client
                Reference     = $Reference
                EndDate       = $EndDate.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
                RetentionDays = $RetentionDays
            }
            [System.IO.File]::WriteAllText((Join-Path -Path $path -ChildPath 'mission.json'), (ConvertTo-Json -InputObject $info), $script:Utf8NoBom)
            return $path
        }
    }

    AfterEach {
        Close-TestMission
    }

    It 'purge une session en conservant son archive' {
        $context = Enter-ADSFMission -Client 'ClientA' -Credential $script:Credential -SettingsPath $script:Environment.SettingsPath -WarningAction SilentlyContinue
        $summary = Exit-ADSFMission -Confirm:$false
        $result = Remove-ADSFMissionData -Client 'ClientA' -MissionReference 'M-2026-014' -RunId $context.RunId -KeepArchive -SettingsPath $script:Environment.SettingsPath -Force
        $result.Files | Should -BeGreaterThan 0
        $result.InventoryHash | Should -Match '^[0-9a-f]{64}$'
        Test-Path -LiteralPath $context.OutputPath | Should -BeFalse
        Test-Path -LiteralPath $summary.ArchivePath | Should -BeTrue
    }

    It 'refuse de purger la session ouverte (ADSF.CORE.052)' {
        $context = Enter-ADSFMission -Client 'ClientA' -Credential $script:Credential -SettingsPath $script:Environment.SettingsPath -WarningAction SilentlyContinue
        $null = Remove-ADSFMissionData -Client 'ClientA' -MissionReference 'M-2026-014' -SettingsPath $script:Environment.SettingsPath -Force -ErrorVariable purgeErrors -ErrorAction SilentlyContinue
        $purgeErrors[0].FullyQualifiedErrorId | Should -BeLike 'ADSF.CORE.052*'
        Test-Path -LiteralPath $context.OutputPath | Should -BeTrue
    }

    It 'signale des données introuvables (ADSF.CORE.051)' {
        $null = Remove-ADSFMissionData -Client 'ClientA' -MissionReference 'M-ABSENTE' -SettingsPath $script:Environment.SettingsPath -Force -ErrorVariable purgeErrors -ErrorAction SilentlyContinue
        $purgeErrors[0].FullyQualifiedErrorId | Should -BeLike 'ADSF.CORE.051*'
    }

    It 'ne supprime rien avec -WhatIf' {
        $path = New-MissionFolder -Client 'ClientW' -Reference 'M-WHATIF' -EndDate (Get-Date).AddDays(10)
        Remove-ADSFMissionData -Client 'ClientW' -MissionReference 'M-WHATIF' -SettingsPath $script:Environment.SettingsPath -WhatIf
        Test-Path -LiteralPath $path | Should -BeTrue
    }

    It 'purge une mission entière et le consigne' {
        $path = New-MissionFolder -Client 'ClientM' -Reference 'M-ENTIERE' -EndDate (Get-Date).AddDays(10)
        $result = Remove-ADSFMissionData -Client 'ClientM' -MissionReference 'M-ENTIERE' -SettingsPath $script:Environment.SettingsPath -Force
        $result.Files | Should -Be 2
        Test-Path -LiteralPath $path | Should -BeFalse
        $last = @([System.IO.File]::ReadAllLines((Join-Path -Path $script:Environment.OutputRoot -ChildPath 'purges.jsonl'), $script:Utf8NoBom))[-1] | ConvertFrom-Json
        $last.Mission | Should -Be 'M-ENTIERE'
        $last.InventoryHash | Should -Be $result.InventoryHash
    }

    It 'purge seulement les missions dont la conservation a expiré' {
        $expired = New-MissionFolder -Client 'ClientX' -Reference 'M-ANCIENNE' -EndDate (Get-Date).AddDays(-60) -RetentionDays 30
        $kept = New-MissionFolder -Client 'ClientX' -Reference 'M-RECENTE' -EndDate (Get-Date).AddDays(-10) -RetentionDays 30
        $results = @(Remove-ADSFMissionData -Expired -SettingsPath $script:Environment.SettingsPath -Force)
        @($results.Mission) | Should -Contain 'M-ANCIENNE'
        @($results.Mission) | Should -Not -Contain 'M-RECENTE'
        Test-Path -LiteralPath $expired | Should -BeFalse
        Test-Path -LiteralPath $kept | Should -BeTrue
    }

    It 'refuse un chemin hors du dossier de sortie' {
        InModuleScope -ModuleName 'ADSF.Core' -Parameters @{ Root = $script:Environment.OutputRoot } -ScriptBlock {
            param($Root)
            Test-ADSFPathWithin -Path (Join-Path -Path $Root -ChildPath 'ClientA') -Root $Root | Should -BeTrue
            Test-ADSFPathWithin -Path (Join-Path -Path (Join-Path -Path $Root -ChildPath '..') -ChildPath 'Profiles') -Root $Root | Should -BeFalse
            Test-ADSFPathWithin -Path $Root -Root $Root | Should -BeFalse
            Test-ADSFPathWithin -Path ($Root + '-autre') -Root $Root | Should -BeFalse
        }
    }
}

Describe 'Get-ADSFDirectoryAccount - lecture de tokenGroups' {
    BeforeAll {
        # Cmdlets ActiveDirectory simulées dans la portée d'ADSF.Core. Comme un vrai DC,
        # l'annuaire refuse tokenGroups dans une recherche qui n'est pas une lecture de base.
        InModuleScope -ModuleName 'ADSF.Core' -ScriptBlock {
            $script:TestDomainSid = 'S-1-5-21-1004336348-1177238915-682003330'
            $script:TestCalls = [System.Collections.Generic.List[string]]::new()
            function script:Get-ADUser {
                param($Identity, $Filter, $Properties, $Server, $Credential, $ErrorAction)
                $null = $Identity, $Filter, $Server, $Credential, $ErrorAction
                $script:TestCalls.Add(('Get-ADUser {0}' -f (@($Properties) -join ',')))
                if (@($Properties) -contains 'tokenGroups') {
                    throw 'L''opération de recherche demandée n''est prise en charge que pour les recherches de base'
                }
                [pscustomobject]@{
                    SamAccountName    = 'audit'
                    UserPrincipalName = 'audit@corp.exemple.fr'
                    DistinguishedName = 'CN=audit,CN=Users,DC=corp,DC=exemple,DC=fr'
                    SID               = [pscustomobject]@{ Value = ('{0}-1105' -f $script:TestDomainSid) }
                    primaryGroupID    = 513
                }
            }
            function script:Get-ADObject {
                param($SearchBase, $SearchScope, $LDAPFilter, $Properties, $Server, $Credential, $ErrorAction)
                $null = $LDAPFilter, $Server, $Credential, $ErrorAction
                $script:TestCalls.Add(('Get-ADObject {0} {1} {2}' -f $SearchScope, $SearchBase, (@($Properties) -join ',')))
                if (@($Properties) -contains 'tokenGroups' -and $SearchScope -ne 'Base') {
                    throw 'L''opération de recherche demandée n''est prise en charge que pour les recherches de base'
                }
                [pscustomobject]@{ tokenGroups = @([pscustomobject]@{ Value = ('{0}-512' -f $script:TestDomainSid) }, [pscustomobject]@{ Value = 'S-1-5-32-544' }) }
            }
            function script:Get-ADGroup {
                param($LDAPFilter, $Server, $Credential, $ErrorAction)
                $null = $LDAPFilter, $Server, $Credential, $ErrorAction
                $script:TestCalls.Add('Get-ADGroup')
            }
        }
        Mock -ModuleName 'ADSF.Core' -CommandName 'Assert-ADSFActiveDirectoryModule' -MockWith { }
    }

    AfterAll {
        InModuleScope -ModuleName 'ADSF.Core' -ScriptBlock {
            Remove-Item -Path 'Function:\Get-ADUser', 'Function:\Get-ADObject', 'Function:\Get-ADGroup' -ErrorAction SilentlyContinue
        }
    }

    It 'lit tokenGroups par une lecture de base du DN, jamais dans la recherche du compte' {
        $account = InModuleScope -ModuleName 'ADSF.Core' -ScriptBlock {
            $script:TestCalls.Clear()
            Get-ADSFDirectoryAccount -Identity 'CORP\audit' -Server 'dc01.corp.exemple.fr' -DomainSid $script:TestDomainSid
        }
        $calls = @(InModuleScope -ModuleName 'ADSF.Core' -ScriptBlock { $script:TestCalls.ToArray() })
        $account | Should -Not -BeNullOrEmpty
        $account.GroupSource | Should -Be 'tokenGroups'
        @($account.GroupSids) | Should -Contain 'S-1-5-21-1004336348-1177238915-682003330-512'
        @($account.GroupSids) | Should -Contain 'S-1-5-32-544'
        @($account.GroupSids) | Should -Contain 'S-1-5-21-1004336348-1177238915-682003330-513'
        $calls[0] | Should -Not -Match 'tokenGroups'
        $calls | Should -Contain 'Get-ADObject Base CN=audit,CN=Users,DC=corp,DC=exemple,DC=fr tokenGroups'
        $calls | Should -Not -Contain 'Get-ADGroup'
    }
}
