#Requires -Version 5.1
# Tests unitaires d'ADSF.Collect. L'annuaire est simulé : les fonctions privées de
# Private/DirectoryAccess.ps1 (ADSF.Collect et ADSF.Core) sont remplacées par des Mock. La
# recherche LDAP simulée applique la base, l'étendue et un sous-ensemble des filtres LDAP
# (&, |, !, égalité, présence) à un petit annuaire en mémoire.

BeforeAll {
    $repositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'ADSecFramework.psd1') -Force
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'Tests/Helpers/ADSF.TestHelpers.psm1') -Force
    $script:Utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
    $script:Credential = New-ADSFTestCredential
    $script:DomainDn = 'DC=corp,DC=exemple,DC=fr'
    $script:ConfigNc = 'CN=Configuration,DC=corp,DC=exemple,DC=fr'
    $script:SchemaNc = 'CN=Schema,CN=Configuration,DC=corp,DC=exemple,DC=fr'

    function script:New-TestSecurityDescriptor {
        param([string]$Sddl)
        $descriptor = [pscustomobject]@{ Kind = 'SecurityDescriptor' }
        $descriptor | Add-Member -MemberType NoteProperty -Name 'TestSddl' -Value $Sddl
        $descriptor | Add-Member -MemberType ScriptMethod -Name 'GetSecurityDescriptorSddlForm' -Value { param($Sections) $null = $Sections; $this.TestSddl }
        return $descriptor
    }

    function script:New-TestObject {
        param([string]$Dn, [string[]]$Class, [string]$Category, [hashtable]$Attributes = @{})
        $store = @{}
        foreach ($key in $Attributes.Keys) { $store[$key] = $Attributes[$key] }
        $store['objectClass'] = @($Class)
        if ($Category) { $store['objectCategory'] = $Category }
        if (-not $store.ContainsKey('objectGUID')) { $store['objectGUID'] = [guid]::NewGuid() }
        if (-not $store.ContainsKey('nTSecurityDescriptor')) {
            $store['nTSecurityDescriptor'] = New-TestSecurityDescriptor -Sddl 'O:DAG:DAD:(A;;GA;;;DA)(A;;GR;;;AU)'
        }
        $name = ($Dn -split ',', 2)[0] -replace '^[A-Za-z]+=', ''
        return [pscustomobject]@{ Dn = $Dn; Name = $name; Attributes = $store }
    }

    # Découpe « (a)(b)(c) » en éléments de premier niveau.
    function script:Split-TestFilter {
        param([string]$Text)
        $parts = [System.Collections.Generic.List[string]]::new()
        $depth = 0
        $start = 0
        for ($index = 0; $index -lt $Text.Length; $index++) {
            if ($Text[$index] -eq '(') {
                if ($depth -eq 0) { $start = $index }
                $depth++
            }
            elseif ($Text[$index] -eq ')') {
                $depth--
                if ($depth -eq 0) { $parts.Add($Text.Substring($start, $index - $start + 1)) }
            }
        }
        return $parts.ToArray()
    }

    function script:Test-TestFilter {
        param([string]$Filter, [object]$Object)
        $inner = $Filter.Substring(1, $Filter.Length - 2)
        if ($inner.StartsWith('&')) {
            foreach ($part in Split-TestFilter -Text $inner.Substring(1)) {
                if (-not (Test-TestFilter -Filter $part -Object $Object)) { return $false }
            }
            return $true
        }
        if ($inner.StartsWith('|')) {
            foreach ($part in Split-TestFilter -Text $inner.Substring(1)) {
                if (Test-TestFilter -Filter $part -Object $Object) { return $true }
            }
            return $false
        }
        if ($inner.StartsWith('!')) {
            return (-not (Test-TestFilter -Filter $inner.Substring(1) -Object $Object))
        }
        $attribute, $value = $inner -split '=', 2
        $present = $null
        foreach ($key in $Object.Attributes.Keys) {
            if ($key -ieq $attribute) { $present = $Object.Attributes[$key] }
        }
        if ($null -eq $present) { return $false }
        if ($value -eq '*') { return $true }
        foreach ($item in @($present)) {
            if ([string]$item -ieq $value) { return $true }
        }
        return $false
    }

    function script:Search-TestDirectory {
        param([string]$SearchBase, [string]$LDAPFilter, [string[]]$Properties, [string]$SearchScope)
        $script:Requests.Add([pscustomobject]@{ Base = $SearchBase; Filter = $LDAPFilter; Properties = @($Properties); Scope = $SearchScope })
        foreach ($object in $script:Objects) {
            $dn = $object.Dn
            $inScope = $false
            switch ($SearchScope) {
                'Base' { $inScope = ($dn -ieq $SearchBase) }
                'OneLevel' { $inScope = ((($dn -split ',', 2)[1]) -ieq $SearchBase) }
                default { $inScope = ($dn -ieq $SearchBase -or $dn.EndsWith(',' + $SearchBase, [System.StringComparison]::OrdinalIgnoreCase)) }
            }
            if (-not $inScope -or -not (Test-TestFilter -Filter $LDAPFilter -Object $object)) {
                continue
            }
            $result = [ordered]@{
                DistinguishedName = $dn
                Name              = $object.Name
                ObjectClass       = @($object.Attributes['objectClass'])[-1]
                ObjectGUID        = $object.Attributes['objectGUID']
            }
            foreach ($property in $Properties) {
                foreach ($key in $object.Attributes.Keys) {
                    if ($key -ieq $property) { $result[$property] = $object.Attributes[$key] }
                }
            }
            [pscustomobject]$result
        }
    }

    function script:New-TestDirectory {
        $sid = 'S-1-5-21-1004336348-1177238915-682003330'
        $created = [datetime]::new(2020, 5, 4, 10, 0, 0, [System.DateTimeKind]::Utc)
        $pwdLastSet = [datetime]::new(2026, 1, 15, 8, 30, 0, [System.DateTimeKind]::Utc).ToFileTimeUtc()
        $gpoDefault = '{31B2F340-016D-11D2-945F-00C04FB984F9}'
        $gpoDc = '{6AC1786C-016F-11D2-945F-00C04FB984F9}'
        $gpoParis = '{8D3B2F1A-1111-4E2B-9C3D-0A1B2C3D4E5F}'
        $objects = [System.Collections.Generic.List[object]]::new()

        $objects.Add((New-TestObject -Dn $script:DomainDn -Class 'top', 'domain', 'domainDNS' -Attributes @{
                    'ms-DS-MachineAccountQuota' = 10; minPwdLength = 7; pwdHistoryLength = 24; pwdProperties = 1
                    maxPwdAge = [long]-36288000000000; minPwdAge = [long]-864000000000; lockoutThreshold = 0
                    lockoutDuration = [long]-18000000000; lockOutObservationWindow = [long]-18000000000
                    gPLink = ('[LDAP://cn={0},cn=policies,cn=system,{1};1][LDAP://cn={2},cn=policies,cn=system,{1};2]' -f $gpoParis, $script:DomainDn, $gpoDefault)
                    gPOptions = 0; whenCreated = $created
                    nTSecurityDescriptor = (New-TestSecurityDescriptor -Sddl 'O:BAG:BAD:(A;;RP;;;AU)')
                }))
        $objects.Add((New-TestObject -Dn ('CN=System,{0}' -f $script:DomainDn) -Class 'top', 'container'))
        $objects.Add((New-TestObject -Dn ('CN=AdminSDHolder,CN=System,{0}' -f $script:DomainDn) -Class 'top', 'container'))
        $objects.Add((New-TestObject -Dn ('CN=Policies,CN=System,{0}' -f $script:DomainDn) -Class 'top', 'container'))
        foreach ($gpo in @(@{ Guid = $gpoDefault; Name = 'GPO-Defaut'; Flags = 0; Version = 0x00030005 }, @{ Guid = $gpoDc; Name = 'GPO-DC'; Flags = 1; Version = 0x00000002 }, @{ Guid = $gpoParis; Name = 'GPO-Paris'; Flags = 3; Version = 0 })) {
            $objects.Add((New-TestObject -Dn ('CN={0},CN=Policies,CN=System,{1}' -f $gpo.Guid, $script:DomainDn) -Class 'top', 'container', 'groupPolicyContainer' -Attributes @{
                        displayName = $gpo.Name; flags = $gpo.Flags; versionNumber = $gpo.Version; whenCreated = $created
                        gPCFileSysPath = ('\\corp.exemple.fr\SysVol\corp.exemple.fr\Policies\{0}' -f $gpo.Guid)
                    }))
        }
        $objects.Add((New-TestObject -Dn ('CN=Password Settings Container,CN=System,{0}' -f $script:DomainDn) -Class 'top', 'msDS-PasswordSettingsContainer'))
        $objects.Add((New-TestObject -Dn ('CN=PSO-Admins,CN=Password Settings Container,CN=System,{0}' -f $script:DomainDn) -Class 'top', 'msDS-PasswordSettings' -Attributes @{
                    'msDS-PasswordSettingsPrecedence' = 10; 'msDS-MinimumPasswordLength' = 16; 'msDS-MaximumPasswordAge' = [timespan]::FromDays(365)
                    'msDS-LockoutDuration' = [timespan]::MinValue; 'msDS-PSOAppliesTo' = @(('CN=Admins,CN=Users,{0}' -f $script:DomainDn))
                }))
        $objects.Add((New-TestObject -Dn ('CN=partenaire.exemple.com,CN=System,{0}' -f $script:DomainDn) -Class 'top', 'leaf', 'trustedDomain' -Attributes @{
                    trustPartner = 'partenaire.exemple.com'; flatName = 'PARTENAIRE'; trustDirection = 3; trustType = 2; trustAttributes = 0x8 -bor 0x4
                    'msDS-SupportedEncryptionTypes' = 0x18
                    securityIdentifier = [byte[]]@(1, 4, 0, 0, 0, 0, 0, 5, 21, 0, 0, 0, 1, 0, 0, 0, 2, 0, 0, 0, 3, 0, 0, 0)
                }))

        $objects.Add((New-TestObject -Dn ('OU=Domain Controllers,{0}' -f $script:DomainDn) -Class 'top', 'organizationalUnit' -Attributes @{
                    gPLink = ('[LDAP://cn={0},cn=policies,cn=system,{1};0]' -f $gpoDc, $script:DomainDn); whenCreated = $created
                }))
        $objects.Add((New-TestObject -Dn ('OU=Paris,{0}' -f $script:DomainDn) -Class 'top', 'organizationalUnit' -Attributes @{ gPOptions = 1; whenCreated = $created }))
        $objects.Add((New-TestObject -Dn ('OU=Postes,OU=Paris,{0}' -f $script:DomainDn) -Class 'top', 'organizationalUnit' -Attributes @{ whenCreated = $created }))
        $objects.Add((New-TestObject -Dn ('OU=Lyon,{0}' -f $script:DomainDn) -Class 'top', 'organizationalUnit' -Attributes @{ whenCreated = $created }))
        $objects.Add((New-TestObject -Dn ('CN=Users,{0}' -f $script:DomainDn) -Class 'top', 'container'))
        $objects.Add((New-TestObject -Dn ('CN=Builtin,{0}' -f $script:DomainDn) -Class 'top', 'builtinDomain'))

        $user = @('top', 'person', 'organizationalPerson', 'user')
        $objects.Add((New-TestObject -Dn ('CN=Administrateur,CN=Users,{0}' -f $script:DomainDn) -Class $user -Category 'person' -Attributes @{
                    objectSid = ('{0}-500' -f $sid); sAMAccountName = 'admin.local'; userAccountControl = 0x10200; adminCount = 1; primaryGroupID = 513
                    pwdLastSet = $pwdLastSet; lastLogonTimestamp = [long]0; accountExpires = [long]::MaxValue; whenCreated = $created
                }))
        $objects.Add((New-TestObject -Dn ('CN=krbtgt,CN=Users,{0}' -f $script:DomainDn) -Class $user -Category 'person' -Attributes @{
                    objectSid = ('{0}-502' -f $sid); sAMAccountName = 'krbtgt'; userAccountControl = 0x202; adminCount = 1; primaryGroupID = 513
                    servicePrincipalName = @('kadmin/changepw'); pwdLastSet = $pwdLastSet; whenCreated = $created
                }))
        $objects.Add((New-TestObject -Dn ('CN=svc-sql,OU=Paris,{0}' -f $script:DomainDn) -Class $user -Category 'person' -Attributes @{
                    objectSid = ('{0}-1105' -f $sid); sAMAccountName = 'svc-sql'; userPrincipalName = 'svc-sql@corp.exemple.fr'
                    userAccountControl = 0x410200; primaryGroupID = 513; servicePrincipalName = @('MSSQLSvc/sql01.corp.exemple.fr:1433')
                    'msDS-SupportedEncryptionTypes' = 0x4; 'msDS-KeyCredentialLink' = @('B:828:0002...', 'B:828:0003...')
                    pwdLastSet = $pwdLastSet; whenCreated = $created
                }))
        $objects.Add((New-TestObject -Dn ('CN=j.martin,OU=Lyon,{0}' -f $script:DomainDn) -Class $user -Category 'person' -Attributes @{
                    objectSid = ('{0}-1106' -f $sid); sAMAccountName = 'j.martin'; userAccountControl = 0x200; primaryGroupID = 513
                    sIDHistory = @(, [byte[]]@(1, 5, 0, 0, 0, 0, 0, 5, 21, 0, 0, 0, 9, 0, 0, 0, 8, 0, 0, 0, 7, 0, 0, 0, 0xF4, 0x01, 0, 0))
                    whenCreated = $created
                }))

        $computer = @('top', 'person', 'organizationalPerson', 'user', 'computer')
        $objects.Add((New-TestObject -Dn ('CN=DC01,OU=Domain Controllers,{0}' -f $script:DomainDn) -Class $computer -Category 'computer' -Attributes @{
                    objectSid = ('{0}-1000' -f $sid); sAMAccountName = 'DC01$'; dNSHostName = 'dc01.corp.exemple.fr'; userAccountControl = 0x82000
                    primaryGroupID = 516; operatingSystem = 'Windows Server 2022 Standard'; operatingSystemVersion = '10.0 (20348)'; whenCreated = $created
                }))
        $objects.Add((New-TestObject -Dn ('CN=PC042,OU=Postes,OU=Paris,{0}' -f $script:DomainDn) -Class $computer -Category 'computer' -Attributes @{
                    objectSid = ('{0}-1201' -f $sid); sAMAccountName = 'PC042$'; dNSHostName = 'pc042.corp.exemple.fr'; userAccountControl = 0x1000
                    primaryGroupID = 515; 'msLAPS-PasswordExpirationTime' = [datetime]::new(2026, 12, 1, 0, 0, 0, [System.DateTimeKind]::Utc).ToFileTimeUtc()
                    'ms-Mcs-AdmPwdExpirationTime' = [long]133000000000000000
                    'msDS-AllowedToActOnBehalfOfOtherIdentity' = (New-TestSecurityDescriptor -Sddl 'O:BAD:(A;;CR;;;S-1-5-21-1004336348-1177238915-682003330-1105)')
                    whenCreated = $created
                }))
        $objects.Add((New-TestObject -Dn ('CN=SRV-LYON,OU=Lyon,{0}' -f $script:DomainDn) -Class $computer -Category 'computer' -Attributes @{
                    objectSid = ('{0}-1202' -f $sid); sAMAccountName = 'SRV-LYON$'; userAccountControl = 0x81000; primaryGroupID = 515; whenCreated = $created
                }))
        $objects.Add((New-TestObject -Dn ('CN=gmsa-web,CN=Managed Service Accounts,{0}' -f $script:DomainDn) -Class ($computer + 'msDS-GroupManagedServiceAccount') -Category 'msDS-GroupManagedServiceAccount' -Attributes @{
                    objectSid = ('{0}-1301' -f $sid); sAMAccountName = 'gmsa-web$'; userAccountControl = 0x1000; 'msDS-ManagedPasswordInterval' = 30
                    'msDS-GroupMSAMembership' = (New-TestSecurityDescriptor -Sddl 'O:BAD:(A;;0x1;;;S-1-5-21-1004336348-1177238915-682003330-1202)')
                }))

        $groupClass = @('top', 'group')
        $objects.Add((New-TestObject -Dn ('CN=Admins,CN=Users,{0}' -f $script:DomainDn) -Class $groupClass -Category 'group' -Attributes @{
                    objectSid = ('{0}-512' -f $sid); sAMAccountName = 'grp-512'; groupType = -2147483646; adminCount = 1
                    member = @(('CN=Administrateur,CN=Users,{0}' -f $script:DomainDn), ('CN=svc-sql,OU=Paris,{0}' -f $script:DomainDn))
                }))
        $objects.Add((New-TestObject -Dn ('CN=Builtin544,CN=Builtin,{0}' -f $script:DomainDn) -Class $groupClass -Category 'group' -Attributes @{
                    objectSid = 'S-1-5-32-544'; sAMAccountName = 'grp-544'; groupType = -2147483643; adminCount = 1
                    member = @(('CN=Admins,CN=Users,{0}' -f $script:DomainDn))
                }))
        $objects.Add((New-TestObject -Dn ('CN=GG-Paris,OU=Paris,{0}' -f $script:DomainDn) -Class $groupClass -Category 'group' -Attributes @{
                    objectSid = ('{0}-1401' -f $sid); sAMAccountName = 'GG-Paris'; groupType = 8
                }))
        $objects.Add((New-TestObject -Dn ('CN=GG-Lyon,OU=Lyon,{0}' -f $script:DomainDn) -Class $groupClass -Category 'group' -Attributes @{
                    objectSid = ('{0}-1402' -f $sid); sAMAccountName = 'GG-Lyon'; groupType = -2147483646
                }))

        $objects.Add((New-TestObject -Dn $script:ConfigNc -Class 'top', 'configuration'))
        $objects.Add((New-TestObject -Dn $script:SchemaNc -Class 'top', 'dMD' -Attributes @{ objectVersion = 88 }))
        foreach ($attribute in @('msDS-KeyCredentialLink', 'msDS-AllowedToActOnBehalfOfOtherIdentity', 'msLAPS-PasswordExpirationTime', 'msDS-GroupMSAMembership')) {
            $objects.Add((New-TestObject -Dn ('CN={0},{1}' -f $attribute, $script:SchemaNc) -Class 'top', 'attributeSchema' -Attributes @{ lDAPDisplayName = $attribute }))
        }
        $directoryService = 'CN=Directory Service,CN=Windows NT,CN=Services,{0}' -f $script:ConfigNc
        $objects.Add((New-TestObject -Dn $directoryService -Class 'top', 'nTDSService' -Attributes @{ dSHeuristics = '00000001'; tombstoneLifetime = 180 }))
        $objects.Add((New-TestObject -Dn ('CN=Optional Features,{0}' -f $directoryService) -Class 'top', 'container'))
        $objects.Add((New-TestObject -Dn ('CN=Recycle Bin Feature,CN=Optional Features,{0}' -f $directoryService) -Class 'top', 'msDS-OptionalFeature' -Attributes @{
                    'msDS-OptionalFeatureGUID' = [guid]'766ddcd8-acd0-445e-f3b9-a7f9b6744f2a'; 'msDS-EnabledFeatureBL' = @(('CN=Partitions,{0}' -f $script:ConfigNc))
                }))
        $objects.Add((New-TestObject -Dn ('CN=Privileged Access Management Feature,CN=Optional Features,{0}' -f $directoryService) -Class 'top', 'msDS-OptionalFeature' -Attributes @{
                    'msDS-OptionalFeatureGUID' = [guid]'73e843ec-ec6c-4b4c-a7ec-3f4ee1b9c12f'
                }))
        $sites = 'CN=Sites,{0}' -f $script:ConfigNc
        $objects.Add((New-TestObject -Dn $sites -Class 'top', 'sitesContainer'))
        $objects.Add((New-TestObject -Dn ('CN=Siege,{0}' -f $sites) -Class 'top', 'site' -Attributes @{
                    gPLink = ('[LDAP://cn={0},cn=policies,cn=system,{1};0]' -f $gpoDefault, $script:DomainDn)
                }))
        $objects.Add((New-TestObject -Dn ('CN=Subnets,{0}' -f $sites) -Class 'top', 'subnetContainer'))
        $objects.Add((New-TestObject -Dn ('CN=10.1.0.0/16,CN=Subnets,{0}' -f $sites) -Class 'top', 'subnet' -Attributes @{ siteObject = ('CN=Siege,{0}' -f $sites) }))
        return $objects
    }

    function script:Register-CollectMock {
        Mock -ModuleName 'ADSF.Core' -CommandName 'Find-ADSFDomainController' -MockWith { $script:CoreDirectory.DomainController }
        Mock -ModuleName 'ADSF.Core' -CommandName 'Get-ADSFDirectoryDomain' -MockWith { $script:CoreDirectory.Domain }
        Mock -ModuleName 'ADSF.Core' -CommandName 'Get-ADSFDirectoryForest' -MockWith { $script:CoreDirectory.Forest }
        Mock -ModuleName 'ADSF.Core' -CommandName 'Get-ADSFDirectoryAccount' -MockWith { $script:CoreDirectory.Account }
        Mock -ModuleName 'ADSF.Core' -CommandName 'Find-ADSFDirectoryObjectBySid' -MockWith { $null }
        Mock -ModuleName 'ADSF.Core' -CommandName 'Get-ADSFComputerSystemInfo' -MockWith { $null }

        Mock -ModuleName 'ADSF.Collect' -CommandName 'Assert-ADSFCollectDirectoryModule' -MockWith { }
        Mock -ModuleName 'ADSF.Collect' -CommandName 'Get-ADSFCollectRootDse' -MockWith {
            [pscustomobject]@{
                defaultNamingContext       = $script:DomainDn
                configurationNamingContext = $script:ConfigNc
                schemaNamingContext        = $script:SchemaNc
                domainFunctionality        = 7
                forestFunctionality        = 7
            }
        }
        Mock -ModuleName 'ADSF.Collect' -CommandName 'Get-ADSFCollectDomain' -MockWith {
            [pscustomobject]@{
                DNSRoot = 'corp.exemple.fr'; NetBIOSName = 'CORP'; DomainMode = 'Windows2016Domain'; Forest = 'corp.exemple.fr'; ParentDomain = $null
                ChildDomains = @(); PDCEmulator = 'dc01.corp.exemple.fr'; RIDMaster = 'dc01.corp.exemple.fr'; InfrastructureMaster = 'dc01.corp.exemple.fr'
                DomainControllersContainer = ('OU=Domain Controllers,{0}' -f $script:DomainDn)
            }
        }
        Mock -ModuleName 'ADSF.Collect' -CommandName 'Get-ADSFCollectForest' -MockWith {
            [pscustomobject]@{
                Name = 'corp.exemple.fr'; RootDomain = 'corp.exemple.fr'; ForestMode = 'Windows2016Forest'; Domains = @('corp.exemple.fr')
                Sites = @('Siege'); GlobalCatalogs = @('dc01.corp.exemple.fr'); SchemaMaster = 'dc01.corp.exemple.fr'
                DomainNamingMaster = 'dc01.corp.exemple.fr'; UPNSuffixes = @(); SPNSuffixes = @()
            }
        }
        Mock -ModuleName 'ADSF.Collect' -CommandName 'Get-ADSFCollectDomainController' -MockWith {
            @([pscustomobject]@{
                    Name = 'DC01'; HostName = 'dc01.corp.exemple.fr'; Site = 'Siege'; OperatingSystem = 'Windows Server 2022 Standard'
                    OperatingSystemVersion = '10.0 (20348)'; IsGlobalCatalog = $true; IsReadOnly = $false; Enabled = $true
                    OperationMasterRoles = @('SchemaMaster', 'DomainNamingMaster', 'PDCEmulator', 'RIDMaster', 'InfrastructureMaster')
                    IPv4Address = '10.1.0.10'; IPv6Address = $null; ComputerObjectDN = ('CN=DC01,OU=Domain Controllers,{0}' -f $script:DomainDn)
                })
        }
        Mock -ModuleName 'ADSF.Collect' -CommandName 'Get-ADSFCollectObject' -MockWith {
            param($SearchBase, $LDAPFilter, $Properties, $SearchScope)
            if ([string]::IsNullOrEmpty($SearchScope)) { $SearchScope = 'Subtree' }
            Search-TestDirectory -SearchBase $SearchBase -LDAPFilter $LDAPFilter -Properties $Properties -SearchScope $SearchScope
        }
    }

    function script:Close-TestMission {
        $context = InModuleScope -ModuleName 'ADSF.Core' -ScriptBlock { $script:ADSFContext }
        if ($null -ne $context) {
            $null = Exit-ADSFMission -Confirm:$false
        }
        InModuleScope -ModuleName 'ADSF.Logging' -ScriptBlock { $script:ADSFLogSession = $null }
    }

    function script:Open-TestMission {
        param([string]$Root, [string[]]$ScopeOUs = @())
        $environment = New-ADSFTestEnvironment -Root $Root
        if ($ScopeOUs.Count -gt 0) {
            $text = [System.IO.File]::ReadAllText($environment.ProfilePath)
            $list = (@($ScopeOUs | ForEach-Object -Process { "'{0}'" -f $_ }) -join ', ')
            $text = $text.Replace('OUs = @()', ('OUs = @({0})' -f $list))
            [System.IO.File]::WriteAllText($environment.ProfilePath, $text, (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $true))
        }
        return (Enter-ADSFMission -Client 'ClientA' -Credential $script:Credential -SettingsPath $environment.SettingsPath -WarningAction SilentlyContinue)
    }

    function script:Get-TestRecord {
        param([string]$Type)
        return @(Get-ADSFSnapshot -Type $Type)
    }
}

