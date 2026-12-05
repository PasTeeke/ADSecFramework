#Requires -Version 5.1
# Tests unitaires d'ADSF.Configuration : schémas, règles de cohérence, paramètres globaux,
# profils clients et conventions de nommage.

BeforeAll {
    $repositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'ADSecFramework.psd1') -Force
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'Tests/Helpers/ADSF.TestHelpers.psm1') -Force
    Disable-ADSFTestWarning
    $script:RepositoryRoot = $repositoryRoot
    $script:Culture = [System.Globalization.CultureInfo]::InvariantCulture

    function script:New-ProfileData {
        param(
            [string]$StartDate = '2026-11-16',
            [string]$EndDate = '2026-12-18',
            [string]$ExecutionProfile = 'Standard',
            [object]$PrivilegedApproval = $null,
            [string[]]$Domains = @('corp.exemple.fr'),
            [string[]]$OUs = @(),
            [string]$Client = 'ClientA'
        )
        return @{
            SchemaVersion  = '1.0'
            Client         = $Client
            Mission        = @{
                Reference             = 'M-2026-014'
                Mandate               = 'BC-2026-0457'
                StartDate             = $StartDate
                EndDate               = $EndDate
                ExecutionProfile      = $ExecutionProfile
                PrivilegedApproval    = $PrivilegedApproval
                PasswordAuditApproval = $null
                Scope                 = @{ Domains = $Domains; OUs = $OUs }
                RetentionDays         = 90
            }
            Domain         = @{ Fqdn = 'corp.exemple.fr'; PreferredDC = $null }
            Thresholds     = @{ InactiveDays = 90; KrbtgtPasswordMaxAgeDays = 180; AdminPasswordMaxAgeDays = 365 }
            Naming         = @{}
            ExceptionsPath = $null
        }
    }
}

AfterAll {
    Enable-ADSFTestWarning
    Remove-Module -Name 'ADSecFramework', 'ADSF.TestHelpers' -Force -ErrorAction SilentlyContinue
}

Describe 'Exemples livrés' {
    It 'Config/<File> est conforme au schéma <Kind>' -ForEach @(
        @{ File = 'ADSF.Settings.Example.psd1'; Kind = 'Settings' }
        @{ File = 'Profiles/Exemple.psd1'; Kind = 'ClientProfile' }
        @{ File = 'Exceptions.Example.psd1'; Kind = 'Exceptions' }
    ) {
        $result = Test-ADSFConfiguration -Path (Join-Path -Path (Join-Path -Path $script:RepositoryRoot -ChildPath 'Config') -ChildPath $File) -Kind $Kind
        @($result.Errors | ForEach-Object -Process { '{0} : {1}' -f $_.Path, $_.Message }) | Should -BeNullOrEmpty
        $result.Status | Should -Not -Be 'Fail'
    }
}

Describe 'Test-ADSFConfiguration - profil client' {
    It 'accepte un profil valide' {
        (Test-ADSFConfiguration -Data (New-ProfileData) -Kind 'ClientProfile').Status | Should -Be 'Pass'
    }

    It 'refuse une date de fin antérieure au début' {
        $result = Test-ADSFConfiguration -Data (New-ProfileData -StartDate '2026-12-18' -EndDate '2026-11-16') -Kind 'ClientProfile'
        $result.Status | Should -Be 'Fail'
        @($result.Errors.Path) | Should -Contain 'Mission.EndDate'
    }

    It 'refuse une date mal formée' {
        (Test-ADSFConfiguration -Data (New-ProfileData -StartDate '16/11/2026') -Kind 'ClientProfile').Status | Should -Be 'Fail'
    }

    It 'refuse un profil d''exécution inconnu, y compris en casse différente' {
        (Test-ADSFConfiguration -Data (New-ProfileData -ExecutionProfile 'Admin') -Kind 'ClientProfile').Status | Should -Be 'Fail'
        (Test-ADSFConfiguration -Data (New-ProfileData -ExecutionProfile 'standard') -Kind 'ClientProfile').Status | Should -Be 'Fail'
    }

    It 'avertit pour un profil Privilégié sans autorisation écrite' {
        $result = Test-ADSFConfiguration -Data (New-ProfileData -ExecutionProfile 'Privileged') -Kind 'ClientProfile'
        $result.Status | Should -Be 'Warn'
        (Test-ADSFConfiguration -Data (New-ProfileData -ExecutionProfile 'Privileged' -PrivilegedApproval 'AUT-2026-118') -Kind 'ClientProfile').Status | Should -Be 'Pass'
    }

    It 'refuse un domaine hors périmètre' {
        (Test-ADSFConfiguration -Data (New-ProfileData -Domains @('autre.exemple.fr')) -Kind 'ClientProfile').Status | Should -Be 'Fail'
    }

    It 'refuse une OU de périmètre hors du domaine' {
        $result = Test-ADSFConfiguration -Data (New-ProfileData -OUs @('OU=Paris,DC=autre,DC=fr')) -Kind 'ClientProfile'
        $result.Status | Should -Be 'Fail'
        (Test-ADSFConfiguration -Data (New-ProfileData -OUs @('OU=Paris,DC=corp,DC=exemple,DC=fr')) -Kind 'ClientProfile').Status | Should -Be 'Pass'
    }

    It 'refuse le nom de client réservé « Profiles »' {
        (Test-ADSFConfiguration -Data (New-ProfileData -Client 'Profiles') -Kind 'ClientProfile').Status | Should -Be 'Fail'
    }

    It 'refuse une clé inconnue' {
        $data = New-ProfileData
        $data['Inconnu'] = 1
        $result = Test-ADSFConfiguration -Data $data -Kind 'ClientProfile'
        $result.Status | Should -Be 'Fail'
        @($result.Errors.Path) | Should -Contain 'Inconnu'
    }

    It 'refuse une clé obligatoire absente' {
        $data = New-ProfileData
        $data['Mission'].Remove('Reference')
        (Test-ADSFConfiguration -Data $data -Kind 'ClientProfile').Status | Should -Be 'Fail'
    }

    It 'refuse un type incorrect' {
        $data = New-ProfileData
        $data['Mission']['RetentionDays'] = 'quatre-vingt-dix'
        (Test-ADSFConfiguration -Data $data -Kind 'ClientProfile').Status | Should -Be 'Fail'
    }
}

