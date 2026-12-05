#Requires -Version 5.1
# Tests unitaires d'ADSF.Rules : moteur, dérogations, scores, appartenance, SDDL et chacune des
# règles de niveau annuaire, sur un annuaire en mémoire sain puis altéré d'un seul écart.

BeforeAll {
    $repositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'ADSecFramework.psd1') -Force
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'Tests/Helpers/ADSF.TestHelpers.psm1') -Force
    Disable-ADSFTestWarning
    $script:RepositoryRoot = $repositoryRoot
    $script:FixturePath = Join-Path -Path $repositoryRoot -ChildPath 'Tests/Fixtures/Snapshots/corp.exemple.fr'

    $script:Sid = 'S-1-5-21-1-2-3'
    $script:Dn = 'DC=lab,DC=test'

    function script:New-TestAccount {
        param([string]$Name, [string]$Rid, [string]$Container = 'CN=Users', [string[]]$Flags = @('NORMAL_ACCOUNT'), [hashtable]$Extra = @{})
        $data = [ordered]@{
            SamAccountName = $Name; DistinguishedName = ('CN={0},{1},{2}' -f $Name, $Container, $script:Dn); Sid = ('{0}-{1}' -f $script:Sid, $Rid)
            ObjectGuid = [guid]::NewGuid().ToString(); WellKnown = $null; Enabled = $true; UacFlags = $Flags; AdminCount = $null; PrimaryGroupId = 513
            ServicePrincipalNames = @(); AllowedToDelegateTo = @(); SupportedEncryptionTypes = $null; SidHistory = @()
            LastLogonTimestamp = '2026-11-30T08:00:00.000Z'; PasswordLastSet = '2026-11-01T08:00:00.000Z'; WhenCreated = '2025-01-01T08:00:00.000Z'
            DnsHostName = $null; AllowedToActOnBehalfSddl = $null
        }
        foreach ($key in $Extra.Keys) { $data[$key] = $Extra[$key] }
        return [pscustomobject]$data
    }

    function script:New-TestGroup {
        param([string]$Name, [string]$Sid, [string]$Key, [string[]]$Members = @(), [string]$Container = 'CN=Users')
        return [pscustomobject][ordered]@{
            SamAccountName = $Name; DistinguishedName = ('CN={0},{1},{2}' -f $Name, $Container, $script:Dn); Sid = $Sid; ObjectGuid = [guid]::NewGuid().ToString()
            WellKnown = $Key; AdminCount = $null; Members = $Members; SidHistory = @(); WhenCreated = '2020-01-01T08:00:00.000Z'
        }
    }

    # Annuaire sain : aucune règle de niveau annuaire n'y trouve d'écart.
    function script:New-TestData {
        $admin = New-TestAccount -Name 'admin' -Rid '500' -Flags @('NORMAL_ACCOUNT', 'NOT_DELEGATED') -Extra @{ WellKnown = 'D-500'; AdminCount = 1 }
        $krbtgt = New-TestAccount -Name 'krbtgt' -Rid '502' -Flags @('ACCOUNTDISABLE', 'NORMAL_ACCOUNT') -Extra @{ WellKnown = 'D-502'; AdminCount = 1; Enabled = $false; ServicePrincipalNames = @('kadmin/changepw') }
        $alice = New-TestAccount -Name 'alice' -Rid '1100'
        $dc = New-TestAccount -Name 'DC01$' -Rid '1000' -Container 'OU=Domain Controllers' -Flags @('SERVER_TRUST_ACCOUNT', 'TRUSTED_FOR_DELEGATION') -Extra @{ PrimaryGroupId = 516; DnsHostName = 'dc01.lab.test' }
        $dc.DistinguishedName = 'CN=DC01,OU=Domain Controllers,{0}' -f $script:Dn
        $pc = New-TestAccount -Name 'PC01$' -Rid '1101' -Container 'CN=Computers' -Flags @('WORKSTATION_TRUST_ACCOUNT') -Extra @{ PrimaryGroupId = 515 }
        $pc.DistinguishedName = 'CN=PC01,CN=Computers,{0}' -f $script:Dn
        # Identité hybride saine : serveur Entra Connect SYNC01, compte MSOL_ sans droits de réplication, clé SSO récente.
        $sync = New-TestAccount -Name 'SYNC01$' -Rid '1103' -Container 'CN=Computers' -Flags @('WORKSTATION_TRUST_ACCOUNT') -Extra @{ PrimaryGroupId = 515; DnsHostName = 'sync01.lab.test' }
        $sync.DistinguishedName = 'CN=SYNC01,CN=Computers,{0}' -f $script:Dn
        $msol = New-TestAccount -Name 'MSOL_abc' -Rid '1104'
        $hints = @(
            [pscustomobject]@{ Kind = 'EntraConnectAccount'; Name = 'MSOL_abc'; DistinguishedName = $msol.DistinguishedName; ObjectGuid = $null; Sid = $msol.Sid; ServerName = 'SYNC01'; PasswordLastSet = $null }
            [pscustomobject]@{ Kind = 'EntraSsoAccount'; Name = 'AZUREADSSOACC$'; DistinguishedName = ('CN=AZUREADSSOACC,CN=Computers,{0}' -f $script:Dn); ObjectGuid = $null; Sid = "$script:Sid-1105"; ServerName = $null; PasswordLastSet = '2026-11-20T00:00:00.000Z' }
        )
        $domainAdmins = New-TestGroup -Name 'grp512' -Sid "$script:Sid-512" -Key 'D-512' -Members @($admin.DistinguishedName)
        $groups = @(
            $domainAdmins
            (New-TestGroup -Name 'grp525' -Sid "$script:Sid-525" -Key 'D-525' -Members @($admin.DistinguishedName))
            (New-TestGroup -Name 'grp516' -Sid "$script:Sid-516" -Key 'D-516')
            (New-TestGroup -Name 'grp521' -Sid "$script:Sid-521" -Key 'D-521')
            (New-TestGroup -Name 'grp518' -Sid "$script:Sid-518" -Key 'F-518')
            (New-TestGroup -Name 'grp519' -Sid "$script:Sid-519" -Key 'F-519')
            (New-TestGroup -Name 'grp544' -Sid 'S-1-5-32-544' -Key 'B-544' -Members @($domainAdmins.DistinguishedName) -Container 'CN=Builtin')
            (New-TestGroup -Name 'grp548' -Sid 'S-1-5-32-548' -Key 'B-548' -Container 'CN=Builtin')
            (New-TestGroup -Name 'grp549' -Sid 'S-1-5-32-549' -Key 'B-549' -Container 'CN=Builtin')
            (New-TestGroup -Name 'grp550' -Sid 'S-1-5-32-550' -Key 'B-550' -Container 'CN=Builtin')
            (New-TestGroup -Name 'grp551' -Sid 'S-1-5-32-551' -Key 'B-551' -Container 'CN=Builtin')
            (New-TestGroup -Name 'grp554' -Sid 'S-1-5-32-554' -Key 'B-554' -Container 'CN=Builtin')
            (New-TestGroup -Name ('Dns' + 'Admins') -Sid "$script:Sid-1102" -Key $null)
        )
        $guid = '{11111111-1111-1111-1111-111111111111}'
        $gpoDn = 'CN={0},CN=Policies,CN=System,{1}' -f $guid, $script:Dn
        return @{
            Users            = [System.Collections.Generic.List[object]]@($admin, $krbtgt, $alice, $msol)
            Computers        = [System.Collections.Generic.List[object]]@($dc, $pc, $sync)
            Groups           = [System.Collections.Generic.List[object]]$groups
            Domain           = [pscustomobject]@{ DnsRoot = 'lab.test'; DistinguishedName = $script:Dn; Sid = $script:Sid; MachineAccountQuota = 0; DomainControllersContainer = ('OU=Domain Controllers,{0}' -f $script:Dn) }
            DomainController = [pscustomobject]@{ Name = 'DC01'; HostName = 'dc01.lab.test'; WindowsServerVersion = '2022'; OperatingSystemBuild = 20348 }
            Policy           = [pscustomobject]@{ Kind = 'Default'; Name = $null; DistinguishedName = $script:Dn; MinPasswordLength = 14; ComplexityEnabled = $true; ReversibleEncryptionEnabled = $false }
            Gpos             = [System.Collections.Generic.List[object]]@([pscustomobject]@{ Guid = $guid; DisplayName = 'GPO-Domaine'; DistinguishedName = $gpoDn; ObjectGuid = [guid]::NewGuid().ToString(); UserVersion = 1; ComputerVersion = 1; MachineExtensionNames = '[{x}]'; UserExtensionNames = $null })
            Links            = [System.Collections.Generic.List[object]]@([pscustomobject]@{ ContainerDistinguishedName = $script:Dn; GpoGuid = $guid; Enabled = $true; LinkOrder = 1 })
            Sysvol           = [System.Collections.Generic.List[object]]@([pscustomobject]@{ Guid = $guid; Path = ('\\lab.test\SYSVOL\lab.test\Policies\{0}' -f $guid); FolderExists = $true; HasGroupPolicyContainer = $true; UserVersion = 1; ComputerVersion = 1; SecurityTemplate = [pscustomobject]@{ 'System Access' = [pscustomobject]@{ MinimumPasswordLength = '14' } }; Preferences = @() })
            Hints            = [System.Collections.Generic.List[object]]$hints
            Ous              = [System.Collections.Generic.List[object]]::new()
            Permissions      = [System.Collections.Generic.List[object]]@(
                [pscustomobject]@{ DistinguishedName = $script:Dn; ObjectGuid = $null; Sid = $null; ObjectClass = 'domainDNS'; Owner = 'S-1-5-32-544'; DaclProtected = $false; AceCount = 4; Aces = @() }
            )
            Acls             = [System.Collections.Generic.List[object]]@([pscustomobject]@{ DistinguishedName = $gpoDn; Reason = 'GroupPolicy'; Sddl = 'O:DAG:DAD:(A;;GA;;;DA)(A;;GA;;;SY)(A;;GR;;;AU)' })
        }
    }

    function script:Invoke-TestRule {
        param([string]$RuleId, [hashtable]$Data, [hashtable]$Thresholds, [object[]]$Exceptions = @(), [string[]]$MissingCollection = @())
        $records = [System.Collections.Generic.List[object]]::new()
        foreach ($pair in @(@('User', 'Users'), @('Computer', 'Computers'), @('Group', 'Groups'), @('Tier0Hint', 'Hints'), @('Permission', 'Permissions'), @('OrganizationalUnit', 'Ous'), @('GroupPolicy', 'Gpos'), @('GpoLink', 'Links'), @('SysvolPolicy', 'Sysvol'), @('Acl', 'Acls'))) {
            foreach ($item in $Data[$pair[1]]) { $records.Add([pscustomobject]@{ Type = $pair[0]; Data = $item }) }
        }
        $records.Add([pscustomobject]@{ Type = 'Domain'; Data = $Data.Domain })
        $records.Add([pscustomobject]@{ Type = 'DomainController'; Data = $Data.DomainController })
        $records.Add([pscustomobject]@{ Type = 'PasswordPolicy'; Data = $Data.Policy })
        $records.Add([pscustomobject]@{ Type = 'PermissionFilter'; Data = [pscustomobject]@{ Version = '1.0'; SkippedSids = @('S-1-5-18', 'S-1-5-32-544', "$script:Sid-512", "$script:Sid-519") } })
        $collections = @('topology', 'trusts', 'passwordpolicies', 'ous', 'users', 'computers', 'groups', 'serviceaccounts', 'gpos', 'gpolinks', 'sysvol', 'acls', 'permissions', 'tier0hints') | ForEach-Object -Process {
            $status = 'Collected'
            if ($MissingCollection -contains $_) { $status = 'Failed' }
            [pscustomobject]@{ Name = $_; Status = $status; Cause = $null }
        }
        $manifest = [pscustomobject]@{ SnapshotId = 'SNP-TEST'; Forest = 'lab.test'; Domain = 'lab.test'; DomainSid = $script:Sid; Collections = @($collections) }
        $parameters = @{ RuleId = $RuleId; Manifest = $manifest; Records = $records.ToArray(); Thresholds = $Thresholds; Exceptions = $Exceptions }
        return (InModuleScope -ModuleName 'ADSF.Rules' -Parameters $parameters -ScriptBlock {
                param($RuleId, $Manifest, $Records, $Thresholds, $Exceptions)
                $index = New-ADSFIndexFromRecord -Manifest $Manifest -Record $Records -ReferenceDate ([datetime]'2026-12-01T00:00:00Z').ToUniversalTime() -Path ''
                $rule = Get-ADSFRule -Id $RuleId
                Invoke-ADSFRuleDetection -Rule $rule -Index $index -Thresholds $Thresholds -Exceptions $Exceptions -Today ([datetime]'2026-12-01')
            })
    }

    function script:Get-TestRecordByName {
        param([hashtable]$Data, [string]$Name)
        foreach ($list in @($Data.Users, $Data.Computers, $Data.Groups)) {
            foreach ($item in $list) { if ($item.SamAccountName -eq $Name) { return $item } }
        }
    }
}