AfterAll {
    Remove-Module -Name 'ADSecFramework', 'ADSF.TestHelpers' -Force -ErrorAction SilentlyContinue
}

Describe 'Get-ADSFCollector' {
    It 'liste les treize collecteurs dans l''ordre, avec une description' {
        $collectors = @(Get-ADSFCollector)
        @($collectors.Name) | Should -Be @('Forest', 'Domain', 'DomainControllers', 'Trusts', 'PasswordPolicies', 'OrganizationalUnits',
            'Users', 'Computers', 'Groups', 'ServiceAccounts', 'GroupPolicies', 'Sites', 'Acl')
        @($collectors | Where-Object -FilterScript { [string]::IsNullOrEmpty($_.Description) }) | Should -BeNullOrEmpty
        @($collectors.Order) | Should -Be @(1..13)
    }

    It 'filtre par nom' {
        @(Get-ADSFCollector -Name 'Gr*').Name | Should -Be @('Groups', 'GroupPolicies')
    }

    It 'propose à Invoke-ADSFCollection exactement les mêmes collecteurs' {
        $validateSet = (Get-Command -Name 'Invoke-ADSFCollection').Parameters['Collector'].Attributes |
            Where-Object -FilterScript { $_ -is [System.Management.Automation.ValidateSetAttribute] }
        @($validateSet.ValidValues) | Should -Be @(Get-ADSFCollector).Name
    }
}

