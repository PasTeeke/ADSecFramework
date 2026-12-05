#Requires -Version 5.1
# Tests unitaires d'ADSF.Inventory. L'annuaire et le SYSVOL sont simulés
# (Tests/Helpers/ADSF.TestDirectory.ps1) : aucun contrôleur de domaine n'est contacté.

BeforeAll {
    $repositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'ADSecFramework.psd1') -Force
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'Tests/Helpers/ADSF.TestHelpers.psm1') -Force
    Disable-ADSFTestWarning
    . (Join-Path -Path $repositoryRoot -ChildPath 'Tests/Helpers/ADSF.TestDirectory.ps1')
    $script:FixturePath = Join-Path -Path $repositoryRoot -ChildPath 'Tests/Fixtures/Snapshots/corp.exemple.fr'

    function script:Get-TestRecord {
        param([string]$Collection)
        return @(Import-ADSFSnapshot -Collection $Collection)
    }

    function script:Get-TestEntry {
        param([object]$Snapshot, [string]$Name)
        return @($Snapshot.Collections | Where-Object -FilterScript { $_.Name -eq $Name })[0]
    }
}

AfterAll {
    Enable-ADSFTestWarning
    Remove-Module -Name 'ADSecFramework', 'ADSF.TestHelpers' -Force -ErrorAction SilentlyContinue
}

Describe 'Get-ADSFCollection' {
    It 'liste les quatorze collections dans l''ordre, avec une description' {
        $collections = @(Get-ADSFCollection)
        @($collections.Name) | Should -Be @('topology', 'trusts', 'passwordpolicies', 'ous', 'users', 'computers', 'groups', 'serviceaccounts', 'gpos', 'gpolinks', 'sysvol', 'acls', 'permissions', 'tier0hints')
        @($collections | Where-Object -FilterScript { [string]::IsNullOrEmpty($_.Description) }) | Should -BeNullOrEmpty
        @($collections.File) | Should -Contain 'users.ndjson'
        @($collections.Profile | Sort-Object -Unique) | Should -Be @('Standard')
    }

    It 'propose à New-ADSFSnapshot et Import-ADSFSnapshot exactement les mêmes collections' {
        foreach ($command in @('New-ADSFSnapshot', 'Import-ADSFSnapshot')) {
            $validateSet = (Get-Command -Name $command).Parameters['Collection'].Attributes |
                Where-Object -FilterScript { $_ -is [System.Management.Automation.ValidateSetAttribute] }
            @($validateSet.ValidValues) | Should -Be @(Get-ADSFCollection).Name
        }
    }
}