AfterAll {
    Enable-ADSFTestWarning
    Remove-Module -Name 'ADSecFramework', 'ADSF.TestHelpers' -Force -ErrorAction SilentlyContinue
}

Describe 'Catalogue de règles' {
    It 'est conforme : 54 règles, une fonction de détection par règle de niveau annuaire' {
        $result = Test-ADSFRuleCatalog
        $result.Status | Should -Be 'Pass'
        $result.Data.RuleCount | Should -Be 54
        @(Get-ADSFRule).Count | Should -Be 54
    }

    It 'référence chaque point de contrôle ANSSI sur la liste officielle, avec un niveau de 1 à 5' {
        foreach ($rule in Get-ADSFRule) {
            foreach ($reference in @($rule.References | Where-Object -FilterScript { $_.Nature -eq 'PointDeControle' })) {
                $reference.Url | Should -Be 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'
                $reference.Id | Should -Match '^vuln_[a-z0-9_]+$'
                $reference.Level | Should -BeIn @(1, 2, 3, 4, 5)
            }
        }
    }

    It 'attribue les points du barème à chaque gravité' {
        $points = @{ Critical = 40; High = 15; Medium = 5; Low = 1; Info = 0 }
        foreach ($rule in Get-ADSFRule) { $rule.Points | Should -Be $points[$rule.Severity] -Because $rule.Id }
    }

    It 'filtre par catégorie, gravité et identifiant' {
        @(Get-ADSFRule -Category 'KRB').Count | Should -Be 8
        @(Get-ADSFRule -Id 'ADSF-GPO-001').Severity | Should -Be 'Critical'
        @(Get-ADSFRule -Severity 'Info' | ForEach-Object -Process { $_.Id }) | Should -Be @('ADSF-GPO-002', 'ADSF-GPO-003')
    }

    It 'signale une fiche dont le nom ne correspond pas à l''Id, et un Id en double' {
        $root = Join-Path -Path $TestDrive -ChildPath 'Rules'
        $null = New-Item -Path (Join-Path -Path $root -ChildPath 'Catalog/ACC') -ItemType Directory -Force
        $null = New-Item -Path (Join-Path -Path $root -ChildPath 'Detections') -ItemType Directory -Force
        $source = Join-Path -Path $script:RepositoryRoot -ChildPath 'Rules/Catalog/ACC/ADSF-ACC-001.psd1'
        Copy-Item -LiteralPath $source -Destination (Join-Path -Path $root -ChildPath 'Catalog/ACC/ADSF-ACC-001.psd1')
        Copy-Item -LiteralPath $source -Destination (Join-Path -Path $root -ChildPath 'Catalog/ACC/ADSF-ACC-099.psd1')
        $result = Test-ADSFRuleCatalog -Path $root
        $result.Status | Should -Be 'Fail'
        @($result.Errors.Message) -join ' ' | Should -Match 'ADSF-ACC-099'
        @($result.Errors.Message) -join ' ' | Should -Match 'double'
    }

    It 'produit des fiches Markdown identiques à celles du dépôt (docs/Rules)' {
        $target = Join-Path -Path $TestDrive -ChildPath 'docs'
        $files = @(Export-ADSFRuleDocumentation -Path $target -Confirm:$false)
        $files.Count | Should -Be 55
        foreach ($file in $files) {
            $committed = Join-Path -Path (Join-Path -Path $script:RepositoryRoot -ChildPath 'docs/Rules') -ChildPath $file.Name
            Test-Path -LiteralPath $committed | Should -BeTrue -Because $file.Name
            (Get-FileHash -LiteralPath $file.FullName).Hash | Should -Be (Get-FileHash -LiteralPath $committed).Hash -Because ('{0} : relancer Export-ADSFRuleDocumentation -Path docs/Rules' -f $file.Name)
        }
    }
}