Describe 'Invoke-ADSFCollection - collecte complète' {
    BeforeAll {
        $script:CoreDirectory = Get-ADSFTestDirectoryData
        $script:Objects = New-TestDirectory
        $script:Requests = [System.Collections.Generic.List[object]]::new()
        Register-CollectMock
        $script:Context = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'complete')
        $script:Snapshot = Invoke-ADSFCollection
    }

    AfterAll {
        Close-TestMission
    }

    It 'exige une session de mission ouverte' {
        InModuleScope -ModuleName 'ADSF.Core' -ScriptBlock { $script:SavedContext = $script:ADSFContext; $script:ADSFContext = $null }
        try {
            { Invoke-ADSFCollection } | Should -Throw -ErrorId 'ADSF.CORE.003*'
        }
        finally {
            InModuleScope -ModuleName 'ADSF.Core' -ScriptBlock { $script:ADSFContext = $script:SavedContext }
        }
    }

    It 'écrit les données et le manifeste dans le dossier de la session' {
        $script:Snapshot.SnapshotId | Should -Match '^SNP-\d{8}-\d{6}-[0-9a-f]{4}$'
        $script:Snapshot.Status | Should -Be 'Complete'
        $script:Snapshot.RunId | Should -Be $script:Context.RunId
        $script:Snapshot.Path | Should -Be (Join-Path -Path $script:Context.OutputPath -ChildPath 'snapshot.ndjson')
        Test-Path -LiteralPath $script:Snapshot.Path | Should -BeTrue
        Test-Path -LiteralPath $script:Snapshot.ManifestPath | Should -BeTrue
        Test-Path -LiteralPath ($script:Snapshot.Path + '.tmp') | Should -BeFalse
        (Get-FileHash -LiteralPath $script:Snapshot.Path -Algorithm SHA256).Hash.ToLowerInvariant() | Should -Be $script:Snapshot.Sha256
        @($script:Snapshot.Collectors | Where-Object -FilterScript { $_.Status -ne 'Success' }) | Should -BeNullOrEmpty
    }

    It 'compte les enregistrements par type' {
        $counts = $script:Snapshot.RecordCounts
        $counts['Forest'] | Should -Be 1
        $counts['Domain'] | Should -Be 1
        $counts['DomainController'] | Should -Be 1
        $counts['Trust'] | Should -Be 1
        $counts['PasswordPolicy'] | Should -Be 1
        $counts['OrganizationalUnit'] | Should -Be 4
        $counts['User'] | Should -Be 4
        $counts['Computer'] | Should -Be 3
        $counts['Group'] | Should -Be 4
        $counts['ServiceAccount'] | Should -Be 1
        $counts['GroupPolicy'] | Should -Be 3
        $counts['Site'] | Should -Be 1
        $counts['GpoLink'] | Should -Be 4
        $script:Snapshot.LineCount | Should -Be (@($counts.Values) | Measure-Object -Sum).Sum
    }

    It 'écrit un objet JSON par ligne, en UTF-8 sans BOM, avec Type, Id et Data' {
        $bytes = [System.IO.File]::ReadAllBytes($script:Snapshot.Path)
        ('{0:X2}{1:X2}{2:X2}' -f $bytes[0], $bytes[1], $bytes[2]) | Should -Not -Be 'EFBBBF'
        $lines = [System.IO.File]::ReadAllLines($script:Snapshot.Path, $script:Utf8NoBom)
        $lines.Count | Should -Be $script:Snapshot.LineCount
        foreach ($line in $lines) {
            $item = $line | ConvertFrom-Json
            @($item.PSObject.Properties.Name) | Should -Be @('Type', 'Id', 'Data')
        }
    }

    It 'déclare un instantané intègre, confirmé par le journal de la session' {
        (Test-ADSFSnapshotIntegrity).Status | Should -Be 'Pass'
        $result = Test-ADSFSnapshotIntegrity -Path $script:Context.OutputPath -LogPath $script:Context.LogPath
        $result.Status | Should -Be 'Pass'
        $result.Data.SnapshotId | Should -Be $script:Snapshot.SnapshotId
        $entry = @(Get-ADSFLog -Path $script:Context.LogPath -Action 'Collect.Complete')
        $entry.Count | Should -Be 1
        $entry[0].Data.Sha256 | Should -Be $script:Snapshot.Sha256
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

    It 'collecte la forêt : schéma, dSHeuristics, corbeille AD' {
        $forest = @(Get-TestRecord -Type 'Forest')[0]
        $forest.Id | Should -Be 'corp.exemple.fr'
        $forest.Data.SchemaVersion | Should -Be 88
        $forest.Data.DSHeuristics | Should -Be '00000001'
        $forest.Data.TombstoneLifetimeDays | Should -Be 180
        $recycleBin = @($forest.Data.OptionalFeatures | Where-Object -FilterScript { $_.FeatureGuid -eq '766ddcd8-acd0-445e-f3b9-a7f9b6744f2a' })[0]
        $recycleBin.Enabled | Should -BeTrue
        $pam = @($forest.Data.OptionalFeatures | Where-Object -FilterScript { $_.FeatureGuid -eq '73e843ec-ec6c-4b4c-a7ec-3f4ee1b9c12f' })[0]
        $pam.Enabled | Should -BeFalse
        @($forest.Data.SchemaOptionalAttributes) | Should -Not -Contain 'ms-Mcs-AdmPwdExpirationTime'
    }

    It 'collecte le domaine : quota de comptes machines et politique de mots de passe' {
        $domain = @(Get-TestRecord -Type 'Domain')[0]
        $domain.Id | Should -Be $script:CoreDirectory.DomainSid
        $domain.Data.MachineAccountQuota | Should -Be 10
        $domain.Data.PasswordPolicy.MinPasswordLength | Should -Be 7
        $domain.Data.PasswordPolicy.ComplexityEnabled | Should -BeTrue
        $domain.Data.PasswordPolicy.ReversibleEncryptionEnabled | Should -BeFalse
        $domain.Data.PasswordPolicy.MaxPasswordAgeDays | Should -Be 42
        $domain.Data.PasswordPolicy.MinPasswordAgeDays | Should -Be 1
        $domain.Data.PasswordPolicy.LockoutDurationMinutes | Should -Be 30
        $domain.Data.GpLinkCount | Should -Be 2
        $domain.Data.DomainControllersContainer | Should -Be ('OU=Domain Controllers,{0}' -f $script:DomainDn)
    }

    It 'décode les liens de GPO : ordre, lien désactivé, lien appliqué' {
        $links = @(Get-TestRecord -Type 'GpoLink' | Where-Object -FilterScript { $_.Data.ContainerType -eq 'Domain' } | Sort-Object -Property { $_.Data.LinkOrder })
        $links.Count | Should -Be 2
        $links[0].Data.GpoGuid | Should -Be '{31B2F340-016D-11D2-945F-00C04FB984F9}'
        $links[0].Data.LinkOrder | Should -Be 1
        $links[0].Data.Enforced | Should -BeTrue
        $links[0].Data.Enabled | Should -BeTrue
        $links[1].Data.Enabled | Should -BeFalse
        $links[1].Data.Enforced | Should -BeFalse
        @(Get-TestRecord -Type 'GpoLink' | Where-Object -FilterScript { $_.Data.ContainerType -eq 'Site' }).Count | Should -Be 1
    }

    It 'collecte les contrôleurs de domaine et les approbations' {
        $controller = @(Get-TestRecord -Type 'DomainController')[0]
        $controller.Data.IsGlobalCatalog | Should -BeTrue
        @($controller.Data.OperationMasterRoles).Count | Should -Be 5
        $trust = @(Get-TestRecord -Type 'Trust')[0]
        $trust.Data.Direction | Should -Be 'Bidirectional'
        $trust.Data.Type | Should -Be 'Uplevel'
        @($trust.Data.AttributeFlags) | Should -Be @('QUARANTINED_DOMAIN', 'FOREST_TRANSITIVE')
        @($trust.Data.EncryptionTypes) | Should -Be @('AES128-CTS-HMAC-SHA1-96', 'AES256-CTS-HMAC-SHA1-96')
        $trust.Data.Sid | Should -Be 'S-1-5-21-1-2-3'
    }

    It 'collecte les stratégies de mots de passe affinées' {
        $policy = @(Get-TestRecord -Type 'PasswordPolicy')[0]
        $policy.Data.Precedence | Should -Be 10
        $policy.Data.MaxPasswordAgeDays | Should -Be 365
        $policy.Data.LockoutDurationMinutes | Should -BeNullOrEmpty
        @($policy.Data.AppliesTo).Count | Should -Be 1
    }

    It 'collecte les utilisateurs : identités bien connues, indicateurs, dates, Key Credential' {
        $users = @(Get-TestRecord -Type 'User')
        $krbtgt = @($users | Where-Object -FilterScript { $_.Data.SamAccountName -eq 'krbtgt' })[0]
        $krbtgt.Data.WellKnown | Should -Be 'D-502'
        $krbtgt.Data.Enabled | Should -BeFalse
        $krbtgt.Data.PasswordLastSet | Should -Be '2026-01-15T08:30:00.000Z'
        $admin = @($users | Where-Object -FilterScript { $_.Data.WellKnown -eq 'D-500' })[0]
        @($admin.Data.UacFlags) | Should -Contain 'DONT_EXPIRE_PASSWORD'
        $admin.Data.LastLogonTimestamp | Should -BeNullOrEmpty
        $admin.Data.AccountExpires | Should -BeNullOrEmpty
        $service = @($users | Where-Object -FilterScript { $_.Data.SamAccountName -eq 'svc-sql' })[0]
        @($service.Data.UacFlags) | Should -Contain 'DONT_REQ_PREAUTH'
        @($service.Data.EncryptionTypes) | Should -Be @('RC4-HMAC')
        @($service.Data.ServicePrincipalNames) | Should -Be @('MSSQLSvc/sql01.corp.exemple.fr:1433')
        $service.Data.KeyCredentialCount | Should -Be 2
        $service.Data.WhenCreated | Should -Be '2020-05-04T10:00:00.000Z'
        $service.Id | Should -Match '^[0-9a-f-]{36}$'
        $migrated = @($users | Where-Object -FilterScript { $_.Data.SamAccountName -eq 'j.martin' })[0]
        @($migrated.Data.SidHistory) | Should -Be @('S-1-5-21-9-8-7-500')
    }

    It 'collecte les ordinateurs : délégation, RBCD, LAPS sans mot de passe' {
        $computers = @(Get-TestRecord -Type 'Computer')
        $controller = @($computers | Where-Object -FilterScript { $_.Data.SamAccountName -eq 'DC01$' })[0]
        @($controller.Data.UacFlags) | Should -Contain 'TRUSTED_FOR_DELEGATION'
        @($controller.Data.UacFlags) | Should -Contain 'SERVER_TRUST_ACCOUNT'
        $workstation = @($computers | Where-Object -FilterScript { $_.Data.SamAccountName -eq 'PC042$' })[0]
        $workstation.Data.WindowsLapsExpiration | Should -Be '2026-12-01T00:00:00.000Z'
        $workstation.Data.LegacyLapsExpiration | Should -BeNullOrEmpty
        $workstation.Data.AllowedToActOnBehalfSddl | Should -Match 'S-1-5-21-1004336348-1177238915-682003330-1105'
        @($computers | Where-Object -FilterScript { $_.Data.SamAccountName -eq 'gmsa-web$' }) | Should -BeNullOrEmpty
    }

    It 'collecte les comptes de service gérés et les comptes autorisés à lire leur mot de passe' {
        $account = @(Get-TestRecord -Type 'ServiceAccount')[0]
        $account.Data.Kind | Should -Be 'GroupManagedServiceAccount'
        $account.Data.ManagedPasswordIntervalDays | Should -Be 30
        $account.Data.PasswordReadersSddl | Should -Match '682003330-1202'
    }

    It 'collecte les groupes : étendue, type, membres, groupes privilégiés' {
        $groups = @(Get-TestRecord -Type 'Group')
        $admins = @($groups | Where-Object -FilterScript { $_.Data.WellKnown -eq 'D-512' })[0]
        $admins.Data.GroupScope | Should -Be 'Global'
        $admins.Data.GroupCategory | Should -Be 'Security'
        $admins.Data.MemberCount | Should -Be 2
        $builtin = @($groups | Where-Object -FilterScript { $_.Data.WellKnown -eq 'B-544' })[0]
        $builtin.Data.GroupScope | Should -Be 'DomainLocal'
        $paris = @($groups | Where-Object -FilterScript { $_.Data.SamAccountName -eq 'GG-Paris' })[0]
        $paris.Data.GroupScope | Should -Be 'Universal'
        $paris.Data.GroupCategory | Should -Be 'Distribution'
        @($paris.Data.Members) | Should -BeNullOrEmpty
    }

    It 'collecte les GPO : état et versions' {
        $gpos = @(Get-TestRecord -Type 'GroupPolicy')
        $default = @($gpos | Where-Object -FilterScript { $_.Id -eq '{31B2F340-016D-11D2-945F-00C04FB984F9}' })[0]
        $default.Data.Status | Should -Be 'AllSettingsEnabled'
        $default.Data.UserVersion | Should -Be 3
        $default.Data.ComputerVersion | Should -Be 5
        @($gpos | Where-Object -FilterScript { $_.Data.DisplayName -eq 'GPO-Paris' })[0].Data.Status | Should -Be 'AllSettingsDisabled'
    }

    It 'collecte les sites et leurs sous-réseaux' {
        $site = @(Get-TestRecord -Type 'Site')[0]
        $site.Data.Name | Should -Be 'Siege'
        @($site.Data.Subnets) | Should -Be @('10.1.0.0/16')
    }

    It 'collecte les ACL des objets sensibles en SDDL, sans doublon' {
        $acls = @(Get-TestRecord -Type 'Acl')
        $root = @($acls | Where-Object -FilterScript { $_.Data.Reason -eq 'DomainRoot' })[0]
        $root.Data.Owner | Should -Be 'BA'
        $root.Data.Sddl | Should -Be 'O:BAG:BAD:(A;;RP;;;AU)'
        @($acls | Where-Object -FilterScript { $_.Data.Reason -eq 'AdminSDHolder' }).Count | Should -Be 1
        @($acls | Where-Object -FilterScript { $_.Data.Reason -eq 'GroupPolicy' }).Count | Should -Be 3
        @($acls | Where-Object -FilterScript { $_.Data.Reason -eq 'AdminCount' }).Count | Should -Be 4
        $acls.Count | Should -Be @($acls.Id | Sort-Object -Unique).Count
        @($acls | Where-Object -FilterScript { $_.Data.DistinguishedName -like 'CN=krbtgt,*' }).Count | Should -Be 1
    }

    It 'refuse de remplacer l''instantané sans -Force' {
        { Invoke-ADSFCollection -Collector 'Domain' } | Should -Throw -ErrorId 'ADSF.COL.003*'
    }
}