Describe 'New-ADSFSnapshot - snapshot complet' {
    BeforeAll {
        Reset-TestDirectory
        Register-DirectoryMock
        $script:Context = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'complete')
        $script:Snapshot = New-ADSFSnapshot
    }

    AfterAll {
        Close-TestMission
    }

    It 'exige une session de mission ouverte' {
        InModuleScope -ModuleName 'ADSF.Core' -ScriptBlock { $script:SavedContext = $script:ADSFContext; $script:ADSFContext = $null }
        try {
            { New-ADSFSnapshot } | Should -Throw -ErrorId 'ADSF.CORE.003*'
        }
        finally {
            InModuleScope -ModuleName 'ADSF.Core' -ScriptBlock { $script:ADSFContext = $script:SavedContext }
        }
    }

    It 'écrit un dossier de snapshot dans le dossier de session' {
        $script:Snapshot.SnapshotId | Should -Match '^SNP-\d{8}-\d{6}-[0-9a-f]{4}$'
        $script:Snapshot.Path | Should -Be (Join-Path -Path (Join-Path -Path $script:Context.OutputPath -ChildPath 'Snapshot') -ChildPath $script:Snapshot.SnapshotId)
        $script:Snapshot.Status | Should -Be 'Complete'
        $script:Snapshot.Forest | Should -Be 'corp.exemple.fr'
        $script:Snapshot.Account | Should -Be 'audit'
        $script:Snapshot.ExecutionProfile | Should -Be 'Standard'
        $files = @(Get-ChildItem -LiteralPath $script:Snapshot.Path -File | ForEach-Object -Process { $_.Name } | Sort-Object)
        $files | Should -Be @('acls.ndjson', 'computers.ndjson', 'gpolinks.ndjson', 'gpos.ndjson', 'groups.ndjson', 'manifest.json', 'ous.ndjson',
            'passwordpolicies.ndjson', 'permissions.ndjson', 'serviceaccounts.ndjson', 'sysvol.ndjson', 'tier0hints.ndjson', 'topology.ndjson', 'trusts.ndjson', 'users.ndjson')
    }

    It 'déclare chaque collection avec son statut, son nombre d''objets et son empreinte' {
        foreach ($entry in $script:Snapshot.Collections) {
            $entry.Status | Should -Be 'Collected'
            $entry.File | Should -Be ('{0}.ndjson' -f $entry.Name)
            (Get-FileHash -LiteralPath (Join-Path -Path $script:Snapshot.Path -ChildPath $entry.File) -Algorithm SHA256).Hash.ToLowerInvariant() | Should -Be $entry.Sha256
        }
        $counts = @{}
        foreach ($entry in $script:Snapshot.Collections) { $counts[$entry.Name] = $entry.RecordCount }
        $counts['topology'] | Should -Be 4
        $counts['trusts'] | Should -Be 1
        $counts['passwordpolicies'] | Should -Be 2
        $counts['ous'] | Should -Be 4
        $counts['users'] | Should -Be 5
        $counts['computers'] | Should -Be 5
        $counts['groups'] | Should -Be 4
        $counts['serviceaccounts'] | Should -Be 1
        $counts['gpos'] | Should -Be 3
        $counts['gpolinks'] | Should -Be 4
        $counts['sysvol'] | Should -Be 4
        (Get-TestEntry -Snapshot $script:Snapshot -Name 'topology').RecordTypes.DomainController | Should -Be 1
    }

    It 'renvoie des collections affichables et comparables, comme le manifeste relu' {
        foreach ($entry in $script:Snapshot.Collections) {
            $entry | Should -BeOfType [pscustomobject]
            $entry.PSObject.TypeNames[0] | Should -Be 'ADSF.SnapshotCollection'
            @($entry.PSObject.Properties.Name) | Should -Be @('Name', 'File', 'Status', 'Cause', 'RecordCount', 'RecordTypes', 'DurationMs', 'Sha256')
        }
        $altered = @($script:Snapshot.Collections | ForEach-Object -Process { [pscustomobject]@{ Name = $_.Name; Sha256 = $_.Sha256 } })
        $altered[0].Sha256 = '0' * 64
        @(Compare-Object -ReferenceObject $script:Snapshot.Collections -DifferenceObject $altered -Property Name, Sha256).Count | Should -Be 2
        $relu = Import-ADSFSnapshot -Path $script:Snapshot.Path -Manifest
        @(Compare-Object -ReferenceObject $script:Snapshot.Collections -DifferenceObject @($relu.Collections) -Property Name, Status, RecordCount, Sha256) | Should -BeNullOrEmpty
    }

    It 'écrit des lignes triées, en UTF-8 sans BOM, avec forêt et domaine' {
        $path = Join-Path -Path $script:Snapshot.Path -ChildPath 'users.ndjson'
        $bytes = [System.IO.File]::ReadAllBytes($path)
        ('{0:X2}{1:X2}{2:X2}' -f $bytes[0], $bytes[1], $bytes[2]) | Should -Not -Be 'EFBBBF'
        $ids = [System.Collections.Generic.List[string]]::new()
        foreach ($line in [System.IO.File]::ReadAllLines($path, $script:Utf8NoBom)) {
            $item = $line | ConvertFrom-Json
            @($item.PSObject.Properties.Name) | Should -Be @('Type', 'Id', 'Forest', 'Domain', 'Data')
            $item.Forest | Should -Be 'corp.exemple.fr'
            $item.Domain | Should -Be 'corp.exemple.fr'
            $ids.Add([string]$item.Id)
        }
        $sorted = $ids.ToArray()
        [System.Array]::Sort($sorted, [System.StringComparer]::Ordinal)
        $ids.ToArray() | Should -Be $sorted
    }

    It 'produit un snapshot conforme au schéma et confirmé par le journal' {
        $result = Test-ADSFSnapshot -LogPath $script:Context.LogPath
        $result.Errors | ForEach-Object -Process { $_.Message } | Should -BeNullOrEmpty
        $result.Status | Should -Be 'Pass'
        $result.Data.SnapshotId | Should -Be $script:Snapshot.SnapshotId
        $result.Data.ManifestSha256 | Should -Be $script:Snapshot.ManifestSha256
    }

    It 'donne les mêmes fichiers pour deux collectes d''un annuaire inchangé' {
        $second = New-ADSFSnapshot
        $second.SnapshotId | Should -Not -Be $script:Snapshot.SnapshotId
        foreach ($entry in $script:Snapshot.Collections) {
            (Get-TestEntry -Snapshot $second -Name $entry.Name).Sha256 | Should -Be $entry.Sha256 -Because $entry.Name
        }
        (Import-ADSFSnapshot -Manifest).SnapshotId | Should -Be $second.SnapshotId
    }

    It 'ne demande jamais tous les attributs ni un attribut de secret' {
        $requested = @($script:Requests | ForEach-Object -Process { $_.Properties })
        $requested | Should -Not -Contain '*'
        foreach ($secret in @('unicodePwd', 'ms-Mcs-AdmPwd', 'msLAPS-Password', 'msLAPS-EncryptedPassword', 'msDS-ManagedPassword', 'msFVE-RecoveryPassword', 'supplementalCredentials')) {
            $requested | Should -Not -Contain $secret
        }
    }

    It 'ne demande un attribut facultatif que si le schéma le connaît' {
        $requested = @($script:Requests | ForEach-Object -Process { $_.Properties })
        $requested | Should -Contain 'msLAPS-PasswordExpirationTime'
        $requested | Should -Not -Contain 'ms-Mcs-AdmPwdExpirationTime'
    }

    It 'reprend la topologie et les approbations de Discovery' {
        @(Get-TestRecord -Collection 'topology' | ForEach-Object -Process { $_.Type } | Sort-Object) | Should -Be @('Domain', 'DomainController', 'Forest', 'Site')
        @(Get-TestRecord -Collection 'trusts')[0].Data.Type | Should -Be 'Uplevel'
    }

    It 'collecte la politique de mots de passe par défaut et les PSO' {
        $policies = @(Get-TestRecord -Collection 'passwordpolicies')
        $default = @($policies | Where-Object -FilterScript { $_.Data.Kind -eq 'Default' })[0]
        $default.Id | Should -Be $script:CoreDirectory.DomainSid
        $default.Data.MaxPasswordAgeDays | Should -Be 42
        $pso = @($policies | Where-Object -FilterScript { $_.Data.Kind -eq 'FineGrained' })[0]
        $pso.Data.Precedence | Should -Be 10
        $pso.Data.MaxPasswordAgeDays | Should -Be 365
        $pso.Data.LockoutDurationMinutes | Should -BeNullOrEmpty
    }

    It 'collecte les utilisateurs : identités bien connues, indicateurs, dates, Key Credential' {
        $users = @(Get-TestRecord -Collection 'users')
        $krbtgt = @($users | Where-Object -FilterScript { $_.Data.SamAccountName -eq 'krbtgt' })[0]
        $krbtgt.Data.WellKnown | Should -Be 'D-502'
        $krbtgt.Data.Enabled | Should -BeFalse
        $krbtgt.Data.PasswordLastSet | Should -Be '2026-01-15T08:30:00.000Z'
        $admin = @($users | Where-Object -FilterScript { $_.Data.WellKnown -eq 'D-500' })[0]
        @($admin.Data.UacFlags) | Should -Contain 'DONT_EXPIRE_PASSWORD'
        $admin.Data.LastLogonTimestamp | Should -BeNullOrEmpty
        $service = @($users | Where-Object -FilterScript { $_.Data.SamAccountName -eq 'svc-sql' })[0]
        @($service.Data.UacFlags) | Should -Contain 'DONT_REQ_PREAUTH'
        @($service.Data.EncryptionTypes) | Should -Be @('RC4-HMAC')
        $service.Data.KeyCredentialCount | Should -Be 2
        $service.Data.WhenCreated | Should -Be '2020-05-04T10:00:00.000Z'
        @(@($users | Where-Object -FilterScript { $_.Data.SamAccountName -eq 'j.martin' })[0].Data.SidHistory) | Should -Be @('S-1-5-21-9-8-7-500')
    }

    It 'collecte les ordinateurs : délégation, RBCD, LAPS sans mot de passe' {
        $computers = @(Get-TestRecord -Collection 'computers')
        @(@($computers | Where-Object -FilterScript { $_.Data.SamAccountName -eq 'DC01$' })[0].Data.UacFlags) | Should -Contain 'TRUSTED_FOR_DELEGATION'
        $workstation = @($computers | Where-Object -FilterScript { $_.Data.SamAccountName -eq 'PC042$' })[0]
        $workstation.Data.WindowsLapsExpiration | Should -Be '2026-12-01T00:00:00.000Z'
        $workstation.Data.LegacyLapsExpiration | Should -BeNullOrEmpty
        $workstation.Data.AllowedToActOnBehalfSddl | Should -Match '682003330-1105'
    }

    It 'collecte les comptes de service gérés' {
        $account = @(Get-TestRecord -Collection 'serviceaccounts')[0]
        $account.Data.Kind | Should -Be 'GroupManagedServiceAccount'
        $account.Data.PasswordReadersSddl | Should -Match '682003330-1202'
    }

    It 'collecte les groupes et leurs membres directs, triés' {
        $groups = @(Get-TestRecord -Collection 'groups')
        $admins = @($groups | Where-Object -FilterScript { $_.Data.WellKnown -eq 'D-512' })[0]
        $admins.Data.GroupScope | Should -Be 'Global'
        $admins.Data.GroupCategory | Should -Be 'Security'
        $admins.Data.MembersComplete | Should -BeTrue
        $admins.Data.MembersSource | Should -Be 'member'
        @($admins.Data.Members) | Should -Be @(('CN=Administrateur,CN=Users,{0}' -f $script:DomainDn), ('CN=svc-sql,OU=Paris,{0}' -f $script:DomainDn))
    }

    It 'collecte les GPO et leurs liens' {
        $default = @(Get-TestRecord -Collection 'gpos' | Where-Object -FilterScript { $_.Id -eq '{31B2F340-016D-11D2-945F-00C04FB984F9}' })[0]
        $default.Data.UserVersion | Should -Be 3
        $default.Data.ComputerVersion | Should -Be 5
        $links = @(Get-TestRecord -Collection 'gpolinks' | Where-Object -FilterScript { $_.Data.ContainerType -eq 'Domain' } | Sort-Object -Property { $_.Data.LinkOrder })
        $links[0].Data.LinkOrder | Should -Be 1
        $links[0].Data.Enforced | Should -BeTrue
        $links[1].Data.Enabled | Should -BeFalse
        @(Get-TestRecord -Collection 'gpolinks' | ForEach-Object -Process { $_.Data.ContainerType } | Sort-Object -Unique) | Should -Be @('Domain', 'OrganizationalUnit', 'Site')
    }

    It 'collecte le SYSVOL : version, modèle de sécurité, préférences, scripts, GPT orphelin' {
        $sysvol = @(Get-TestRecord -Collection 'sysvol')
        $default = @($sysvol | Where-Object -FilterScript { $_.Id -eq '{31B2F340-016D-11D2-945F-00C04FB984F9}' })[0]
        $default.Data.FolderExists | Should -BeTrue
        $default.Data.HasGroupPolicyContainer | Should -BeTrue
        $default.Data.GptVersion | Should -Be 196613
        $default.Data.UserVersion | Should -Be 3
        $default.Data.ComputerVersion | Should -Be 5
        $default.Data.SecurityTemplate.'System Access'.MinimumPasswordLength | Should -Be '7'
        $default.Data.SecurityTemplate.'Privilege Rights'.SeBackupPrivilege | Should -Be '*S-1-5-32-544,*S-1-5-32-551'
        @($default.Data.SecurityTemplate.PSObject.Properties.Name) | Should -Not -Contain 'Unicode'
        $controllers = @($sysvol | Where-Object -FilterScript { $_.Id -eq '{6AC1786C-016F-11D2-945F-00C04FB984F9}' })[0]
        $controllers.Data.FileCount | Should -Be 4
        @($controllers.Data.Preferences)[0].HasCpassword | Should -BeTrue
        @($controllers.Data.Preferences)[0].Kind | Should -Be 'Groups'
        @($controllers.Data.Scripts)[0].Command | Should -Be '\\srv01\scripts\inventaire.cmd'
        @($sysvol | Where-Object -FilterScript { $_.Id -eq '{0BADC0DE-0000-4000-8000-000000000001}' })[0].Data.HasGroupPolicyContainer | Should -BeFalse
        @($sysvol | Where-Object -FilterScript { $_.Id -eq '{8D3B2F1A-1111-4E2B-9C3D-0A1B2C3D4E5F}' })[0].Data.FolderExists | Should -BeFalse
    }

    It 'ne copie ni le cpassword ni les paramètres des scripts' {
        $text = [System.IO.File]::ReadAllText((Join-Path -Path $script:Snapshot.Path -ChildPath 'sysvol.ndjson'), $script:Utf8NoBom)
        $text | Should -Not -Match 'j1Uyj3Vx8TY9LtLZil2uAuZkFQA'
        $text | Should -Not -Match 'Secret123'
    }

    It 'collecte les ACL des objets sensibles sans doublon' {
        $acls = @(Get-TestRecord -Collection 'acls')
        @($acls | Where-Object -FilterScript { $_.Data.Reason -eq 'DomainRoot' })[0].Data.Owner | Should -Be 'BA'
        @($acls | Where-Object -FilterScript { $_.Data.Reason -eq 'GroupPolicy' }).Count | Should -Be 3
        $acls.Count | Should -Be @($acls.Id | Sort-Object -Unique).Count
    }

    It 'lit les GUID du filtre de permissions dans le schéma et les droits étendus de la forêt' {
        $records = @(Get-TestRecord -Collection 'permissions')
        $filter = @($records | Where-Object -FilterScript { $_.Type -eq 'PermissionFilter' })[0].Data
        $filter.Version | Should -Be '1.2'
        @($filter.Attributes) | Should -Contain 'member'
        @($filter.Attributes) | Should -Contain 'msDS-KeyCredentialLink'
        @($filter.ExtendedRights) | Should -Contain 'DS-Replication-Get-Changes-All'
        @($filter.Confidential) | Should -Be @('adsfTestConfidential')
        @($filter.SkippedSids) | Should -Contain 'S-1-5-18'
        @($filter.SkippedSids) | Should -Contain ('{0}-512' -f $script:DomainSid)
        @($records | Where-Object -FilterScript { $_.Type -eq 'ClassDefault' }).Count | Should -Be 8
    }

    It 'garde les ACE dangereuses et les propriétaires hors Tier 0, sans les ACE des administrateurs' {
        $records = @(Get-TestRecord -Collection 'permissions' | Where-Object -FilterScript { $_.Type -eq 'Permission' })
        $byDn = @{}
        foreach ($record in $records) { $byDn[$record.Data.DistinguishedName] = $record.Data }
        $root = $byDn[$script:DomainDn]
        @($root.Aces | Where-Object -FilterScript { $_.Sid -eq ('{0}-1106' -f $script:DomainSid) }).ObjectTypeName |
            Sort-Object | Should -Be @('DS-Replication-Get-Changes', 'DS-Replication-Get-Changes-All')
        $admins = $byDn[('CN=Admins,CN=Users,{0}' -f $script:DomainDn)]
        $admins.DaclProtected | Should -BeTrue
        @($admins.Aces).Count | Should -Be 1
        $admins.Aces[0].Sid | Should -Be ('{0}-1402' -f $script:DomainSid)
        $admins.Aces[0].Rights | Should -Be @('GenericAll')
        $byDn[('CN=PC042,OU=Postes,OU=Paris,{0}' -f $script:DomainDn)].Owner | Should -Be ('{0}-1106' -f $script:DomainSid)
        $sync = $byDn[('CN=SRV-SYNC,OU=Lyon,{0}' -f $script:DomainDn)]
        $sync.Aces[0].ObjectTypeName | Should -Be 'msDS-AllowedToActOnBehalfOfOtherIdentity'
        $byDn.ContainsKey(('CN=krbtgt,CN=Users,{0}' -f $script:DomainDn)) | Should -BeFalse
        @($records.Data.Aces | Where-Object -FilterScript { $_.Sid -eq ('{0}-512' -f $script:DomainSid) -or $_.Sid -eq 'S-1-5-18' }) | Should -BeNullOrEmpty
    }

    It 'relève les indices d''actifs Tier 0 sans conserver la description du compte MSOL_' {
        $hints = @(Get-TestRecord -Collection 'tier0hints')
        $byKind = @{}
        foreach ($hint in $hints) { $byKind[$hint.Data.Kind] = $hint.Data }
        $byKind['CertificationAuthority'].ServerName | Should -Be 'pki01.corp.exemple.fr'
        $byKind['EntraConnectAccount'].ServerName | Should -Be 'SRV-SYNC'
        $byKind['EntraSsoAccount'].PasswordLastSet | Should -Be '2024-03-01T00:00:00.000Z'
        $text = [System.IO.File]::ReadAllText((Join-Path -Path $script:Snapshot.Path -ChildPath 'tier0hints.ndjson'), $script:Utf8NoBom)
        $text | Should -Not -Match 'installation identifier'
    }
}

