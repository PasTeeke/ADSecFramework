#Requires -Version 5.1
# Tests unitaires du graphe des chemins de contrôle (ADSF.Rules, lot 3a) : arcs tirés des ACE,
# des propriétaires, de l'appartenance, des conteneurs et des GPO ; refus, ACE héritables
# seulement, descripteur par défaut, DACL protégée, DCSync cumulé ; identités d'entrée.

BeforeAll {
    $repositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'ADSecFramework.psd1') -Force
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'Tests/Helpers/ADSF.TestHelpers.psm1') -Force
    Disable-ADSFTestWarning
    $script:FixturePath = Join-Path -Path $repositoryRoot -ChildPath 'Tests/Fixtures/Snapshots/corp.exemple.fr'
    $script:Sid = 'S-1-5-21-1-2-3'
    $script:Dn = 'DC=lab,DC=test'

    function script:New-TestPrincipal {
        param([string]$Type, [string]$Name, [string]$Rid, [string]$Container = 'OU=Staff', [string]$Key, [string[]]$Members = @())
        $data = [ordered]@{
            SamAccountName = $Name; DistinguishedName = ('CN={0},{1},{2}' -f $Name, $Container, $script:Dn); Sid = ('{0}-{1}' -f $script:Sid, $Rid)
            WellKnown = $Key; SidHistory = @(); Enabled = $true; UacFlags = @('NORMAL_ACCOUNT'); PrimaryGroupId = 513; AllowedToDelegateTo = @()
            AllowedToActOnBehalfSddl = $null; DnsHostName = $null; Members = $Members
        }
        if ($Type -eq 'Computer') {
            $data.UacFlags = @('WORKSTATION_TRUST_ACCOUNT'); $data.PrimaryGroupId = 515; $data.DnsHostName = ('{0}.lab.test' -f $Name.ToLowerInvariant())
            $data.SamAccountName = $Name + '$'
        }
        return [pscustomobject]@{ Type = $Type; Data = [pscustomobject]$data }
    }

    function script:New-TestAce {
        param([string]$Sid, [string[]]$Rights, [string]$Name, [string]$Kind = 'Allow', [switch]$InheritOnly, [switch]$Inherited, [long]$Mask = 0x10000000, [string]$InheritedObjectType)
        return [pscustomobject]@{ Kind = $Kind; Sid = $Sid; Mask = $Mask; Rights = $Rights; ObjectType = $null; ObjectTypeName = $Name; InheritedObjectType = $InheritedObjectType
            InheritedObjectTypeName = $null; Inherited = [bool]$Inherited; InheritOnly = [bool]$InheritOnly; Inheritable = $false }
    }

    function script:New-TestPermission {
        param([string]$Dn, [string]$Class, [object[]]$Aces = @(), [string]$Owner = "$script:Sid-512", [switch]$Protected)
        return [pscustomobject]@{ Type = 'Permission'; Data = [pscustomobject]@{ DistinguishedName = $Dn; ObjectGuid = $null; Sid = $null; ObjectClass = $Class; Owner = $Owner
                DaclProtected = [bool]$Protected; AceCount = @($Aces).Count; Aces = @($Aces) } }
    }

    # Annuaire de base : Domain Admins (admin), Administrateurs, OU Staff (bob, carol, helpdesk, pc1).
    function script:New-TestRecordSet {
        $records = [System.Collections.Generic.List[object]]::new()
        $admin = New-TestPrincipal -Type 'User' -Name 'admin' -Rid '500' -Container 'CN=Users' -Key 'D-500'
        $records.Add($admin)
        $records.Add((New-TestPrincipal -Type 'Group' -Name 'DomainAdmins' -Rid '512' -Container 'CN=Users' -Key 'D-512' -Members @($admin.Data.DistinguishedName)))
        $records.Add([pscustomobject]@{ Type = 'Group'; Data = [pscustomobject]@{ SamAccountName = 'Administrators'; DistinguishedName = ('CN=Administrators,CN=Builtin,{0}' -f $script:Dn); Sid = 'S-1-5-32-544'; WellKnown = 'B-544'; SidHistory = @(); Members = @(('CN=DomainAdmins,CN=Users,{0}' -f $script:Dn)) } })
        $records.Add((New-TestPrincipal -Type 'User' -Name 'bob' -Rid '1102'))
        $records.Add((New-TestPrincipal -Type 'User' -Name 'carol' -Rid '1103'))
        $records.Add((New-TestPrincipal -Type 'User' -Name 'dave' -Rid '1104'))
        $records.Add((New-TestPrincipal -Type 'Group' -Name 'helpdesk' -Rid '1200' -Members @(('CN=carol,OU=Staff,{0}' -f $script:Dn))))
        $records.Add((New-TestPrincipal -Type 'Computer' -Name 'PC1' -Rid '1300'))
        $records.Add([pscustomobject]@{ Type = 'Domain'; Data = [pscustomobject]@{ DistinguishedName = $script:Dn; Sid = $script:Sid; DomainControllersContainer = ('OU=Domain Controllers,{0}' -f $script:Dn) } })
        $records.Add([pscustomobject]@{ Type = 'OrganizationalUnit'; Data = [pscustomobject]@{ DistinguishedName = ('OU=Staff,{0}' -f $script:Dn); Name = 'Staff' } })
        $records.Add([pscustomobject]@{ Type = 'PermissionFilter'; Data = [pscustomobject]@{ Version = '1.0'; SkippedSids = @('S-1-5-18', "$script:Sid-512", "$script:Sid-519") } })
        return , $records
    }

    function script:Get-TestPath {
        param([object[]]$Records, [string[]]$AdditionalTier0 = @())
        $manifest = [pscustomobject]@{ SnapshotId = 'SNP-TEST'; Forest = 'lab.test'; Domain = 'lab.test'; DomainSid = $script:Sid; Collections = @() }
        return @(InModuleScope -ModuleName 'ADSF.Rules' -Parameters @{ Manifest = $manifest; Records = $Records; Extra = $AdditionalTier0 } -ScriptBlock {
                param($Manifest, $Records, $Extra)
                $index = New-ADSFIndexFromRecord -Manifest $Manifest -Record $Records -ReferenceDate ([datetime]'2026-12-01T00:00:00Z').ToUniversalTime() -Path ''
                $graph = New-ADSFControlGraph -Index $index -AdditionalTier0 $Extra
                Get-ADSFGraphPath -Index $index -Graph $graph
            })
    }
}