Describe 'Règles de niveau annuaire : annuaire sain' {
    BeforeDiscovery {
        $catalog = Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath 'Rules/Catalog'
        $script:DirectoryRules = @(Get-ChildItem -Path $catalog -Recurse -Filter '*.psd1' | ForEach-Object -Process { Import-PowerShellDataFile -LiteralPath $_.FullName } |
                Where-Object -FilterScript { $_.Detection.Level -eq 'Directory' } | ForEach-Object -Process { $_.Id } | Sort-Object)
    }

    It '<_> est conforme sur un annuaire sain' -ForEach $script:DirectoryRules {
        $finding = Invoke-TestRule -RuleId $_ -Data (New-TestData)
        $expected = 'Compliant'
        # Les règles TIER demandent un modèle de tiering déclaré (lot 5).
        if ($_ -like 'ADSF-TIER-*') { $expected = 'NotApplicable' }
        $finding.Status | Should -Be $expected -Because ([string]$finding.Cause)
    }

    It 'sort les règles HYB en Non applicable sans indice d''identité hybride' {
        $data = New-TestData
        $data.Hints.Clear()
        foreach ($rule in @('ADSF-HYB-001', 'ADSF-HYB-002', 'ADSF-HYB-003')) {
            (Invoke-TestRule -RuleId $rule -Data $data).Status | Should -Be 'NotApplicable'
        }
    }

    It 'ne conclut pas sans la collection permissions : règles ACL Non évaluées' {
        $finding = Invoke-TestRule -RuleId 'ADSF-ACL-001' -Data (New-TestData) -MissingCollection @('permissions')
        $finding.Status | Should -Be 'NotEvaluated'
        $finding.Cause | Should -Match 'permissions'
    }
}