Describe 'Invoke-ADSFCollection - remplacement, simulation et échecs' {
    BeforeAll {
        $script:CoreDirectory = Get-ADSFTestDirectoryData
        $script:Objects = New-TestDirectory
        $script:Requests = [System.Collections.Generic.List[object]]::new()
        Register-CollectMock
    }

    AfterEach {
        Close-TestMission
    }

    It 'n''écrit rien avec -WhatIf' {
        $context = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'whatif')
        Invoke-ADSFCollection -WhatIf | Should -BeNullOrEmpty
        Test-Path -LiteralPath (Join-Path -Path $context.OutputPath -ChildPath 'snapshot.ndjson') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path -Path $context.OutputPath -ChildPath 'snapshot.json') | Should -BeFalse
    }

    It 'limite la collecte aux collecteurs demandés et remplace l''instantané avec -Force' {
        $null = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'force')
        $first = Invoke-ADSFCollection -Collector 'Domain'
        $first.LineCount | Should -Be 3
        @($first.Collectors | Where-Object -FilterScript { $_.Status -eq 'Skipped' }).Count | Should -Be 12
        $second = Invoke-ADSFCollection -Collector 'Groups' -Force
        $second.SnapshotId | Should -Not -Be $first.SnapshotId
        @(Get-ADSFSnapshot).Type | Sort-Object -Unique | Should -Be @('Group')
        (Get-ADSFSnapshot -Manifest).SnapshotId | Should -Be $second.SnapshotId
    }

    It 'poursuit après l''échec d''un collecteur et marque l''instantané Partial' {
        Mock -ModuleName 'ADSF.Collect' -CommandName 'Get-ADSFCollectDomainController' -MockWith { throw 'Accès refusé (simulation).' }
        $context = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'partial')
        $snapshot = Invoke-ADSFCollection -ErrorVariable collectErrors -ErrorAction SilentlyContinue
        $snapshot.Status | Should -Be 'Partial'
        $failed = @($snapshot.Collectors | Where-Object -FilterScript { $_.Status -eq 'Failed' })
        $failed.Name | Should -Be 'DomainControllers'
        $failed.Code | Should -Be 'ADSF.COL.002'
        @($collectErrors | Where-Object -FilterScript { $_ -is [System.Management.Automation.ErrorRecord] -and $_.FullyQualifiedErrorId -like 'ADSF.COL.002*' }).Count | Should -Be 1
        $snapshot.RecordCounts['User'] | Should -Be 4
        (Test-ADSFSnapshotIntegrity -LogPath $context.LogPath).Status | Should -Be 'Pass'
        @(Get-ADSFLog -Path $context.LogPath -Level Error -Action 'Collect.Collector').Count | Should -Be 1
    }

    It 'arrête la collecte si le RootDSE est illisible (ADSF.COL.001)' {
        Mock -ModuleName 'ADSF.Collect' -CommandName 'Get-ADSFCollectRootDse' -MockWith { throw 'Serveur injoignable (simulation).' }
        $context = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'rootdse')
        { Invoke-ADSFCollection } | Should -Throw -ErrorId 'ADSF.COL.001*'
        Test-Path -LiteralPath (Join-Path -Path $context.OutputPath -ChildPath 'snapshot.json') | Should -BeFalse
    }
}