Describe 'New-ADSFSnapshot - simulation, sélection et dégradation' {
    BeforeAll {
        Reset-TestDirectory
        Register-DirectoryMock
    }

    AfterEach {
        Close-TestMission
        Reset-TestDirectory
    }

    It 'n''écrit rien avec -WhatIf' {
        $context = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'whatif')
        New-ADSFSnapshot -WhatIf | Should -BeNullOrEmpty
        Test-Path -LiteralPath (Join-Path -Path $context.OutputPath -ChildPath 'Snapshot') | Should -BeFalse
    }

    It 'limite la collecte aux collections demandées' {
        $null = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'select')
        $snapshot = New-ADSFSnapshot -Collection 'groups', 'gpos'
        @($snapshot.Collections | Where-Object -FilterScript { $_.Status -eq 'Skipped' }).Count | Should -Be 12
        @(Get-ChildItem -LiteralPath $snapshot.Path -Filter '*.ndjson' | ForEach-Object -Process { $_.Name } | Sort-Object) | Should -Be @('gpos.ndjson', 'groups.ndjson')
        (Test-ADSFSnapshot).Status | Should -Be 'Pass'
        @(Import-ADSFSnapshot | ForEach-Object -Process { $_.Type } | Sort-Object -Unique) | Should -Be @('Group', 'GroupPolicy')
    }

    It 'marque NotEvaluated un SYSVOL inaccessible et poursuit' {
        $script:SysvolAvailable = $false
        $context = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'sysvol')
        $snapshot = New-ADSFSnapshot -ErrorVariable collectErrors -ErrorAction SilentlyContinue
        $snapshot.Status | Should -Be 'Partial'
        $entry = Get-TestEntry -Snapshot $snapshot -Name 'sysvol'
        $entry.Status | Should -Be 'NotEvaluated'
        $entry.Cause | Should -Match 'runas /netonly'
        $entry.File | Should -BeNullOrEmpty
        @($collectErrors | Where-Object -FilterScript { $_ -is [System.Management.Automation.ErrorRecord] -and $_.FullyQualifiedErrorId -like 'ADSF.INV.001*' }).Count | Should -Be 1
        (Get-TestEntry -Snapshot $snapshot -Name 'users').Status | Should -Be 'Collected'
        (Test-ADSFSnapshot -LogPath $context.LogPath).Status | Should -Be 'Pass'
    }

    It 'marque Partial la topologie si une partie manque, et NotEvaluated les approbations illisibles' {
        Mock -ModuleName 'ADSF.Discovery' -CommandName 'Get-ADSFDiscoveryDomainController' -MockWith { throw 'Accès refusé (simulation).' }
        Mock -ModuleName 'ADSF.Discovery' -CommandName 'Get-ADSFDiscoveryObject' -ParameterFilter { $LDAPFilter -eq '(objectClass=trustedDomain)' } -MockWith { throw 'Conteneur illisible (simulation).' }
        $null = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'topologypartial')
        $snapshot = New-ADSFSnapshot -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
        $topology = Get-TestEntry -Snapshot $snapshot -Name 'topology'
        $topology.Status | Should -Be 'Partial'
        $topology.Cause | Should -Match 'DomainControllers'
        (Get-TestEntry -Snapshot $snapshot -Name 'trusts').Status | Should -Be 'NotEvaluated'
        (Test-ADSFSnapshot).Status | Should -Be 'Pass'
    }

    It 'relit par memberOf les membres d''un groupe au-delà de la limite d''ADWS' {
        InModuleScope -ModuleName 'ADSF.Inventory' -ScriptBlock { $script:SavedLimit = $script:MemberValueLimit; $script:MemberValueLimit = 2 }
        try {
            $null = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'members')
            $null = New-ADSFSnapshot -Collection 'groups'
            $admins = @(Import-ADSFSnapshot -Collection 'groups' | Where-Object -FilterScript { $_.Data.WellKnown -eq 'D-512' })[0]
            $admins.Data.MembersSource | Should -Be 'memberOf'
            $admins.Data.MembersComplete | Should -BeTrue
            $admins.Data.MemberCount | Should -Be 2
        }
        finally {
            InModuleScope -ModuleName 'ADSF.Inventory' -ScriptBlock { $script:MemberValueLimit = $script:SavedLimit }
        }
    }

    It 'lève ADSF.DISC.001 sans topologie et n''écrit aucun manifeste' {
        Mock -ModuleName 'ADSF.Discovery' -CommandName 'Get-ADSFDiscoveryRootDse' -MockWith { throw 'Serveur injoignable (simulation).' }
        $context = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'nodiscovery')
        { New-ADSFSnapshot } | Should -Throw -ErrorId 'ADSF.DISC.001*'
        @(Get-ChildItem -LiteralPath $context.OutputPath -Recurse -Filter 'manifest.json') | Should -BeNullOrEmpty
    }
}