Describe 'Règles de niveau annuaire : un écart à la fois' {
    BeforeDiscovery {
        $script:Cases = @(
            @{ Rule = 'ADSF-PRIV-001'; Change = { param($d) (Get-TestRecordByName $d 'grp518').Members = @('CN=alice,CN=Users,DC=lab,DC=test') } }
            @{ Rule = 'ADSF-PRIV-002'; Change = { param($d) (Get-TestRecordByName $d 'grp519').Members = @('CN=alice,CN=Users,DC=lab,DC=test') } }
            @{ Rule = 'ADSF-PRIV-003'; Change = { param($d) (Get-TestRecordByName $d 'grp512').Members = @('CN=admin,CN=Users,DC=lab,DC=test', 'CN=alice,CN=Users,DC=lab,DC=test') }; Thresholds = @{ MaxDomainAdmins = 1 } }
            @{ Rule = 'ADSF-PRIV-004'; Change = { param($d) (Get-TestRecordByName $d 'grp551').Members = @('CN=alice,CN=Users,DC=lab,DC=test') } }
            @{ Rule = 'ADSF-PRIV-005'; Change = { param($d) (Get-TestRecordByName $d ('Dns' + 'Admins')).Members = @('CN=alice,CN=Users,DC=lab,DC=test') } }
            @{ Rule = 'ADSF-PRIV-006'; Change = { param($d) (Get-TestRecordByName $d 'grp525').Members = @() } }
            @{ Rule = 'ADSF-PRIV-007'; Change = { param($d) (Get-TestRecordByName $d 'admin').UacFlags = @('NORMAL_ACCOUNT') } }
            @{ Rule = 'ADSF-PRIV-008'; Change = { param($d) (Get-TestRecordByName $d 'alice').AdminCount = 1 } }
            @{ Rule = 'ADSF-PRIV-009'; Change = { param($d) (Get-TestRecordByName $d 'admin').PasswordLastSet = '2020-01-01T00:00:00.000Z' } }
            @{ Rule = 'ADSF-PRIV-010'; Change = { param($d) $d.Groups.Add((New-TestGroup -Name 'loopA' -Sid 'S-1-5-21-1-2-3-1201' -Key $null -Members @('CN=loopB,CN=Users,DC=lab,DC=test'))); $d.Groups.Add((New-TestGroup -Name 'loopB' -Sid 'S-1-5-21-1-2-3-1202' -Key $null -Members @('CN=loopA,CN=Users,DC=lab,DC=test'))) } }
            @{ Rule = 'ADSF-ACC-001'; Change = { param($d) (Get-TestRecordByName $d 'alice').LastLogonTimestamp = '2025-01-01T00:00:00.000Z' } }
            @{ Rule = 'ADSF-ACC-002'; Change = { param($d) (Get-TestRecordByName $d 'alice').UacFlags = @('NORMAL_ACCOUNT', 'DONT_EXPIRE_PASSWORD') } }
            @{ Rule = 'ADSF-ACC-003'; Change = { param($d) (Get-TestRecordByName $d 'alice').UacFlags = @('NORMAL_ACCOUNT', 'PASSWD_NOTREQD') } }
            @{ Rule = 'ADSF-ACC-004'; Change = { param($d) $d.Policy.ReversibleEncryptionEnabled = $true } }
            @{ Rule = 'ADSF-ACC-005'; Change = { param($d) (Get-TestRecordByName $d 'alice').UacFlags = @('NORMAL_ACCOUNT', 'DONT_REQ_PREAUTH') } }
            @{ Rule = 'ADSF-ACC-006'; Change = { param($d) (Get-TestRecordByName $d 'alice').SidHistory = @('S-1-5-21-9-9-9-1500') } }
            @{ Rule = 'ADSF-ACC-007'; Change = { param($d) $d.Domain.MachineAccountQuota = 10 } }
            @{ Rule = 'ADSF-ACC-008'; Change = { param($d) (Get-TestRecordByName $d 'grp554').Members = @('CN=S-1-5-7,CN=ForeignSecurityPrincipals,DC=lab,DC=test') } }
            @{ Rule = 'ADSF-ACC-009'; Change = { param($d) $d.Policy.MinPasswordLength = 8 } }
            @{ Rule = 'ADSF-ACC-010'; Change = { param($d) (Get-TestRecordByName $d 'admin').UacFlags = @('NORMAL_ACCOUNT', 'NOT_DELEGATED', 'DONT_EXPIRE_PASSWORD') } }
            @{ Rule = 'ADSF-ACC-011'; Change = { param($d) (Get-TestRecordByName $d 'admin').UacFlags = @('NORMAL_ACCOUNT', 'NOT_DELEGATED', 'DONT_REQ_PREAUTH') } }
            @{ Rule = 'ADSF-ACC-012'; Change = { param($d) (Get-TestRecordByName $d 'alice').SidHistory = @('S-1-5-21-9-9-9-512') } }
            @{ Rule = 'ADSF-KRB-001'; Change = { param($d) (Get-TestRecordByName $d 'krbtgt').PasswordLastSet = '2024-01-01T00:00:00.000Z' } }
            @{ Rule = 'ADSF-KRB-002'; Change = { param($d) (Get-TestRecordByName $d 'PC01$').UacFlags = @('WORKSTATION_TRUST_ACCOUNT', 'TRUSTED_FOR_DELEGATION') } }
            @{ Rule = 'ADSF-KRB-003'; Change = { param($d) (Get-TestRecordByName $d 'PC01$').AllowedToDelegateTo = @('ldap/dc01.lab.test') } }
            @{ Rule = 'ADSF-KRB-004'; Change = { param($d) $a = Get-TestRecordByName $d 'alice'; $a.ServicePrincipalNames = @('HTTP/web.lab.test'); $a.SupportedEncryptionTypes = 4 } }
            @{ Rule = 'ADSF-KRB-005'; Change = { param($d) (Get-TestRecordByName $d 'DC01$').AllowedToActOnBehalfSddl = 'O:BAD:(A;;CCDCLCSWRPWPDTLOCRSDRCWDWO;;;S-1-5-21-1-2-3-1100)' } }
            @{ Rule = 'ADSF-KRB-006'; Change = { param($d) (Get-TestRecordByName $d 'alice').ServicePrincipalNames = @('HTTP/web.lab.test') } }
            @{ Rule = 'ADSF-KRB-007'; Change = { param($d) (Get-TestRecordByName $d 'admin').ServicePrincipalNames = @('HTTP/web.lab.test') } }
            @{ Rule = 'ADSF-KRB-008'; Change = { param($d) (Get-TestRecordByName $d 'alice').UacFlags = @('NORMAL_ACCOUNT', 'USE_DES_KEY_ONLY') } }
            @{ Rule = 'ADSF-DC-001'; Change = { param($d) $d.DomainController.WindowsServerVersion = '2012 R2' } }
            @{ Rule = 'ADSF-DC-002'; Change = { param($d) $d.DomainController.WindowsServerVersion = '2016' } }
            @{ Rule = 'ADSF-DC-003'; Change = { param($d) (Get-TestRecordByName $d 'DC01$').DistinguishedName = 'CN=DC01,OU=Serveurs,DC=lab,DC=test' } }
            @{ Rule = 'ADSF-GPO-001'; Change = { param($d) $d.Sysvol[0].Preferences = @([pscustomobject]@{ File = 'Machine\Preferences\Groups\Groups.xml'; HasCpassword = $true }) } }
            @{ Rule = 'ADSF-GPO-002'; Change = { param($d) $d.Gpos.Add([pscustomobject]@{ Guid = '{22222222-2222-2222-2222-222222222222}'; DisplayName = 'GPO-Seule'; DistinguishedName = 'CN={22222222-2222-2222-2222-222222222222},CN=Policies,CN=System,DC=lab,DC=test'; ObjectGuid = [guid]::NewGuid().ToString(); UserVersion = 1; ComputerVersion = 0; MachineExtensionNames = $null; UserExtensionNames = '[{x}]' }) } }
            @{ Rule = 'ADSF-GPO-003'; Change = { param($d) $d.Gpos[0].MachineExtensionNames = $null; $d.Gpos[0].UserVersion = 0; $d.Gpos[0].ComputerVersion = 0 } }
            @{ Rule = 'ADSF-GPO-004'; Change = { param($d) $d.Sysvol[0].UserVersion = 2 } }
            @{ Rule = 'ADSF-GPO-005'; Change = { param($d) $d.Acls[0].Sddl = 'O:DAG:DAD:(A;;GA;;;DA)(A;;GA;;;SY)(A;;GR;;;AU)(A;;RPWP;;;S-1-5-21-1-2-3-1100)' } }
            @{ Rule = 'ADSF-ACL-001'; Change = { param($d) $d.Permissions.Add([pscustomobject]@{ DistinguishedName = 'CN=grp512,CN=Users,DC=lab,DC=test'; ObjectGuid = $null; Sid = 'S-1-5-21-1-2-3-512'; ObjectClass = 'group'; Owner = 'S-1-5-21-1-2-3-512'; DaclProtected = $true; AceCount = 1; Aces = @([pscustomobject]@{ Kind = 'Allow'; Sid = 'S-1-5-21-1-2-3-1100'; Mask = 0x10000000; Rights = @('GenericAll'); ObjectType = $null; ObjectTypeName = $null; InheritedObjectType = $null; InheritedObjectTypeName = $null; Inherited = $false; InheritOnly = $false; Inheritable = $false }) }) } }
            @{ Rule = 'ADSF-ACL-002'; Change = { param($d) $d.Permissions[0].Aces = @(foreach ($n in @('DS-Replication-Get-Changes', 'DS-Replication-Get-Changes-All')) { [pscustomobject]@{ Kind = 'Allow'; Sid = 'S-1-5-21-1-2-3-1100'; Mask = 0x100; Rights = @('ExtendedRight'); ObjectType = $null; ObjectTypeName = $n; InheritedObjectType = $null; InheritedObjectTypeName = $null; Inherited = $false; InheritOnly = $false; Inheritable = $false } }) } }
            @{ Rule = 'ADSF-ACL-003'; Change = { param($d) $d.Permissions.Add([pscustomobject]@{ DistinguishedName = 'CN=AdminSDHolder,CN=System,DC=lab,DC=test'; ObjectGuid = $null; Sid = $null; ObjectClass = 'container'; Owner = 'S-1-5-21-1-2-3-512'; DaclProtected = $true; AceCount = 1; Aces = @([pscustomobject]@{ Kind = 'Allow'; Sid = 'S-1-5-21-1-2-3-1100'; Mask = 0x40000; Rights = @('WriteDacl'); ObjectType = $null; ObjectTypeName = $null; InheritedObjectType = $null; InheritedObjectTypeName = $null; Inherited = $false; InheritOnly = $false; Inheritable = $false }) }) } }
            @{ Rule = 'ADSF-ACL-004'; Change = { param($d) $d.Permissions.Add([pscustomobject]@{ DistinguishedName = 'CN=grp512,CN=Users,DC=lab,DC=test'; ObjectGuid = $null; Sid = 'S-1-5-21-1-2-3-512'; ObjectClass = 'group'; Owner = 'S-1-5-21-1-2-3-1100'; DaclProtected = $true; AceCount = 0; Aces = @() }) } }
            @{ Rule = 'ADSF-ACL-006'; Change = { param($d) $d.Ous.Add([pscustomobject]@{ DistinguishedName = 'CN=Users,DC=lab,DC=test'; Name = 'Users'; BlockInheritance = $true }) } }
            @{ Rule = 'ADSF-HYB-001'; Change = { param($d) $d.Permissions.Add([pscustomobject]@{ DistinguishedName = 'CN=SYNC01,CN=Computers,DC=lab,DC=test'; ObjectGuid = $null; Sid = 'S-1-5-21-1-2-3-1103'; ObjectClass = 'computer'; Owner = 'S-1-5-21-1-2-3-1100'; DaclProtected = $false; AceCount = 0; Aces = @() }) } }
            @{ Rule = 'ADSF-HYB-002'; Change = { param($d) $d.Permissions[0].Aces = @(foreach ($n in @('DS-Replication-Get-Changes', 'DS-Replication-Get-Changes-All')) { [pscustomobject]@{ Kind = 'Allow'; Sid = 'S-1-5-21-1-2-3-1104'; Mask = 0x100; Rights = @('ExtendedRight'); ObjectType = $null; ObjectTypeName = $n; InheritedObjectType = $null; InheritedObjectTypeName = $null; Inherited = $false; InheritOnly = $false; Inheritable = $false } }) } }
            @{ Rule = 'ADSF-HYB-003'; Change = { param($d) $d.Hints[1].PasswordLastSet = '2026-01-01T00:00:00.000Z' } }
            @{ Rule = 'ADSF-GPO-006'; Change = { param($d) $guid = '{33333333-3333-3333-3333-333333333333}'; $d.Links.Add([pscustomobject]@{ ContainerDistinguishedName = 'DC=lab,DC=test'; GpoGuid = $guid; Enabled = $true; LinkOrder = 2 }); $d.Sysvol.Add([pscustomobject]@{ Guid = $guid; Path = 'x'; FolderExists = $true; HasGroupPolicyContainer = $true; UserVersion = 1; ComputerVersion = 1; SecurityTemplate = [pscustomobject]@{ 'System Access' = [pscustomobject]@{ MinimumPasswordLength = '8' } }; Preferences = @() }) } }
        )
        foreach ($case in $script:Cases) {
            if (-not $case.ContainsKey('Thresholds')) { $case['Thresholds'] = $null }
        }
    }

    It '<Rule> détecte l''écart' -ForEach $script:Cases {
        $data = New-TestData
        & $Change $data
        $finding = Invoke-TestRule -RuleId $Rule -Data $data -Thresholds $Thresholds
        $finding.Status | Should -Be 'NonCompliant' -Because ([string]$finding.Cause)
        $finding.AffectedCount | Should -BeGreaterThan 0
        $finding.Points | Should -Be $finding.MaxPoints
    }

    It 'couvre toutes les règles de niveau annuaire' -ForEach @(@{ Covered = @($script:Cases | ForEach-Object -Process { $_.Rule }) }) {
        foreach ($rule in Get-ADSFRule | Where-Object -FilterScript { $_.Detection.Level -eq 'Directory' -and $_.Category -ne 'TIER' }) {
            $Covered | Should -Contain $rule.Id
        }
    }
}