Describe 'Invoke-ADSFCollection - périmètre limité à des OU' {
    BeforeAll {
        $script:CoreDirectory = Get-ADSFTestDirectoryData
        $script:Objects = New-TestDirectory
        $script:Requests = [System.Collections.Generic.List[object]]::new()
        Register-CollectMock
        $null = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'scope') -ScopeOUs @(('OU=Paris,{0}' -f $script:DomainDn))
        $script:Snapshot = Invoke-ADSFCollection
    }

    AfterAll {
        Close-TestMission
    }

    It 'consigne le périmètre dans le manifeste' {
        @($script:Snapshot.ScopeOUs) | Should -Be @(('OU=Paris,{0}' -f $script:DomainDn))
    }

    It 'garde les OU du périmètre et l''OU des contrôleurs de domaine' {
        $units = @(Get-ADSFSnapshot -Type 'OrganizationalUnit' | ForEach-Object -Process { $_.Data.Name } | Sort-Object)
        $units | Should -Be @('Domain Controllers', 'Paris', 'Postes')
        @(Get-ADSFSnapshot -Type 'OrganizationalUnit' | Where-Object -FilterScript { $_.Data.Name -eq 'Paris' })[0].Data.BlockInheritance | Should -BeTrue
    }

    It 'garde les comptes du périmètre et les identités bien connues' {
        $users = @(Get-ADSFSnapshot -Type 'User' | ForEach-Object -Process { $_.Data.SamAccountName } | Sort-Object)
        $users | Should -Be @('admin.local', 'krbtgt', 'svc-sql')
        $groups = @(Get-ADSFSnapshot -Type 'Group' | ForEach-Object -Process { $_.Data.SamAccountName } | Sort-Object)
        $groups | Should -Be @('GG-Paris', 'grp-512', 'grp-544')
        $computers = @(Get-ADSFSnapshot -Type 'Computer' | ForEach-Object -Process { $_.Data.SamAccountName })
        $computers | Should -Be @('PC042$')
    }
}