Describe 'New-ADSFSnapshot - périmètre limité à des OU' {
    BeforeAll {
        Reset-TestDirectory
        Register-DirectoryMock
        $null = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'scope') -ScopeOUs @(('OU=Paris,{0}' -f $script:DomainDn))
        $script:Snapshot = New-ADSFSnapshot
    }

    AfterAll {
        Close-TestMission
    }

    It 'consigne le périmètre dans le manifeste' {
        @($script:Snapshot.ScopeOUs) | Should -Be @(('OU=Paris,{0}' -f $script:DomainDn))
    }

    It 'garde les OU du périmètre et l''OU des contrôleurs de domaine' {
        @(Get-TestRecord -Collection 'ous' | ForEach-Object -Process { $_.Data.Name } | Sort-Object) | Should -Be @('Domain Controllers', 'Paris', 'Postes')
    }

    It 'garde les comptes du périmètre et les identités bien connues' {
        @(Get-TestRecord -Collection 'users' | ForEach-Object -Process { $_.Data.SamAccountName } | Sort-Object) | Should -Be @('admin.local', 'krbtgt', 'svc-sql')
        @(Get-TestRecord -Collection 'groups' | ForEach-Object -Process { $_.Data.SamAccountName } | Sort-Object) | Should -Be @('GG-Paris', 'grp-512', 'grp-544')
        @(Get-TestRecord -Collection 'computers' | ForEach-Object -Process { $_.Data.SamAccountName }) | Should -Be @('PC042$')
    }

    It 'garde les liens de GPO de l''OU des contrôleurs de domaine' {
        @(Get-TestRecord -Collection 'gpolinks' | Where-Object -FilterScript { $_.Data.ContainerType -eq 'OrganizationalUnit' } | ForEach-Object -Process { $_.Data.ContainerDistinguishedName }) | Should -Be @(('OU=Domain Controllers,{0}' -f $script:DomainDn))
    }
}