Describe 'Moteur d''évaluation' {
    It 'renvoie NotEvaluated, avec la cause, pour une règle de niveau hôte' {
        $finding = Invoke-TestRule -RuleId 'ADSF-DC-004' -Data (New-TestData)
        $finding.Status | Should -Be 'NotEvaluated'
        $finding.Cause | Should -Match 'hôte'
    }

    It 'renvoie NotEvaluated quand une collection nécessaire manque' {
        $finding = Invoke-TestRule -RuleId 'ADSF-ACC-005' -Data (New-TestData) -MissingCollection @('users')
        $finding.Status | Should -Be 'NotEvaluated'
        $finding.Cause | Should -Match 'users'
    }

    It 'applique les seuils du profil client' {
        $data = New-TestData
        (Get-TestRecordByName $data 'admin').PasswordLastSet = '2026-06-01T00:00:00.000Z'
        (Invoke-TestRule -RuleId 'ADSF-PRIV-009' -Data $data).Status | Should -Be 'Compliant'
        (Invoke-TestRule -RuleId 'ADSF-PRIV-009' -Data $data -Thresholds @{ AdminPasswordMaxAgeDays = 90 }).Status | Should -Be 'NonCompliant'
    }

    It 'couvre un objet par une dérogation valide (statut Exception)' {
        $data = New-TestData
        (Get-TestRecordByName $data 'alice').UacFlags = @('NORMAL_ACCOUNT', 'DONT_REQ_PREAUTH')
        $exception = [pscustomobject]@{ RuleId = 'ADSF-ACC-005'; Scope = 'alice'; Justification = 'Appliance ancienne'; Owner = 'RSSI'; ApprovedBy = 'DSI'; ExpiresOn = '2027-03-01' }
        $finding = Invoke-TestRule -RuleId 'ADSF-ACC-005' -Data $data -Exceptions @($exception)
        $finding.Status | Should -Be 'Exception'
        $finding.ExceptionCount | Should -Be 1
        $finding.Points | Should -Be 0
    }

    It 'ignore une dérogation expirée et la signale' {
        $data = New-TestData
        (Get-TestRecordByName $data 'alice').UacFlags = @('NORMAL_ACCOUNT', 'DONT_REQ_PREAUTH')
        $exception = [pscustomobject]@{ RuleId = 'ADSF-ACC-005'; Scope = '*'; Justification = 'Appliance ancienne'; Owner = 'RSSI'; ApprovedBy = 'DSI'; ExpiresOn = '2026-01-01' }
        $finding = Invoke-TestRule -RuleId 'ADSF-ACC-005' -Data $data -Exceptions @($exception)
        $finding.Status | Should -Be 'NonCompliant'
        @($finding.ExpiredExceptions).Count | Should -Be 1
    }

    It 'refuse toute dérogation sur une règle qui n''en admet pas' {
        $data = New-TestData
        $data.Sysvol[0].Preferences = @([pscustomobject]@{ File = 'Groups.xml'; HasCpassword = $true })
        $exception = [pscustomobject]@{ RuleId = 'ADSF-GPO-001'; Scope = '*'; Justification = 'Pas de dérogation possible'; Owner = 'RSSI'; ApprovedBy = 'DSI'; ExpiresOn = '2027-03-01' }
        (Invoke-TestRule -RuleId 'ADSF-GPO-001' -Data $data -Exceptions @($exception)).Status | Should -Be 'NonCompliant'
    }

    It 'évalue le snapshot de référence et lève ADSF.RULE.005 pour une sélection vide' {
        $findings = @(Invoke-ADSFRuleEvaluation -SnapshotPath $script:FixturePath -SkipIntegrityCheck)
        $findings.Count | Should -Be 54
        ($findings | Where-Object -FilterScript { $_.RuleId -eq 'ADSF-GPO-001' }).Status | Should -Be 'NonCompliant'
        { Invoke-ADSFRuleEvaluation -SnapshotPath $script:FixturePath -SkipIntegrityCheck -Rule 'ADSF-XXX-001' } | Should -Throw -ErrorId 'ADSF.RULE.005*'
    }

    It 'lève ADSF.RULE.004 pour un fichier de dérogations non conforme' {
        $path = Join-Path -Path $TestDrive -ChildPath 'Exceptions.psd1'
        [System.IO.File]::WriteAllText($path, "@{ SchemaVersion = '1.0'; Exceptions = @(@{ RuleId = 'ADSF-ACC-005' }) }", (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $true))
        { Invoke-ADSFRuleEvaluation -SnapshotPath $script:FixturePath -SkipIntegrityCheck -ExceptionsPath $path } | Should -Throw -ErrorId 'ADSF.RULE.004*'
    }
}