Describe 'Test-ADSFSnapshotIntegrity et Get-ADSFSnapshot - altérations' {
    BeforeAll {
        $script:CoreDirectory = Get-ADSFTestDirectoryData
        $script:Objects = New-TestDirectory
        $script:Requests = [System.Collections.Generic.List[object]]::new()
        Register-CollectMock
    }

    BeforeEach {
        $script:Context = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N')))
        $script:Snapshot = Invoke-ADSFCollection -Collector 'Domain', 'Groups'
        $script:Lines = [System.IO.File]::ReadAllLines($script:Snapshot.Path, $script:Utf8NoBom)
    }

    AfterEach {
        Close-TestMission
    }

    It 'détecte une ligne modifiée et refuse la lecture' {
        $script:Lines[0] = $script:Lines[0].Replace('"MachineAccountQuota":10', '"MachineAccountQuota":0')
        [System.IO.File]::WriteAllLines($script:Snapshot.Path, $script:Lines, $script:Utf8NoBom)
        $result = Test-ADSFSnapshotIntegrity
        $result.Status | Should -Be 'Fail'
        @($result.Errors.Path) | Should -Contain 'Sha256'
        { Get-ADSFSnapshot } | Should -Throw -ErrorId 'ADSF.COL.005*'
        @(Get-ADSFSnapshot -SkipIntegrityCheck -Type 'Domain')[0].Data.MachineAccountQuota | Should -Be 0
    }

    It 'détecte une ligne supprimée' {
        [System.IO.File]::WriteAllLines($script:Snapshot.Path, @($script:Lines | Select-Object -Skip 1), $script:Utf8NoBom)
        $result = Test-ADSFSnapshotIntegrity
        @($result.Errors.Path) | Should -Contain 'LineCount'
        @($result.Errors.Path) | Should -Contain 'RecordCounts.Domain'
    }

    It 'détecte une ligne illisible' {
        $script:Lines[1] = '{"pas un enregistrement"'
        [System.IO.File]::WriteAllLines($script:Snapshot.Path, $script:Lines, $script:Utf8NoBom)
        @((Test-ADSFSnapshotIntegrity).Errors.Path) | Should -Contain 'Line[2]'
    }

    It 'détecte, grâce au journal, un manifeste réécrit avec les données' {
        $script:Lines[0] = $script:Lines[0].Replace('"MachineAccountQuota":10', '"MachineAccountQuota":0')
        [System.IO.File]::WriteAllLines($script:Snapshot.Path, $script:Lines, $script:Utf8NoBom)
        $manifest = [System.IO.File]::ReadAllText($script:Snapshot.ManifestPath, $script:Utf8NoBom) | ConvertFrom-Json
        $manifest.Sha256 = (Get-FileHash -LiteralPath $script:Snapshot.Path -Algorithm SHA256).Hash.ToLowerInvariant()
        [System.IO.File]::WriteAllText($script:Snapshot.ManifestPath, (ConvertTo-Json -InputObject $manifest -Depth 8), $script:Utf8NoBom)
        (Test-ADSFSnapshotIntegrity).Status | Should -Be 'Pass'
        $result = Test-ADSFSnapshotIntegrity -LogPath $script:Context.LogPath
        $result.Status | Should -Be 'Fail'
        @($result.Errors.Path) | Should -Contain 'Log'
    }

    It 'signale un instantané absent (ADSF.COL.004) et un manifeste illisible (ADSF.COL.006)' {
        { Test-ADSFSnapshotIntegrity -Path (Join-Path -Path $TestDrive -ChildPath 'absent.json') } | Should -Throw -ErrorId 'ADSF.COL.004*'
        [System.IO.File]::WriteAllText($script:Snapshot.ManifestPath, '{ "FormatVersion": "1.0" }', $script:Utf8NoBom)
        { Get-ADSFSnapshot } | Should -Throw -ErrorId 'ADSF.COL.006*'
    }

    It 'accepte le dossier, le manifeste ou le fichier de données comme chemin' {
        (Test-ADSFSnapshotIntegrity -Path $script:Context.OutputPath).Status | Should -Be 'Pass'
        (Test-ADSFSnapshotIntegrity -Path $script:Snapshot.ManifestPath).Status | Should -Be 'Pass'
        (Test-ADSFSnapshotIntegrity -Path $script:Snapshot.Path).Status | Should -Be 'Pass'
        @(Get-ADSFSnapshot -Path $script:Snapshot.Path -Type 'Group').Count | Should -Be 4
        @(Get-ADSFSnapshot -Path $script:Snapshot.Path -Type 'Group')[0].PSObject.TypeNames[0] | Should -Be 'ADSF.SnapshotRecord'
    }
}