Describe 'Test-ADSFSnapshot et Import-ADSFSnapshot - altérations' {
    BeforeAll {
        Reset-TestDirectory
        Register-DirectoryMock
    }

    BeforeEach {
        $script:Context = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N')))
        $script:Snapshot = New-ADSFSnapshot -Collection 'groups', 'passwordpolicies'
        $script:GroupsPath = Join-Path -Path $script:Snapshot.Path -ChildPath 'groups.ndjson'
        $script:Lines = [System.IO.File]::ReadAllLines($script:GroupsPath, $script:Utf8NoBom)
    }

    AfterEach {
        Close-TestMission
    }

    It 'détecte une ligne modifiée et refuse la lecture' {
        $script:Lines[0] = $script:Lines[0].Replace('"MembersComplete":true', '"MembersComplete":false')
        [System.IO.File]::WriteAllLines($script:GroupsPath, $script:Lines, $script:Utf8NoBom)
        $result = Test-ADSFSnapshot
        $result.Status | Should -Be 'Fail'
        @($result.Errors.Path) | Should -Contain 'groups.Sha256'
        { Import-ADSFSnapshot } | Should -Throw -ErrorId 'ADSF.INV.003*'
        @(Import-ADSFSnapshot -SkipIntegrityCheck -Collection 'groups').Count | Should -Be 4
    }

    It 'détecte une ligne modifiée après un premier contrôle réussi (cache de session)' {
        (Test-ADSFSnapshot).Status | Should -Be 'Pass'
        (Test-ADSFSnapshot).Status | Should -Be 'Pass'
        $script:Lines[0] = $script:Lines[0].Replace('"MembersComplete":true', '"MembersComplete":false')
        [System.IO.File]::WriteAllLines($script:GroupsPath, $script:Lines, $script:Utf8NoBom)
        @((Test-ADSFSnapshot).Errors.Path) | Should -Contain 'groups.Sha256'
    }

    It 'détecte un fichier ajouté après un premier contrôle réussi (cache de session)' {
        (Test-ADSFSnapshot).Status | Should -Be 'Pass'
        [System.IO.File]::WriteAllText((Join-Path -Path $script:Snapshot.Path -ChildPath 'ajout.ndjson'), '', $script:Utf8NoBom)
        (Test-ADSFSnapshot).Status | Should -Be 'Fail'
    }

    It 'détecte une ligne supprimée' {
        [System.IO.File]::WriteAllLines($script:GroupsPath, @($script:Lines | Select-Object -Skip 1), $script:Utf8NoBom)
        $paths = @((Test-ADSFSnapshot).Errors.Path)
        $paths | Should -Contain 'groups.RecordCount'
        $paths | Should -Contain 'groups.RecordTypes.Group'
    }

    It 'détecte une ligne illisible' {
        $script:Lines[1] = '{"pas un enregistrement"'
        [System.IO.File]::WriteAllLines($script:GroupsPath, $script:Lines, $script:Utf8NoBom)
        @((Test-ADSFSnapshot).Errors.Path) | Should -Contain 'groups[2]'
    }

    It 'détecte un enregistrement hors schéma, même avec une empreinte recalculée' {
        $script:Lines[0] = $script:Lines[0].Replace('"MembersComplete":', '"Inconnu":1,"MembersComplete":')
        [System.IO.File]::WriteAllLines($script:GroupsPath, $script:Lines, $script:Utf8NoBom)
        $manifest = [System.IO.File]::ReadAllText($script:Snapshot.ManifestPath, $script:Utf8NoBom) | ConvertFrom-Json
        @($manifest.Collections | Where-Object -FilterScript { $_.Name -eq 'groups' })[0].Sha256 = (Get-FileHash -LiteralPath $script:GroupsPath -Algorithm SHA256).Hash.ToLowerInvariant()
        [System.IO.File]::WriteAllText($script:Snapshot.ManifestPath, (ConvertTo-Json -InputObject $manifest -Depth 8), $script:Utf8NoBom)
        $result = Test-ADSFSnapshot
        $result.Status | Should -Be 'Fail'
        @($result.Errors.Path) | Should -Contain 'groups[1]'
        $result.Errors[0].Message | Should -Match 'Inconnu'
    }

    It 'détecte, grâce au journal, un manifeste réécrit avec les données' {
        $script:Lines[0] = $script:Lines[0].Replace('"MembersComplete":true', '"MembersComplete":false')
        [System.IO.File]::WriteAllLines($script:GroupsPath, $script:Lines, $script:Utf8NoBom)
        $manifest = [System.IO.File]::ReadAllText($script:Snapshot.ManifestPath, $script:Utf8NoBom) | ConvertFrom-Json
        @($manifest.Collections | Where-Object -FilterScript { $_.Name -eq 'groups' })[0].Sha256 = (Get-FileHash -LiteralPath $script:GroupsPath -Algorithm SHA256).Hash.ToLowerInvariant()
        [System.IO.File]::WriteAllText($script:Snapshot.ManifestPath, (ConvertTo-Json -InputObject $manifest -Depth 8), $script:Utf8NoBom)
        (Test-ADSFSnapshot).Status | Should -Be 'Pass'
        $result = Test-ADSFSnapshot -LogPath $script:Context.LogPath
        $result.Status | Should -Be 'Fail'
        @($result.Errors.Path) | Should -Contain 'Log'
    }

    It 'détecte un fichier ajouté que le manifeste ne déclare pas' {
        [System.IO.File]::WriteAllText((Join-Path -Path $script:Snapshot.Path -ChildPath 'users.ndjson'), '', $script:Utf8NoBom)
        @((Test-ADSFSnapshot).Errors.Path) | Should -Contain 'users.ndjson'
    }

    It 'signale un snapshot absent (ADSF.INV.002) et un manifeste illisible (ADSF.INV.004)' {
        { Test-ADSFSnapshot -Path (Join-Path -Path $TestDrive -ChildPath 'absent') } | Should -Throw -ErrorId 'ADSF.INV.002*'
        [System.IO.File]::WriteAllText($script:Snapshot.ManifestPath, '{ "SchemaVersion": "1.0" }', $script:Utf8NoBom)
        { Import-ADSFSnapshot } | Should -Throw -ErrorId 'ADSF.INV.004*'
    }

    It 'accepte le dossier ou le manifeste comme chemin' {
        (Test-ADSFSnapshot -Path $script:Snapshot.Path).Status | Should -Be 'Pass'
        (Test-ADSFSnapshot -Path $script:Snapshot.ManifestPath).Status | Should -Be 'Pass'
        $records = @(Import-ADSFSnapshot -Path $script:Snapshot.Path -Collection 'groups')
        $records.Count | Should -Be 4
        $records[0].PSObject.TypeNames[0] | Should -Be 'ADSF.SnapshotRecord'
    }
}