Describe 'Actifs Tier 0 déclarés (Tier0Assets.psd1)' {
    It 'traite un actif déclaré comme cible du graphe' {
        (Invoke-ADSFRuleEvaluation -SnapshotPath $script:FixturePath -Rule 'ADSF-ACL-004').Status | Should -Be 'Compliant'
        $path = Join-Path -Path $TestDrive -ChildPath 'Tier0Assets.psd1'
        Set-Content -LiteralPath $path -Encoding UTF8 -Value @'
@{
    SchemaVersion = '1.0'
    Assets        = @(
        @{ Name = 'PC042'; Identity = 'pc042.corp.exemple.fr'; Role = 'Supervision'; Justification = 'Poste de supervision des contrôleurs de domaine.' }
    )
}
'@
        $finding = Invoke-ADSFRuleEvaluation -SnapshotPath $script:FixturePath -Rule 'ADSF-ACL-004' -Tier0AssetsPath $path
        $finding.Status | Should -Be 'NonCompliant'
        $finding.Affected[0].Name | Should -Be 'PC042$'
        $finding.Affected[0].Detail | Should -Match 'j\.martin'
    }

    It 'refuse un fichier non conforme (ADSF.RULE.007)' {
        $path = Join-Path -Path $TestDrive -ChildPath 'Tier0Assets-ko.psd1'
        Set-Content -LiteralPath $path -Encoding UTF8 -Value "@{ SchemaVersion = '1.0'; Assets = @(@{ Name = 'X'; Identity = 'x.test'; Role = 'Inconnu'; Justification = 'trop court' }) }"
        { Invoke-ADSFRuleEvaluation -SnapshotPath $script:FixturePath -Rule 'ADSF-ACL-004' -Tier0AssetsPath $path } | Should -Throw -ErrorId 'ADSF.RULE.007*'
    }
}