Describe 'Fonctions internes de conversion' {
    It 'convertit un SID binaire sans API Windows' {
        InModuleScope -ModuleName 'ADSF.Collect' -ScriptBlock {
            $bytes = [byte[]]@(1, 5, 0, 0, 0, 0, 0, 5, 21, 0, 0, 0, 0x5C, 0xB2, 0xDD, 0x3B, 0x83, 0x2E, 0x2D, 0x46, 0x02, 0xA3, 0x8E, 0x28, 0xF4, 0x01, 0, 0)
            ConvertFrom-ADSFSidBytes -Value $bytes | Should -Be 'S-1-5-21-1004384860-1177366147-680436482-500'
            ConvertFrom-ADSFSidBytes -Value 'S-1-5-32-544' | Should -Be 'S-1-5-32-544'
            ConvertFrom-ADSFSidBytes -Value ([byte[]]@(1, 2)) | Should -BeNullOrEmpty
        }
    }

    It 'traite les dates FILETIME « jamais » et « n''expire jamais »' {
        InModuleScope -ModuleName 'ADSF.Collect' -ScriptBlock {
            ConvertFrom-ADSFFileTime -Value 0 | Should -BeNullOrEmpty
            ConvertFrom-ADSFFileTime -Value ([long]::MaxValue) | Should -BeNullOrEmpty
            ConvertFrom-ADSFFileTime -Value ([datetime]::new(2026, 3, 1, 12, 0, 0, [System.DateTimeKind]::Utc).ToFileTimeUtc()) | Should -Be '2026-03-01T12:00:00.000Z'
        }
    }

    It 'convertit les durées, « jamais » compris' {
        InModuleScope -ModuleName 'ADSF.Collect' -ScriptBlock {
            ConvertFrom-ADSFInterval -Value ([long]::MinValue) | Should -BeNullOrEmpty
            ConvertFrom-ADSFInterval -Value ([long]-18000000000) | Should -Be 30
            ConvertFrom-ADSFInterval -Value ([timespan]::FromHours(2)) | Should -Be 120
        }
    }

    It 'renvoie un tableau vide pour un gPLink vide' {
        InModuleScope -ModuleName 'ADSF.Collect' -ScriptBlock {
            @(ConvertFrom-ADSFGpLink -GpLink '').Count | Should -Be 0
            @(ConvertFrom-ADSFGpLink -GpLink ' ').Count | Should -Be 0
        }
    }

    It 'obtient les identifiants de la session sans les exposer dans le contexte' {
        $script:CoreDirectory = Get-ADSFTestDirectoryData
        Register-CollectMock
        $context = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'credential')
        try {
            @($context.PSObject.Properties.Name) | Should -Not -Contain 'Credential'
            $parameters = InModuleScope -ModuleName 'ADSF.Collect' -ScriptBlock { Get-ADSFCollectDirectoryParameter -Server 'dc01.corp.exemple.fr' }
            $parameters['Server'] | Should -Be 'dc01.corp.exemple.fr'
            $parameters['Credential'].UserName | Should -Be 'CORP\audit'
            $parameters['ErrorAction'] | Should -Be 'Stop'
        }
        finally {
            Close-TestMission
        }
    }
}