AfterAll {
    Enable-ADSFTestWarning
    Remove-Module -Name 'ADSecFramework', 'ADSF.TestHelpers' -Force -ErrorAction SilentlyContinue
}

Describe 'Graphe des chemins de contrôle' {
    It 'ne trouve aucun chemin dans un annuaire sans délégation' {
        Get-TestPath -Records (New-TestRecordSet).ToArray() | Should -BeNullOrEmpty
    }

    It 'relève un GenericAll sur Domain Admins, avec la cible et le droit' {
        $records = New-TestRecordSet
        $records.Add((New-TestPermission -Dn ('CN=DomainAdmins,CN=Users,{0}' -f $script:Dn) -Class 'group' -Aces @(New-TestAce -Sid "$script:Sid-1102" -Rights 'GenericAll')))
        $paths = Get-TestPath -Records $records.ToArray()
        $paths.Count | Should -Be 1
        $paths[0].Principal | Should -Be 'bob'
        $paths[0].FirstRight | Should -Be 'GenericAll'
        $paths[0].Target | Should -Be 'DomainAdmins'
        $paths[0].Hops | Should -Be 1
    }

    It 'nomme le groupe d''entrée et compte ses membres, sans lister les membres eux-mêmes' {
        $records = New-TestRecordSet
        $records.Add((New-TestPermission -Dn ('CN=DomainAdmins,CN=Users,{0}' -f $script:Dn) -Class 'group' -Aces @(New-TestAce -Sid "$script:Sid-1200" -Rights 'WriteProperty' -Name 'member' -Mask 0x20)))
        $paths = Get-TestPath -Records $records.ToArray()
        $paths.Count | Should -Be 1
        $paths[0].Principal | Should -Be 'helpdesk'
        $paths[0].FirstRight | Should -Be 'AddMember'
        $paths[0].MemberCount | Should -Be 1
    }

    It 'suit un chemin en plusieurs étapes : propriétaire, puis réinitialisation de mot de passe d''un administrateur' {
        $records = New-TestRecordSet
        $records.Add((New-TestPermission -Dn ('CN=PC1,OU=Staff,{0}' -f $script:Dn) -Class 'computer' -Owner "$script:Sid-1104"))
        $records.Add((New-TestPermission -Dn ('CN=admin,CN=Users,{0}' -f $script:Dn) -Class 'user' -Aces @(New-TestAce -Sid "$script:Sid-1300" -Rights 'ExtendedRight' -Name 'User-Force-Change-Password' -Mask 0x100)))
        $paths = @(Get-TestPath -Records $records.ToArray() | Where-Object -FilterScript { $_.Principal -eq 'dave' })
        $paths.Count | Should -Be 1
        $paths[0].Hops | Should -Be 2
        @($paths[0].Steps.Kind) | Should -Be @('Owner', 'ForceChangePassword')
        $paths[0].Target | Should -Be 'admin'
    }

    It 'ignore une ACE annulée par un refus, une ACE héritable seulement et une ACE d''une autre classe' {
        $records = New-TestRecordSet
        $records.Add((New-TestPermission -Dn ('CN=DomainAdmins,CN=Users,{0}' -f $script:Dn) -Class 'group' -Aces @(
                    (New-TestAce -Sid "$script:Sid-1102" -Rights 'GenericAll' -Kind 'Deny')
                    (New-TestAce -Sid "$script:Sid-1102" -Rights 'GenericAll')
                    (New-TestAce -Sid "$script:Sid-1103" -Rights 'GenericAll' -InheritOnly)
                    (New-TestAce -Sid "$script:Sid-1104" -Rights 'GenericAll' -Inherited -InheritedObjectType 'bf967aba-0de6-11d0-a285-00aa003049e2')
                )))
        $records.Add([pscustomobject]@{ Type = 'ClassDefault'; Data = [pscustomobject]@{ Class = 'user'; Guid = 'bf967aba-0de6-11d0-a285-00aa003049e2'; Aces = @() } })
        $records.Add([pscustomobject]@{ Type = 'ClassDefault'; Data = [pscustomobject]@{ Class = 'group'; Guid = 'bf967a9c-0de6-11d0-a285-00aa003049e2'; Aces = @() } })
        Get-TestPath -Records $records.ToArray() | Should -BeNullOrEmpty
    }

    It 'ignore une ACE du descripteur par défaut de la classe' {
        $records = New-TestRecordSet
        $ace = New-TestAce -Sid "$script:Sid-1102" -Rights 'GenericAll'
        $records.Add((New-TestPermission -Dn ('CN=DomainAdmins,CN=Users,{0}' -f $script:Dn) -Class 'group' -Aces @($ace)))
        $records.Add([pscustomobject]@{ Type = 'ClassDefault'; Data = [pscustomobject]@{ Class = 'group'; Guid = 'bf967a9c-0de6-11d0-a285-00aa003049e2'; Aces = @($ace) } })
        Get-TestPath -Records $records.ToArray() | Should -BeNullOrEmpty
    }

    It 'exige les deux droits de réplication pour un DCSync, y compris cumulés par appartenance' {
        $records = New-TestRecordSet
        $records.Add((New-TestPermission -Dn $script:Dn -Class 'domainDNS' -Owner 'S-1-5-32-544' -Aces @(
                    (New-TestAce -Sid "$script:Sid-1102" -Rights 'ExtendedRight' -Name 'DS-Replication-Get-Changes' -Mask 0x100)
                    (New-TestAce -Sid "$script:Sid-1103" -Rights 'ExtendedRight' -Name 'DS-Replication-Get-Changes-All' -Mask 0x100)
                    (New-TestAce -Sid "$script:Sid-1200" -Rights 'ExtendedRight' -Name 'DS-Replication-Get-Changes' -Mask 0x100)
                )))
        $paths = @(Get-TestPath -Records $records.ToArray())
        @($paths.Principal) | Should -Be @('carol')
        $paths[0].FirstRight | Should -Be 'DCSync'
        $paths[0].Target | Should -Be 'lab.test'
    }

    It 'propage le contrôle d''une OU à ses objets, sauf à ceux dont la DACL est protégée' {
        $records = New-TestRecordSet
        $records.Add((New-TestPermission -Dn ('OU=Staff,{0}' -f $script:Dn) -Class 'organizationalUnit' -Aces @(New-TestAce -Sid "$script:Sid-1102" -Rights 'GenericAll')))
        $paths = @(Get-TestPath -Records $records.ToArray() -AdditionalTier0 @(('CN=dave,OU=Staff,{0}' -f $script:Dn)))
        $paths.Count | Should -Be 1
        @($paths[0].Steps.Kind) | Should -Be @('GenericAll', 'Contains')
        $records.Add((New-TestPermission -Dn ('CN=dave,OU=Staff,{0}' -f $script:Dn) -Class 'user' -Protected))
        Get-TestPath -Records $records.ToArray() -AdditionalTier0 @(('CN=dave,OU=Staff,{0}' -f $script:Dn)) | Should -BeNullOrEmpty
    }

    It 'suit la portée d''une GPO liée à une OU qui contient un actif Tier 0' {
        $records = New-TestRecordSet
        $gpo = 'CN={{22222222-2222-2222-2222-222222222222}},CN=Policies,CN=System,{0}' -f $script:Dn
        $records.Add([pscustomobject]@{ Type = 'GroupPolicy'; Data = [pscustomobject]@{ DistinguishedName = $gpo; DisplayName = 'GPO-Staff' } })
        $records.Add([pscustomobject]@{ Type = 'GpoLink'; Data = [pscustomobject]@{ ContainerDistinguishedName = ('OU=Staff,{0}' -f $script:Dn); GpoDistinguishedName = $gpo; Enabled = $true } })
        $records.Add((New-TestPermission -Dn $gpo -Class 'groupPolicyContainer' -Aces @(New-TestAce -Sid "$script:Sid-1102" -Rights 'WriteProperty' -Name 'gPCFileSysPath' -Mask 0x20)))
        $paths = @(Get-TestPath -Records $records.ToArray() -AdditionalTier0 @('pc1.lab.test'))
        @($paths[0].Steps.Kind) | Should -Be @('WriteGpoPath', 'GpoLink', 'GpoApplies')
        $paths[0].Target | Should -Be 'PC1$'
    }

    It 'calcule les chemins du snapshot de test avec Get-ADSFControlPath et écrit le sous-graphe' {
        $graphFile = Join-Path -Path $TestDrive -ChildPath 'graph.json'
        $paths = @(Get-ADSFControlPath -SnapshotPath $script:FixturePath -GraphPath $graphFile -WarningAction SilentlyContinue)
        @($paths.Principal | Sort-Object) | Should -Be @('GG-Lyon', 'GG-Paris', 'j.martin')
        @($paths | Where-Object -FilterScript { $_.Principal -eq 'j.martin' })[0].FirstRight | Should -Be 'DCSync'
        $graph = Get-Content -LiteralPath $graphFile -Raw -Encoding UTF8 | ConvertFrom-Json
        @($graph.Nodes | Where-Object -FilterScript { $_.Tier0 }).Count | Should -BeGreaterThan 5
        @($graph.Edges | Where-Object -FilterScript { $_.Kind -eq 'DCSync' }).Count | Should -Be 1
        @(Get-ADSFControlPath -SnapshotPath $script:FixturePath -Principal 'GG-*' -WarningAction SilentlyContinue).Count | Should -Be 2
    }
}