Describe 'Test-ADSFConfiguration - dérogations' {
    BeforeAll {
        function script:New-ExceptionData {
            param([datetime]$ExpiresOn, [int]$Count = 1)
            $list = @()
            for ($index = 0; $index -lt $Count; $index++) {
                $list += @{
                    RuleId        = 'ADSF-KRB-004'
                    Scope         = 'CN=svc-erp,OU=Comptes de service,DC=corp,DC=exemple,DC=fr'
                    Justification = 'Application incompatible AES, migration planifiée.'
                    Owner         = 'Responsable ERP'
                    ApprovedBy    = 'RSSI'
                    ExpiresOn     = $ExpiresOn.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
                }
            }
            return @{ SchemaVersion = '1.0'; Exceptions = $list }
        }
    }

    It 'accepte une dérogation de six mois' {
        (Test-ADSFConfiguration -Data (New-ExceptionData -ExpiresOn (Get-Date).AddMonths(6)) -Kind 'Exceptions').Status | Should -Be 'Pass'
    }

    It 'refuse une dérogation de plus de douze mois' {
        (Test-ADSFConfiguration -Data (New-ExceptionData -ExpiresOn (Get-Date).AddMonths(13)) -Kind 'Exceptions').Status | Should -Be 'Fail'
    }

    It 'avertit pour une dérogation expirée' {
        (Test-ADSFConfiguration -Data (New-ExceptionData -ExpiresOn (Get-Date).AddDays(-1)) -Kind 'Exceptions').Status | Should -Be 'Warn'
    }

    It 'avertit pour une dérogation en double' {
        (Test-ADSFConfiguration -Data (New-ExceptionData -ExpiresOn (Get-Date).AddMonths(6) -Count 2) -Kind 'Exceptions').Status | Should -Be 'Warn'
    }

    It 'refuse un identifiant de règle mal formé' {
        $data = New-ExceptionData -ExpiresOn (Get-Date).AddMonths(6)
        $data['Exceptions'][0]['RuleId'] = 'KRB-4'
        (Test-ADSFConfiguration -Data $data -Kind 'Exceptions').Status | Should -Be 'Fail'
    }
}

Describe 'Test-ADSFConfiguration - fichiers' {
    It 'signale un fichier absent sans lever d''erreur' {
        $result = Test-ADSFConfiguration -Path (Join-Path -Path $TestDrive -ChildPath 'absent.psd1') -Kind 'Settings'
        $result.Status | Should -Be 'Fail'
        $result.Code | Should -Be 'ADSF.CFG.001'
    }

    It 'refuse un fichier qui contient des commandes' {
        $path = Join-Path -Path $TestDrive -ChildPath 'commande.psd1'
        [System.IO.File]::WriteAllText($path, "@{ SchemaVersion = '1.0'; OutputRoot = (Get-Date) }")
        $result = Test-ADSFConfiguration -Path $path -Kind 'Settings'
        $result.Status | Should -Be 'Fail'
        $result.Code | Should -Be 'ADSF.CFG.003'
    }
}

