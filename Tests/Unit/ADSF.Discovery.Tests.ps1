#Requires -Version 5.1
# Tests unitaires d'ADSF.Discovery. L'annuaire est simulé (Tests/Helpers/ADSF.TestDirectory.ps1) :
# les fonctions privées de Private/DirectoryAccess.ps1 sont remplacées par des Mock.

BeforeAll {
    $repositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'ADSecFramework.psd1') -Force
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'Tests/Helpers/ADSF.TestHelpers.psm1') -Force
    Disable-ADSFTestWarning
    . (Join-Path -Path $repositoryRoot -ChildPath 'Tests/Helpers/ADSF.TestDirectory.ps1')
}

AfterAll {
    Enable-ADSFTestWarning
    Remove-Module -Name 'ADSecFramework', 'ADSF.TestHelpers' -Force -ErrorAction SilentlyContinue
}

Describe 'Get-ADSFTopology' {
    BeforeAll {
        Reset-TestDirectory
        Register-DirectoryMock
        $script:Context = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'topology')
        $script:Topology = Get-ADSFTopology
    }

    AfterAll {
        Close-TestMission
    }

    It 'exige une session de mission ou un contexte' {
        InModuleScope -ModuleName 'ADSF.Core' -ScriptBlock { $script:SavedContext = $script:ADSFContext; $script:ADSFContext = $null }
        try {
            { Get-ADSFTopology } | Should -Throw -ErrorId 'ADSF.CORE.003*'
        }
        finally {
            InModuleScope -ModuleName 'ADSF.Core' -ScriptBlock { $script:ADSFContext = $script:SavedContext }
        }
    }

    It 'lit toutes les parties de la topologie' {
        @($script:Topology.Parts | Where-Object -FilterScript { $_.Status -ne 'Collected' }) | Should -BeNullOrEmpty
        $script:Topology.Forest | Should -Be 'corp.exemple.fr'
        $script:Topology.Domain | Should -Be 'corp.exemple.fr'
        $script:Topology.DomainSid | Should -Be $script:CoreDirectory.DomainSid
        $script:Topology.ConfigurationNamingContext | Should -Be $script:ConfigNc
        $script:Topology.DomainControllersContainer | Should -Be ('OU=Domain Controllers,{0}' -f $script:DomainDn)
        @($script:Topology.Records.Type | Sort-Object -Unique) | Should -Be @('Domain', 'DomainController', 'Forest', 'Site')
        @($script:Topology.Trusts).Count | Should -Be 1
    }

    It 'porte la forêt et le domaine sur chaque enregistrement' {
        foreach ($record in @($script:Topology.Records) + @($script:Topology.Trusts)) {
            $record.Forest | Should -Be 'corp.exemple.fr'
            $record.Domain | Should -Be 'corp.exemple.fr'
            @($record.Keys) | Should -Be @('Type', 'Id', 'Forest', 'Domain', 'Data')
        }
    }

    It 'détecte les attributs facultatifs du schéma' {
        @($script:Topology.SchemaAttributes) | Should -Be @('msDS-AllowedToActOnBehalfOfOtherIdentity', 'msDS-GroupMSAMembership', 'msDS-KeyCredentialLink', 'msLAPS-PasswordExpirationTime')
    }

    It 'décrit la forêt : schéma, dSHeuristics, corbeille AD' {
        $forest = @($script:Topology.Records | Where-Object -FilterScript { $_.Type -eq 'Forest' })[0]
        $forest.Data.SchemaVersion | Should -Be 88
        $forest.Data.DSHeuristics | Should -Be '00000001'
        $forest.Data.TombstoneLifetimeDays | Should -Be 180
        $recycleBin = @($forest.Data.OptionalFeatures | Where-Object -FilterScript { $_.FeatureGuid -eq '766ddcd8-acd0-445e-f3b9-a7f9b6744f2a' })[0]
        $recycleBin.Enabled | Should -BeTrue
        @($forest.Data.OptionalFeatures | Where-Object -FilterScript { $_.FeatureGuid -eq '73e843ec-ec6c-4b4c-a7ec-3f4ee1b9c12f' })[0].Enabled | Should -BeFalse
    }

    It 'décrit le domaine et sa politique de mots de passe par défaut' {
        $domain = @($script:Topology.Records | Where-Object -FilterScript { $_.Type -eq 'Domain' })[0]
        $domain.Id | Should -Be $script:CoreDirectory.DomainSid
        $domain.Data.MachineAccountQuota | Should -Be 10
        $domain.Data.GpLinkCount | Should -Be 2
        $script:Topology.DefaultPasswordPolicy.MinPasswordLength | Should -Be 7
        $script:Topology.DefaultPasswordPolicy.ComplexityEnabled | Should -BeTrue
        $script:Topology.DefaultPasswordPolicy.MaxPasswordAgeDays | Should -Be 42
        $script:Topology.DefaultPasswordPolicy.LockoutDurationMinutes | Should -Be 30
        @($script:Topology.GpLinks.ContainerType) | Should -Be @('Domain', 'Site')
    }

    It 'décrit les DC avec leur version de Windows Server' {
        $controller = @($script:Topology.Records | Where-Object -FilterScript { $_.Type -eq 'DomainController' })[0]
        $controller.Data.OperatingSystemBuild | Should -Be 20348
        $controller.Data.WindowsServerVersion | Should -Be '2022'
        @($controller.Data.OperationMasterRoles) | Should -Be @('DomainNamingMaster', 'InfrastructureMaster', 'PDCEmulator', 'RIDMaster', 'SchemaMaster')
    }

    It 'décrit les sites et les approbations' {
        $site = @($script:Topology.Records | Where-Object -FilterScript { $_.Type -eq 'Site' })[0]
        @($site.Data.Subnets) | Should -Be @('10.1.0.0/16')
        $trust = @($script:Topology.Trusts)[0]
        $trust.Data.Direction | Should -Be 'Bidirectional'
        @($trust.Data.AttributeFlags) | Should -Be @('QUARANTINED_DOMAIN', 'FOREST_TRANSITIVE')
        $trust.Data.Sid | Should -Be 'S-1-5-21-1-2-3'
    }

    It 'journalise la lecture' {
        @(Get-ADSFLog -Path $script:Context.LogPath -Module 'ADSF.Discovery' -Action 'Topology.Read').Count | Should -BeGreaterThan 0
    }
}