Describe 'Measure-ADSFScore' {
    It 'plafonne une catégorie à 100 et prend la catégorie la plus exposée pour le score global' {
        $findings = @(
            [pscustomobject]@{ RuleId = 'ADSF-KRB-005'; Category = 'KRB'; Status = 'NonCompliant'; Points = 40 }
            [pscustomobject]@{ RuleId = 'ADSF-KRB-007'; Category = 'KRB'; Status = 'NonCompliant'; Points = 40 }
            [pscustomobject]@{ RuleId = 'ADSF-KRB-001'; Category = 'KRB'; Status = 'NonCompliant'; Points = 15 }
            [pscustomobject]@{ RuleId = 'ADSF-KRB-002'; Category = 'KRB'; Status = 'NonCompliant'; Points = 15 }
            [pscustomobject]@{ RuleId = 'ADSF-ACC-002'; Category = 'ACC'; Status = 'NonCompliant'; Points = 1 }
            [pscustomobject]@{ RuleId = 'ADSF-ACC-003'; Category = 'ACC'; Status = 'Compliant'; Points = 0 }
            [pscustomobject]@{ RuleId = 'ADSF-DC-004'; Category = 'DC'; Status = 'NotEvaluated'; Points = 0 }
        )
        $score = $findings | Measure-ADSFScore
        $score.Categories.KRB.Score | Should -Be 100
        $score.Categories.ACC.Score | Should -Be 1
        $score.Global | Should -Be 100
        $score.Counts.NotEvaluated | Should -Be 1
        $score.AnssiLevel | Should -Be 1
    }
}