Describe 'Get-ADSFSetting' {
    BeforeAll {
        $script:Environment = New-ADSFTestEnvironment -Root $TestDrive
    }

    It 'lit le fichier indiqué et complète avec les valeurs par défaut' {
        $settings = Get-ADSFSetting -Path $script:Environment.SettingsPath
        $settings.OutputRoot | Should -Be $script:Environment.OutputRoot
        $settings.ProfilesPath | Should -Be $script:Environment.ProfilesPath
        $settings.Logging['MinimumLevel'] | Should -Be 'Debug'
        $settings.Reporting['Language'] | Should -Be 'fr-FR'
        $settings.OptionalModules['DSInternals'] | Should -BeFalse
        $settings.Security['RequireIntegrityForWrite'] | Should -BeTrue
        $settings.SourcePath | Should -Be $script:Environment.SettingsPath
    }

    It 'utilise la variable d''environnement ADSF_SETTINGS_PATH' {
        $previous = $env:ADSF_SETTINGS_PATH
        try {
            $env:ADSF_SETTINGS_PATH = $script:Environment.SettingsPath
            (Get-ADSFSetting).OutputRoot | Should -Be $script:Environment.OutputRoot
        }
        finally {
            $env:ADSF_SETTINGS_PATH = $previous
        }
    }

    It 'lève ADSF.CFG.001 pour un fichier absent' {
        { Get-ADSFSetting -Path (Join-Path -Path $TestDrive -ChildPath 'absent.psd1') } | Should -Throw -ErrorId 'ADSF.CFG.001*'
    }

    It 'lève ADSF.CFG.002 pour un fichier non conforme' {
        $path = Join-Path -Path $TestDrive -ChildPath 'invalide.psd1'
        [System.IO.File]::WriteAllText($path, "@{ SchemaVersion = '1.0'; Logging = @{ MinimumLevel = 'Bavard' } }")
        { Get-ADSFSetting -Path $path } | Should -Throw -ErrorId 'ADSF.CFG.002*'
    }
}

Describe 'Profils clients' {
    BeforeAll {
        $script:Environment = New-ADSFTestEnvironment -Root $TestDrive
        $script:Settings = Get-ADSFSetting -Path $script:Environment.SettingsPath
        $script:Start = New-Object -TypeName System.DateTime -ArgumentList 2026, 11, 16
        $script:End = New-Object -TypeName System.DateTime -ArgumentList 2026, 12, 18
    }

    It 'crée un profil valide, encodé en UTF-8 avec BOM, relu à l''identique' {
        $mandate = "Bon de commande n$([char]0x00B0) 457 de l$([char]0x2019)équipe d'O'Brien"
        $file = New-ADSFClientProfile -Client 'ClientB' -Domain 'corp.exemple.fr' -MissionReference 'M-2026-015' -Mandate $mandate -StartDate $script:Start -EndDate $script:End -Settings $script:Settings -Confirm:$false
        $bytes = [System.IO.File]::ReadAllBytes($file.FullName)
        ('{0:X2}{1:X2}{2:X2}' -f $bytes[0], $bytes[1], $bytes[2]) | Should -Be 'EFBBBF'
        $clientProfile = Get-ADSFClientProfile -Client 'ClientB' -Settings $script:Settings
        $clientProfile.Client | Should -Be 'ClientB'
        $clientProfile.Mission.Reference | Should -Be 'M-2026-015'
        $clientProfile.Mission.Mandate | Should -BeExactly $mandate
        $clientProfile.Mission.StartDate | Should -Be $script:Start
        $clientProfile.Mission.EndDate | Should -Be $script:End
        $clientProfile.Mission.ExecutionProfile | Should -Be 'Standard'
        @($clientProfile.Mission.Scope.Domains) | Should -Be @('corp.exemple.fr')
        $clientProfile.FileHash | Should -Match '^[0-9a-f]{64}$'
    }

    It 'refuse d''écraser un profil existant sans -Force' {
        { New-ADSFClientProfile -Client 'ClientB' -Domain 'corp.exemple.fr' -MissionReference 'M-2026-015' -StartDate $script:Start -EndDate $script:End -Settings $script:Settings -Confirm:$false } |
            Should -Throw -ErrorId 'ADSF.CFG.006*'
        { New-ADSFClientProfile -Client 'ClientB' -Domain 'corp.exemple.fr' -MissionReference 'M-2026-016' -StartDate $script:Start -EndDate $script:End -Settings $script:Settings -Force -Confirm:$false } |
            Should -Not -Throw
    }

    It 'refuse un profil incohérent avant toute écriture' {
        { New-ADSFClientProfile -Client 'ClientC' -Domain 'corp.exemple.fr' -MissionReference 'M-2026-017' -StartDate $script:End -EndDate $script:Start -Settings $script:Settings -Confirm:$false } |
            Should -Throw -ErrorId 'ADSF.CFG.007*'
        Test-Path -LiteralPath (Join-Path -Path $script:Environment.ProfilesPath -ChildPath 'ClientC.psd1') | Should -BeFalse
    }

    It 'n''écrit rien avec -WhatIf' {
        New-ADSFClientProfile -Client 'ClientD' -Domain 'corp.exemple.fr' -MissionReference 'M-2026-018' -StartDate $script:Start -EndDate $script:End -Settings $script:Settings -WhatIf
        Test-Path -LiteralPath (Join-Path -Path $script:Environment.ProfilesPath -ChildPath 'ClientD.psd1') | Should -BeFalse
    }

    It 'lève ADSF.CFG.005 pour un client inconnu' {
        { Get-ADSFClientProfile -Client 'Inconnu' -Settings $script:Settings } | Should -Throw -ErrorId 'ADSF.CFG.005*'
    }

    It 'renvoie les avertissements de cohérence' {
        $null = New-ADSFClientProfile -Client 'ClientE' -Domain 'corp.exemple.fr' -MissionReference 'M-2026-019' -StartDate $script:Start -EndDate $script:End -ExecutionProfile 'Privileged' -Settings $script:Settings -Confirm:$false -WarningAction SilentlyContinue
        $clientProfile = Get-ADSFClientProfile -Client 'ClientE' -Settings $script:Settings
        @($clientProfile.Warnings).Count | Should -BeGreaterThan 0
    }
}