Describe 'Snapshot de test (Tests/Fixtures/Snapshots)' {
    It 'est intègre et conforme au schéma' {
        $result = Test-ADSFSnapshot -Path $script:FixturePath
        $result.Errors | ForEach-Object -Process { $_.Message } | Should -BeNullOrEmpty
        $result.Status | Should -Be 'Pass'
    }

    It 'couvre les quatorze collections' {
        $manifest = Import-ADSFSnapshot -Path $script:FixturePath -Manifest
        @($manifest.Collections | Where-Object -FilterScript { $_.Status -eq 'Collected' }).Count | Should -Be 14
        $manifest.Domain | Should -Be 'corp.exemple.fr'
    }
}

Describe 'Fonctions internes du SYSVOL' {
    It 'décode les fichiers UTF-16, UTF-8 et Latin-1' {
        InModuleScope -ModuleName 'ADSF.Inventory' -ScriptBlock {
            ConvertFrom-ADSFSysvolByteArray -Bytes ([byte[]]@(0xFF, 0xFE) + [System.Text.Encoding]::Unicode.GetBytes('Accès')) | Should -Be 'Accès'
            ConvertFrom-ADSFSysvolByteArray -Bytes ([byte[]]@(0xEF, 0xBB, 0xBF) + [System.Text.Encoding]::UTF8.GetBytes('Accès')) | Should -Be 'Accès'
            ConvertFrom-ADSFSysvolByteArray -Bytes ([byte[]]@(0x41, 0xE9)) | Should -Be 'Aé'
            ConvertFrom-ADSFSysvolByteArray -Bytes ([byte[]]@()) | Should -Be ''
        }
    }

    It 'lit un fichier INI, sections filtrées et clés triées' {
        InModuleScope -ModuleName 'ADSF.Inventory' -ScriptBlock {
            $ini = ConvertFrom-ADSFIniText -Text "; commentaire`n[B]`nz = 2`na = 1`n[A]`nx=3`n" -Section 'B'
            @($ini.Keys) | Should -Be @('B')
            @($ini['B'].Keys) | Should -Be @('a', 'z')
            $ini['B']['z'] | Should -Be '2'
        }
    }

    It 'échappe les valeurs d''un filtre LDAP' {
        InModuleScope -ModuleName 'ADSF.Inventory' -ScriptBlock {
            ConvertTo-ADSFLdapFilterValue -Value 'CN=A (B)*,DC=x\y' | Should -Be 'CN=A \28B\29\2a,DC=x\5cy'
        }
    }
}