Describe 'Appartenance et SDDL' {
    It 'calcule les membres effectifs par imbrication et par groupe principal' {
        InModuleScope -ModuleName 'ADSF.Rules' -ScriptBlock {
            $records = @(
                [pscustomobject]@{ Type = 'Group'; Data = [pscustomobject]@{ DistinguishedName = 'CN=G1,DC=t'; Sid = 'S-1-5-21-1-2-3-512'; WellKnown = 'D-512'; Members = @('CN=G2,DC=t', 'CN=S-1-5-11,CN=ForeignSecurityPrincipals,DC=t') } }
                [pscustomobject]@{ Type = 'Group'; Data = [pscustomobject]@{ DistinguishedName = 'CN=G2,DC=t'; Sid = 'S-1-5-21-1-2-3-1200'; WellKnown = $null; Members = @('CN=U1,DC=t') } }
                [pscustomobject]@{ Type = 'User'; Data = [pscustomobject]@{ DistinguishedName = 'CN=U1,DC=t'; Sid = 'S-1-5-21-1-2-3-1100'; PrimaryGroupId = 513 } }
                [pscustomobject]@{ Type = 'User'; Data = [pscustomobject]@{ DistinguishedName = 'CN=U2,DC=t'; Sid = 'S-1-5-21-1-2-3-1101'; PrimaryGroupId = 512 } }
            )
            $manifest = [pscustomobject]@{ SnapshotId = 'S'; Forest = 't'; Domain = 't'; DomainSid = 'S-1-5-21-1-2-3'; Collections = @() }
            $index = New-ADSFIndexFromRecord -Manifest $manifest -Record $records -ReferenceDate ([datetime]::UtcNow) -Path ''
            $members = @(Get-ADSFEffectiveMember -Index $index -Group $index.GroupByKey['D-512'])
            @($members | ForEach-Object -Process { [string]$_.Data.DistinguishedName } | Sort-Object) | Should -Be @('CN=S-1-5-11,CN=ForeignSecurityPrincipals,DC=t', 'CN=U1,DC=t', 'CN=U2,DC=t')
            @($members | Where-Object -FilterScript { $_.Type -eq 'External' }).Data.Sid | Should -Be 'S-1-5-11'
        }
    }

    It 'repère les identités qui peuvent modifier un objet, alias SDDL traduits' {
        InModuleScope -ModuleName 'ADSF.Rules' -ScriptBlock {
            $trustees = @(Get-ADSFWriteTrustee -Sddl 'O:DAG:DAD:(A;;GA;;;DA)(A;;GR;;;AU)(A;CIIO;GA;;;CO)(A;;WD;;;S-1-5-21-1-2-3-1100)(D;;GA;;;WD)' -DomainSid 'S-1-5-21-1-2-3')
            @($trustees.Sid) | Should -Be @('S-1-5-21-1-2-3-512', 'S-1-5-21-1-2-3-1100')
        }
    }

    It 'trouve une boucle d''imbrication une seule fois' {
        InModuleScope -ModuleName 'ADSF.Rules' -ScriptBlock {
            $records = @(
                [pscustomobject]@{ Type = 'Group'; Data = [pscustomobject]@{ DistinguishedName = 'CN=A,DC=t'; Sid = 'S-1-5-21-1-2-3-1201'; WellKnown = $null; Members = @('CN=B,DC=t') } }
                [pscustomobject]@{ Type = 'Group'; Data = [pscustomobject]@{ DistinguishedName = 'CN=B,DC=t'; Sid = 'S-1-5-21-1-2-3-1202'; WellKnown = $null; Members = @('CN=C,DC=t') } }
                [pscustomobject]@{ Type = 'Group'; Data = [pscustomobject]@{ DistinguishedName = 'CN=C,DC=t'; Sid = 'S-1-5-21-1-2-3-1203'; WellKnown = $null; Members = @('CN=A,DC=t') } }
            )
            $manifest = [pscustomobject]@{ SnapshotId = 'S'; Forest = 't'; Domain = 't'; DomainSid = 'S-1-5-21-1-2-3'; Collections = @() }
            $index = New-ADSFIndexFromRecord -Manifest $manifest -Record $records -ReferenceDate ([datetime]::UtcNow) -Path ''
            $loops = @(Get-ADSFGroupLoop -Index $index)
            $loops.Count | Should -Be 1
            @($loops[0].Path).Count | Should -Be 3
        }
    }
}
