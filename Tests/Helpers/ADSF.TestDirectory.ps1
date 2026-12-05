#Requires -Version 5.1
# Annuaire et SYSVOL simulés, partagés par les tests de Discovery et d'Inventory.
# À charger par dot-sourcing dans un BeforeAll : les fonctions sont définies dans la portée du
# fichier de test. La recherche LDAP simulée applique la base, l'étendue et un sous-ensemble des
# filtres LDAP (&, |, !, égalité, présence) à un petit annuaire en mémoire.

$script:DomainDn = 'DC=corp,DC=exemple,DC=fr'
$script:DomainSid = 'S-1-5-21-1004336348-1177238915-682003330'
$script:ConfigNc = 'CN=Configuration,DC=corp,DC=exemple,DC=fr'
$script:SchemaNc = 'CN=Schema,CN=Configuration,DC=corp,DC=exemple,DC=fr'
$script:SysvolRoot = '\\corp.exemple.fr\SYSVOL\corp.exemple.fr\Policies'
$script:Utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
# GUID du schéma et des droits étendus de l'annuaire simulé. La collecte les lit dans le schéma
# simulé : les tests ne dépendent pas de leur valeur. adsfTestConfidential est un attribut
# confidentiel fictif.
$script:SchemaGuid = @{
    'member'                                   = [guid]'bf9679c0-0de6-11d0-a285-00aa003049e2'
    'servicePrincipalName'                     = [guid]'f3a64788-5306-11d1-a9c5-0000f80367c1'
    'scriptPath'                               = [guid]'bf9679a8-0de6-11d0-a285-00aa003049e2'
    'gPLink'                                   = [guid]'f30e3bbe-9ff0-11d1-b603-0000f80367c1'
    'gPCFileSysPath'                           = [guid]'f30e3bc1-9ff0-11d1-b603-0000f80367c1'
    'msDS-KeyCredentialLink'                   = [guid]'5b47d60f-6090-40b2-9f37-2a4de88f3063'
    'msDS-AllowedToActOnBehalfOfOtherIdentity' = [guid]'3f78c3e5-f79a-46bd-a0b8-9d18116ddc79'
    'msLAPS-PasswordExpirationTime'            = [guid]'f2a6ba4b-5ab6-4b4b-9a0a-6c6f2f6f1001'
    'msDS-GroupMSAMembership'                  = [guid]'888eedd6-ce04-df40-b462-b8a50e41ba38'
    'adsfTestConfidential'                     = [guid]'0a5f0000-0000-4000-8000-000000000001'
    'user'                                     = [guid]'bf967aba-0de6-11d0-a285-00aa003049e2'
    'computer'                                 = [guid]'bf967a86-0de6-11d0-a285-00aa003049e2'
    'group'                                    = [guid]'bf967a9c-0de6-11d0-a285-00aa003049e2'
    'organizationalUnit'                       = [guid]'bf967aa5-0de6-11d0-a285-00aa003049e2'
    'container'                                = [guid]'bf967a8b-0de6-11d0-a285-00aa003049e2'
    'groupPolicyContainer'                     = [guid]'f30e3bc2-9ff0-11d1-b603-0000f80367c1'
    'domainDNS'                                = [guid]'19195a5b-6da0-11d0-afd3-00c04fd930c9'
    'msDS-GroupManagedServiceAccount'          = [guid]'7b8b558a-93a5-4af7-adca-c017e67f1057'
    'User-Force-Change-Password'               = [guid]'00299570-246d-11d0-a768-00aa006e0529'
    'DS-Replication-Get-Changes'               = [guid]'1131f6aa-9c07-11d1-f79f-00c04fc2dcd2'
    'DS-Replication-Get-Changes-All'           = [guid]'1131f6ad-9c07-11d1-f79f-00c04fc2dcd2'
    'Self-Membership'                          = [guid]'bf9679c0-0de6-11d0-a285-00aa003049e2'
}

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
    # Règle de correspondance « ET bit à bit » (attribut:1.2.840.113556.1.4.803:=valeur).
    $bitwise = $false
    if ($attribute -match '^(?<name>[^:]+):1\.2\.840\.113556\.1\.4\.803:$') {
        $attribute = $Matches['name']
        $bitwise = $true
    }
    $present = $null
    foreach ($key in $Object.Attributes.Keys) {
        if ($key -ieq $attribute) { $present = $Object.Attributes[$key] }
    }
    # name et cn sont des attributs dans l'annuaire réel : l'objet simulé les porte dans Name.
    if ($null -eq $present -and ($attribute -ieq 'name' -or $attribute -ieq 'cn')) { $present = $Object.Name }
    if ($null -eq $present) { return $false }
    if ($value -eq '*') { return $true }
    foreach ($item in @($present)) {
        if ($bitwise) {
            if (([long]$item -band [long]$value) -eq [long]$value) { return $true }
            continue
        }
        if ($value.Contains('*')) {
            if ([string]$item -like $value) { return $true }
            continue
        }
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
                nTSecurityDescriptor = (New-TestSecurityDescriptor -Sddl ('O:BAG:BAD:(A;;RP;;;AU)(OA;;CR;1131f6aa-9c07-11d1-f79f-00c04fc2dcd2;;{0}-1106)(OA;;CR;1131f6ad-9c07-11d1-f79f-00c04fc2dcd2;;{0}-1106)(OA;;CR;1131f6ad-9c07-11d1-f79f-00c04fc2dcd2;;{0}-1501)(OA;;CR;1131f6aa-9c07-11d1-f79f-00c04fc2dcd2;;{0}-1501)' -f $sid))
            }))
    $objects.Add((New-TestObject -Dn ('CN=System,{0}' -f $script:DomainDn) -Class 'top', 'container'))
    $objects.Add((New-TestObject -Dn ('CN=AdminSDHolder,CN=System,{0}' -f $script:DomainDn) -Class 'top', 'container' -Attributes @{
                nTSecurityDescriptor = (New-TestSecurityDescriptor -Sddl ('O:DAG:DAD:P(A;;GA;;;DA)(A;;GA;;;SY)(A;;GA;;;{0}-1401)' -f $sid))
            }))
    $objects.Add((New-TestObject -Dn ('CN=Computers,{0}' -f $script:DomainDn) -Class 'top', 'container'))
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
                objectSid = ('{0}-500' -f $sid); sAMAccountName = 'admin.local'; memberOf = @(('CN=Admins,CN=Users,{0}' -f $script:DomainDn)); userAccountControl = 0x10200; adminCount = 1; primaryGroupID = 513
                pwdLastSet = $pwdLastSet; lastLogonTimestamp = [long]0; accountExpires = [long]::MaxValue; whenCreated = $created
            }))
    $objects.Add((New-TestObject -Dn ('CN=krbtgt,CN=Users,{0}' -f $script:DomainDn) -Class $user -Category 'person' -Attributes @{
                objectSid = ('{0}-502' -f $sid); sAMAccountName = 'krbtgt'; userAccountControl = 0x202; adminCount = 1; primaryGroupID = 513
                servicePrincipalName = @('kadmin/changepw'); pwdLastSet = $pwdLastSet; whenCreated = $created
            }))
    $objects.Add((New-TestObject -Dn ('CN=svc-sql,OU=Paris,{0}' -f $script:DomainDn) -Class $user -Category 'person' -Attributes @{
                objectSid = ('{0}-1105' -f $sid); sAMAccountName = 'svc-sql'; memberOf = @(('CN=Admins,CN=Users,{0}' -f $script:DomainDn)); userPrincipalName = 'svc-sql@corp.exemple.fr'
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
                nTSecurityDescriptor = (New-TestSecurityDescriptor -Sddl ('O:{0}-1106G:DAD:(A;;GA;;;DA)(A;;GR;;;AU)' -f $sid))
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

    $objects.Add((New-TestObject -Dn ('CN=MSOL_0a1b2c3d4e5f,CN=Users,{0}' -f $script:DomainDn) -Class $user -Category 'person' -Attributes @{
                objectSid = ('{0}-1501' -f $sid); sAMAccountName = 'MSOL_0a1b2c3d4e5f'; userAccountControl = 0x10200; primaryGroupID = 513
                description = 'Account created by Microsoft Azure Active Directory Connect with installation identifier 0a1b2c3d running on computer SRV-SYNC configured to synchronize to tenant exemple.onmicrosoft.com.'
                pwdLastSet = $pwdLastSet; whenCreated = $created
            }))
    $objects.Add((New-TestObject -Dn ('CN=SRV-SYNC,OU=Lyon,{0}' -f $script:DomainDn) -Class $computer -Category 'computer' -Attributes @{
                objectSid = ('{0}-1502' -f $sid); sAMAccountName = 'SRV-SYNC$'; dNSHostName = 'srv-sync.corp.exemple.fr'; userAccountControl = 0x1000; primaryGroupID = 515
                operatingSystem = 'Windows Server 2022 Standard'; whenCreated = $created
                nTSecurityDescriptor = (New-TestSecurityDescriptor -Sddl ('O:DAG:DAD:(A;;GA;;;DA)(A;;GR;;;AU)(OA;;WP;3f78c3e5-f79a-46bd-a0b8-9d18116ddc79;;{0}-1401)' -f $sid))
            }))
    $objects.Add((New-TestObject -Dn ('CN=AZUREADSSOACC,CN=Computers,{0}' -f $script:DomainDn) -Class $computer -Category 'computer' -Attributes @{
                objectSid = ('{0}-1503' -f $sid); sAMAccountName = 'AZUREADSSOACC$'; userAccountControl = 0x1000; primaryGroupID = 515
                pwdLastSet = [datetime]::new(2024, 3, 1, 0, 0, 0, [System.DateTimeKind]::Utc).ToFileTimeUtc(); whenCreated = $created
            }))

    $groupClass = @('top', 'group')
    $objects.Add((New-TestObject -Dn ('CN=Admins,CN=Users,{0}' -f $script:DomainDn) -Class $groupClass -Category 'group' -Attributes @{
                objectSid = ('{0}-512' -f $sid); sAMAccountName = 'grp-512'; groupType = -2147483646; adminCount = 1
                nTSecurityDescriptor = (New-TestSecurityDescriptor -Sddl ('O:DAG:DAD:P(A;;GA;;;DA)(A;;GA;;;SY)(A;;GA;;;{0}-1402)' -f $sid))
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
        $objects.Add((New-TestObject -Dn ('CN={0},{1}' -f $attribute, $script:SchemaNc) -Class 'top', 'attributeSchema' -Attributes @{ lDAPDisplayName = $attribute; schemaIDGUID = $script:SchemaGuid[$attribute].ToByteArray() }))
    }
    foreach ($attribute in @('member', 'servicePrincipalName', 'scriptPath', 'gPLink', 'gPCFileSysPath')) {
        $objects.Add((New-TestObject -Dn ('CN={0},{1}' -f $attribute, $script:SchemaNc) -Class 'top', 'attributeSchema' -Attributes @{ lDAPDisplayName = $attribute; schemaIDGUID = $script:SchemaGuid[$attribute].ToByteArray() }))
    }
    $objects.Add((New-TestObject -Dn ('CN=Mot-De-Passe-Confidentiel,{0}' -f $script:SchemaNc) -Class 'top', 'attributeSchema' -Attributes @{ lDAPDisplayName = 'adsfTestConfidential'; schemaIDGUID = $script:SchemaGuid['adsfTestConfidential'].ToByteArray(); searchFlags = 0x88 }))
    foreach ($class in @('user', 'computer', 'group', 'organizationalUnit', 'container', 'groupPolicyContainer', 'domainDNS', 'msDS-GroupManagedServiceAccount')) {
        $objects.Add((New-TestObject -Dn ('CN={0},{1}' -f $class, $script:SchemaNc) -Class 'top', 'classSchema' -Attributes @{
                    lDAPDisplayName = $class; schemaIDGUID = $script:SchemaGuid[$class].ToByteArray()
                    defaultSecurityDescriptor = 'D:(A;;RPWPCRCCDCLCLORCWOWDSDDTSW;;;DA)(A;;RPLCLORC;;;AU)(OA;;CR;ab721a53-1e2f-11d0-9819-00aa0040529b;;PS)'
                }))
    }
    $rights = 'CN=Extended-Rights,{0}' -f $script:ConfigNc
    $objects.Add((New-TestObject -Dn $rights -Class 'top', 'container'))
    foreach ($right in @('User-Force-Change-Password', 'DS-Replication-Get-Changes', 'DS-Replication-Get-Changes-All', 'Self-Membership')) {
        $objects.Add((New-TestObject -Dn ('CN={0},{1}' -f $right, $rights) -Class 'top', 'controlAccessRight' -Attributes @{ rightsGuid = $script:SchemaGuid[$right].ToString() }))
    }
    $pki = 'CN=Enrollment Services,CN=Public Key Services,CN=Services,{0}' -f $script:ConfigNc
    $objects.Add((New-TestObject -Dn $pki -Class 'top', 'container'))
    $objects.Add((New-TestObject -Dn ('CN=CORP-CA,{0}' -f $pki) -Class 'top', 'pKIEnrollmentService' -Attributes @{ dNSHostName = 'pki01.corp.exemple.fr' }))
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


function script:New-TestSysvol {
    $files = @{}
    $directories = [System.Collections.Generic.List[string]]::new()
    $unicode = {
        param([string]$Text)
        return , ([byte[]]@(0xFF, 0xFE) + [System.Text.Encoding]::Unicode.GetBytes($Text))
    }
    $default = '{0}\{{31B2F340-016D-11D2-945F-00C04FB984F9}}' -f $script:SysvolRoot
    $dc = '{0}\{{6AC1786C-016F-11D2-945F-00C04FB984F9}}' -f $script:SysvolRoot
    $orphan = '{0}\{{0BADC0DE-0000-4000-8000-000000000001}}' -f $script:SysvolRoot
    foreach ($directory in @($default, $dc, $orphan, ('{0}\PolicyDefinitions' -f $script:SysvolRoot))) {
        $directories.Add($directory)
    }
    $files[('{0}\GPT.INI' -f $default)] = [System.Text.Encoding]::ASCII.GetBytes("[General]`r`nVersion=196613`r`ndisplayName=New Group Policy Object`r`n")
    $files[('{0}\Machine\Microsoft\Windows NT\SecEdit\GptTmpl.inf' -f $default)] = & $unicode ("[Unicode]`r`nUnicode=yes`r`n[System Access]`r`nMinimumPasswordLength = 7`r`nPasswordComplexity = 1`r`n[Privilege Rights]`r`nSeDebugPrivilege = *S-1-5-32-544`r`nSeBackupPrivilege = *S-1-5-32-544,*S-1-5-32-551`r`n[Version]`r`nsignature=`"`$CHICAGO`$`"`r`n")
    $files[('{0}\GPT.INI' -f $dc)] = [System.Text.Encoding]::ASCII.GetBytes("[General]`r`nVersion=2`r`n")
    $files[('{0}\Machine\Preferences\Groups\Groups.xml' -f $dc)] = [System.Text.Encoding]::UTF8.GetBytes('<?xml version="1.0"?><Groups><User name="adm-local"><Properties action="U" userName="adm-local" cpassword="j1Uyj3Vx8TY9LtLZil2uAuZkFQA/4latT76ZwgdHdhw"/></User></Groups>')
    $files[('{0}\Machine\Scripts\scripts.ini' -f $dc)] = & $unicode ("[Startup]`r`n0CmdLine=\\srv01\scripts\inventaire.cmd`r`n0Parameters=/motdepasse:Secret123`r`n")
    $files[('{0}\Machine\Applications\setup.aas' -f $dc)] = [byte[]]@(1, 2, 3)
    $files[('{0}\GPT.INI' -f $orphan)] = [System.Text.Encoding]::ASCII.GetBytes("[General]`r`nVersion=0`r`n")
    return [pscustomobject]@{ Files = $files; Directories = $directories.ToArray() }
}

function script:Register-DirectoryMock {
    Mock -ModuleName 'ADSF.Core' -CommandName 'Find-ADSFDomainController' -MockWith { $script:CoreDirectory.DomainController }
    Mock -ModuleName 'ADSF.Core' -CommandName 'Get-ADSFDirectoryDomain' -MockWith { $script:CoreDirectory.Domain }
    Mock -ModuleName 'ADSF.Core' -CommandName 'Get-ADSFDirectoryForest' -MockWith { $script:CoreDirectory.Forest }
    Mock -ModuleName 'ADSF.Core' -CommandName 'Get-ADSFDirectoryAccount' -MockWith { $script:CoreDirectory.Account }
    Mock -ModuleName 'ADSF.Core' -CommandName 'Find-ADSFDirectoryObjectBySid' -MockWith { $null }
    Mock -ModuleName 'ADSF.Core' -CommandName 'Get-ADSFComputerSystemInfo' -MockWith { $null }

    Mock -ModuleName 'ADSF.Discovery' -CommandName 'Assert-ADSFDiscoveryDirectoryModule' -MockWith { }
    Mock -ModuleName 'ADSF.Discovery' -CommandName 'Get-ADSFDiscoveryRootDse' -MockWith {
        [pscustomobject]@{
            defaultNamingContext       = $script:DomainDn
            configurationNamingContext = $script:ConfigNc
            schemaNamingContext        = $script:SchemaNc
            domainFunctionality        = 7
            forestFunctionality        = 7
        }
    }
    Mock -ModuleName 'ADSF.Discovery' -CommandName 'Get-ADSFDiscoveryDomain' -MockWith {
        [pscustomobject]@{
            DNSRoot = 'corp.exemple.fr'; NetBIOSName = 'CORP'; DomainMode = $script:DomainMode; Forest = 'corp.exemple.fr'; ParentDomain = $null
            ChildDomains = @(); PDCEmulator = 'dc01.corp.exemple.fr'; RIDMaster = 'dc01.corp.exemple.fr'; InfrastructureMaster = 'dc01.corp.exemple.fr'
            DistinguishedName = $script:DomainDn; DomainControllersContainer = ('OU=Domain Controllers,{0}' -f $script:DomainDn)
        }
    }
    Mock -ModuleName 'ADSF.Discovery' -CommandName 'Get-ADSFDiscoveryForest' -MockWith {
        [pscustomobject]@{
            Name = 'corp.exemple.fr'; RootDomain = 'corp.exemple.fr'; ForestMode = $script:ForestMode; Domains = @('corp.exemple.fr')
            Sites = @('Siege'); GlobalCatalogs = @('dc01.corp.exemple.fr'); SchemaMaster = 'dc01.corp.exemple.fr'
            DomainNamingMaster = 'dc01.corp.exemple.fr'; UPNSuffixes = @(); SPNSuffixes = @()
        }
    }
    Mock -ModuleName 'ADSF.Discovery' -CommandName 'Get-ADSFDiscoveryDomainController' -MockWith {
        foreach ($controller in $script:Controllers) {
            [pscustomobject]@{
                Name = $controller.Name; HostName = $controller.HostName; Site = 'Siege'; OperatingSystem = $controller.OperatingSystem
                OperatingSystemVersion = $controller.Version; IsGlobalCatalog = $true; IsReadOnly = $false; Enabled = $true
                OperationMasterRoles = $controller.Roles; IPv4Address = '10.1.0.10'; IPv6Address = $null
                ComputerObjectDN = ('CN={0},OU=Domain Controllers,{1}' -f $controller.Name, $script:DomainDn)
            }
        }
    }
    Mock -ModuleName 'ADSF.Discovery' -CommandName 'Get-ADSFDiscoveryObject' -MockWith {
        param($SearchBase, $LDAPFilter, $Properties, $SearchScope)
        if ([string]::IsNullOrEmpty($SearchScope)) { $SearchScope = 'Subtree' }
        Search-TestDirectory -SearchBase $SearchBase -LDAPFilter $LDAPFilter -Properties $Properties -SearchScope $SearchScope
    }

    Mock -ModuleName 'ADSF.Inventory' -CommandName 'Get-ADSFInventoryObject' -MockWith {
        param($SearchBase, $LDAPFilter, $Properties, $SearchScope)
        if ([string]::IsNullOrEmpty($SearchScope)) { $SearchScope = 'Subtree' }
        Search-TestDirectory -SearchBase $SearchBase -LDAPFilter $LDAPFilter -Properties $Properties -SearchScope $SearchScope
    }
    Mock -ModuleName 'ADSF.Inventory' -CommandName 'Test-ADSFSysvolPath' -MockWith { $script:SysvolAvailable }
    Mock -ModuleName 'ADSF.Inventory' -CommandName 'Get-ADSFSysvolChildItem' -MockWith {
        param($Path, $Directory, $Recurse)
        $null = $Recurse
        if ($Directory) {
            foreach ($item in $script:Sysvol.Directories) {
                if ($item.Substring(0, $item.LastIndexOf('\')) -eq $Path) {
                    [pscustomobject]@{ Name = $item.Substring($item.LastIndexOf('\') + 1); FullName = $item }
                }
            }
            return
        }
        foreach ($key in @($script:Sysvol.Files.Keys | Sort-Object)) {
            if ($key.StartsWith($Path + '\')) {
                [pscustomobject]@{ Name = $key.Substring($key.LastIndexOf('\') + 1); FullName = $key; Length = $script:Sysvol.Files[$key].Length }
            }
        }
    }
    Mock -ModuleName 'ADSF.Inventory' -CommandName 'Read-ADSFSysvolFile' -MockWith {
        param($Path)
        return , $script:Sysvol.Files[$Path]
    }
}

function script:Reset-TestDirectory {
    $script:CoreDirectory = Get-ADSFTestDirectoryData
    $script:Objects = New-TestDirectory
    $script:Sysvol = New-TestSysvol
    $script:SysvolAvailable = $true
    $script:DomainMode = 'Windows2016Domain'
    $script:ForestMode = 'Windows2016Forest'
    $script:Controllers = @(@{ Name = 'DC01'; HostName = 'dc01.corp.exemple.fr'; OperatingSystem = 'Windows Server 2022 Standard'; Version = '10.0 (20348)'; Roles = @('SchemaMaster', 'DomainNamingMaster', 'PDCEmulator', 'RIDMaster', 'InfrastructureMaster') })
    $script:Requests = [System.Collections.Generic.List[object]]::new()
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
    return (Enter-ADSFMission -Client 'ClientA' -Credential (New-ADSFTestCredential) -SettingsPath $environment.SettingsPath -WarningAction SilentlyContinue)
}