Describe 'Get-ADSFTopology - dégradation' {
    BeforeAll {
        Reset-TestDirectory
        Register-DirectoryMock
    }

    AfterEach {
        Close-TestMission
        Reset-TestDirectory
    }

    It 'lève ADSF.DISC.001 sans RootDSE' {
        Mock -ModuleName 'ADSF.Discovery' -CommandName 'Get-ADSFDiscoveryRootDse' -MockWith { throw 'Serveur injoignable (simulation).' }
        $null = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'rootdse')
        { Get-ADSFTopology } | Should -Throw -ErrorId 'ADSF.DISC.001*'
    }

    It 'marque NotEvaluated une partie illisible et lit les autres' {
        Mock -ModuleName 'ADSF.Discovery' -CommandName 'Get-ADSFDiscoveryDomainController' -MockWith { throw 'Accès refusé (simulation).' }
        $null = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'part')
        $topology = Get-ADSFTopology -WarningAction SilentlyContinue
        $part = @($topology.Parts | Where-Object -FilterScript { $_.Name -eq 'DomainControllers' })[0]
        $part.Status | Should -Be 'NotEvaluated'
        $part.Cause | Should -Match 'Accès refusé'
        @($topology.Records | Where-Object -FilterScript { $_.Type -eq 'Forest' }).Count | Should -Be 1
        @($topology.Records | Where-Object -FilterScript { $_.Type -eq 'DomainController' }).Count | Should -Be 0
    }
}

Describe 'Test-ADSFTopologyLevel' {
    BeforeAll {
        Reset-TestDirectory
        Register-DirectoryMock
    }

    AfterEach {
        Close-TestMission
        Reset-TestDirectory
    }

    It 'accepte un domaine 2016 avec un DC 2022' {
        $null = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'ok')
        $result = Test-ADSFTopologyLevel
        $result.Status | Should -Be 'Pass'
        $result.Data.Controllers[0].WindowsServerVersion | Should -Be '2022'
    }

    It 'refuse l''écriture avec un DC 2012 R2 et signale un DC 2016' {
        $script:Controllers = @(
            @{ Name = 'DC01'; HostName = 'dc01.corp.exemple.fr'; OperatingSystem = 'Windows Server 2012 R2 Standard'; Version = '6.3 (9600)'; Roles = @() }
            @{ Name = 'DC02'; HostName = 'dc02.corp.exemple.fr'; OperatingSystem = 'Windows Server 2016 Standard'; Version = '10.0 (14393)'; Roles = @() }
            @{ Name = 'DC03'; HostName = 'dc03.corp.exemple.fr'; OperatingSystem = 'Windows Server'; Version = $null; Roles = @() }
        )
        $null = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'mixed')
        $result = Test-ADSFTopologyLevel
        $result.Status | Should -Be 'Fail'
        @($result.Errors.Code) | Should -Be @('ADSF.DISC.002')
        $result.Errors[0].Message | Should -Match '2012 R2'
        @($result.Warnings.Code | Sort-Object) | Should -Be @('ADSF.DISC.004', 'ADSF.DISC.005')
    }

    It 'refuse l''écriture avec un niveau fonctionnel antérieur à 2016' {
        $script:DomainMode = 'Windows2012R2Domain'
        $null = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'level')
        $result = Test-ADSFTopologyLevel
        @($result.Errors.Code) | Should -Be @('ADSF.DISC.003')
        $result.Errors[0].Path | Should -Be 'DomainMode'
    }

    It 'accepte une topologie relue depuis un snapshot' {
        $topology = [pscustomobject]@{
            Domain     = 'corp.exemple.fr'
            DomainMode = 'Windows2025Domain'
            ForestMode = 'Windows2025Forest'
            Records    = @([pscustomobject]@{ Type = 'DomainController'; Data = [pscustomobject]@{ HostName = 'dc09'; OperatingSystemBuild = 26100; WindowsServerVersion = '2025'; OperatingSystemVersion = '10.0 (26100)' } })
        }
        (Test-ADSFTopologyLevel -Topology $topology).Status | Should -Be 'Pass'
    }
}