Describe 'Get-ADSFNamingConvention' {
    It 'renvoie les conventions par défaut' {
        $naming = Get-ADSFNamingConvention
        $naming.GroupPattern | Should -Be 'T{Tier}-{Type}-{Name}'
        $naming.GmsaMaxLength | Should -Be 15
        $naming.OuNames['Tier0'] | Should -Be 'Tier0'
        $naming.OuNames['Paw'] | Should -Be 'PAW'
    }

    It 'applique les surcharges du profil client' {
        $clientProfile = Get-ADSFClientProfile -Path (Join-Path -Path $script:RepositoryRoot -ChildPath 'Config/Profiles/Exemple.psd1')
        $naming = Get-ADSFNamingConvention -ClientProfile $clientProfile
        $naming.OuNames['Workstations'] | Should -Be 'Postes'
        $naming.OuNames['Tier0'] | Should -Be 'Tier0'
    }
}

Describe 'Fonctions internes' {
    It 'ConvertTo-ADSFPsd1Literal conserve apostrophes et guillemets typographiques' {
        $value = "l$([char]0x2019)équipe d'O$([char]0x2018)Brien"
        $literal = InModuleScope -ModuleName 'ADSF.Configuration' -Parameters @{ Value = $value } -ScriptBlock {
            param($Value)
            ConvertTo-ADSFPsd1Literal -Value $Value
        }
        $path = Join-Path -Path $TestDrive -ChildPath 'literal.psd1'
        [System.IO.File]::WriteAllText($path, ('@{{ Value = {0} }}' -f $literal), (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $true))
        (Import-PowerShellDataFile -LiteralPath $path).Value | Should -BeExactly $value
    }

    It 'ConvertTo-ADSFPsd1Literal écrit $null, les booléens et les entiers' {
        InModuleScope -ModuleName 'ADSF.Configuration' -ScriptBlock {
            ConvertTo-ADSFPsd1Literal -Value $null | Should -Be '$null'
            ConvertTo-ADSFPsd1Literal -Value $true | Should -Be '$true'
            ConvertTo-ADSFPsd1Literal -Value 90 | Should -Be '90'
        }
    }

    It 'Merge-ADSFHashtable fusionne récursivement sans modifier la base' {
        InModuleScope -ModuleName 'ADSF.Configuration' -ScriptBlock {
            $base = @{ A = 1; B = @{ C = 2; D = 3 } }
            $merged = Merge-ADSFHashtable -Base $base -Override @{ B = @{ D = 4 }; E = 5 }
            $merged['A'] | Should -Be 1
            $merged['B']['C'] | Should -Be 2
            $merged['B']['D'] | Should -Be 4
            $merged['E'] | Should -Be 5
            $base['B']['D'] | Should -Be 3
        }
    }

    It 'Resolve-ADSFConfiguredPath développe %ProgramData%' {
        InModuleScope -ModuleName 'ADSF.Configuration' -ScriptBlock {
            $resolved = Resolve-ADSFConfiguredPath -Path '%ProgramData%\ADSecFramework'
            $resolved | Should -Not -Match '%'
            $resolved | Should -BeLike ('*{0}ADSecFramework' -f [System.IO.Path]::DirectorySeparatorChar)
        }
    }
}