Describe 'Fonctions internes de Discovery' {
    It 'convertit un SID binaire sans API Windows' {
        InModuleScope -ModuleName 'ADSF.Discovery' -ScriptBlock {
            $bytes = [byte[]]@(1, 5, 0, 0, 0, 0, 0, 5, 21, 0, 0, 0, 0x5C, 0xB2, 0xDD, 0x3B, 0x83, 0x2E, 0x2D, 0x46, 0x02, 0xA3, 0x8E, 0x28, 0xF4, 0x01, 0, 0)
            ConvertFrom-ADSFSidByteArray -Value $bytes | Should -Be 'S-1-5-21-1004384860-1177366147-680436482-500'
            ConvertFrom-ADSFSidByteArray -Value 'S-1-5-32-544' | Should -Be 'S-1-5-32-544'
            ConvertFrom-ADSFSidByteArray -Value ([byte[]]@(1, 2)) | Should -BeNullOrEmpty
        }
    }

    It 'traite les dates FILETIME « jamais » et « n''expire jamais »' {
        InModuleScope -ModuleName 'ADSF.Discovery' -ScriptBlock {
            ConvertFrom-ADSFFileTime -Value 0 | Should -BeNullOrEmpty
            ConvertFrom-ADSFFileTime -Value ([long]::MaxValue) | Should -BeNullOrEmpty
            ConvertFrom-ADSFFileTime -Value ([datetime]::new(2026, 3, 1, 12, 0, 0, [System.DateTimeKind]::Utc).ToFileTimeUtc()) | Should -Be '2026-03-01T12:00:00.000Z'
        }
    }

    It 'convertit les durées, « jamais » compris' {
        InModuleScope -ModuleName 'ADSF.Discovery' -ScriptBlock {
            ConvertFrom-ADSFInterval -Value ([long]::MinValue) | Should -BeNullOrEmpty
            ConvertFrom-ADSFInterval -Value ([long]-18000000000) | Should -Be 30
            ConvertFrom-ADSFInterval -Value ([timespan]::FromHours(2)) | Should -Be 120
        }
    }

    It 'trie par ordre ordinal, indépendamment de la culture' {
        InModuleScope -ModuleName 'ADSF.Discovery' -ScriptBlock {
            @(Get-ADSFSortedList -InputObject @('b', 'B', 'a', 'é', 'A')) | Should -Be @('A', 'B', 'a', 'b', 'é')
            @(Get-ADSFSortedList -InputObject @()).Count | Should -Be 0
        }
    }

    It 'reconnaît les versions de Windows Server et les niveaux fonctionnels' {
        InModuleScope -ModuleName 'ADSF.Discovery' -ScriptBlock {
            Get-ADSFOperatingSystemBuild -Version '10.0 (17763)' | Should -Be 17763
            Get-ADSFWindowsServerVersion -Build 17763 | Should -Be '2019'
            Get-ADSFWindowsServerVersion -Build 9600 | Should -Be '2012 R2'
            Get-ADSFFunctionalLevelYear -Mode 'Windows2012R2Domain' | Should -Be 2012.5
            Get-ADSFFunctionalLevelYear -Mode 'Windows2025Forest' | Should -Be 2025
        }
    }

    It 'obtient les identifiants de la session sans les exposer dans le contexte' {
        Reset-TestDirectory
        Register-DirectoryMock
        $context = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'credential')
        try {
            @($context.PSObject.Properties.Name) | Should -Not -Contain 'Credential'
            $parameters = InModuleScope -ModuleName 'ADSF.Discovery' -ScriptBlock { Get-ADSFDiscoveryDirectoryParameter -Server 'dc01.corp.exemple.fr' }
            $parameters['Server'] | Should -Be 'dc01.corp.exemple.fr'
            $parameters['Credential'].UserName | Should -Be 'CORP\audit'
            $parameters['ErrorAction'] | Should -Be 'Stop'
        }
        finally {
            Close-TestMission
        }
    }
}
