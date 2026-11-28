# Collecteurs d'ADSF.Collect. Chaque collecteur reçoit l'état de la collecte (contextes de
# nommage, bases de recherche du périmètre, table des SID bien connus, attributs facultatifs
# présents dans le schéma) et renvoie des enregistrements Type / Id / Data.
# Minimisation : aucun attribut de secret (mots de passe, LAPS, gMSA, BitLocker) ni de données
# personnelles hors identification (description, téléphone, adresse) n'est demandé.

function Get-ADSFCollectSearchBase {
    <#
    .SYNOPSIS
        Bases de recherche des objets : le domaine, ou les OU du périmètre de la mission.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    if (@($State.ScopeOUs).Count -gt 0) {
        return @($State.ScopeOUs)
    }
    return @($State.DomainDN)
}

function Get-ADSFCollectScopedObject {
    <#
    .SYNOPSIS
        Objets d'un filtre LDAP dans chaque base du périmètre, sans doublon (objectGUID).
    .DESCRIPTION
        Avec -IncludeWellKnown, les identités bien connues du domaine (groupes privilégiés,
        Administrator, krbtgt) sont ajoutées même hors des OU du périmètre : elles sont
        nécessaires à l'analyse du Tier 0.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State,

        [Parameter(Mandatory)]
        [string]$LDAPFilter,

        [Parameter(Mandatory)]
        [string[]]$Properties,

        [switch]$IncludeWellKnown
    )

    $seen = @{}
    $objects = [System.Collections.Generic.List[object]]::new()
    $searches = [System.Collections.Generic.List[object]]::new()
    foreach ($base in Get-ADSFCollectSearchBase -State $State) {
        $searches.Add(@{ Base = $base; Filter = $LDAPFilter })
    }
    if ($IncludeWellKnown -and @($State.ScopeOUs).Count -gt 0) {
        $sidFilter = (@($State.WellKnown.Keys | Sort-Object | ForEach-Object -Process { '(objectSid={0})' -f $_ }) -join '')
        $searches.Add(@{ Base = $State.DomainDN; Filter = ('(&{0}(|{1}))' -f $LDAPFilter, $sidFilter) })
    }
    foreach ($search in $searches) {
        foreach ($item in Get-ADSFCollectObject -SearchBase $search.Base -LDAPFilter $search.Filter -Properties $Properties -Server $State.Server) {
            $guid = [string](ConvertTo-ADSFSnapshotValue -Value (Get-ADSFRawValue -InputObject $item -Name 'objectGUID'))
            if ([string]::IsNullOrEmpty($guid)) {
                $guid = [string](Get-ADSFRawValue -InputObject $item -Name 'DistinguishedName')
            }
            if ($seen.ContainsKey($guid)) {
                continue
            }
            $seen[$guid] = $true
            $objects.Add($item)
        }
    }
    return $objects.ToArray()
}

function Get-ADSFOptionalAttribute {
    <#
    .SYNOPSIS
        Garde les attributs facultatifs présents dans le schéma de la forêt.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State,

        [Parameter(Mandatory)]
        [string[]]$Name
    )

    return @($Name | Where-Object -FilterScript { $State.SchemaAttributes.ContainsKey($_) })
}

function Get-ADSFOptionalAttributeValue {
    <#
    .SYNOPSIS
        Valeur d'un attribut facultatif : $null si le schéma ne le connaît pas.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State,

        [AllowNull()]
        [object]$InputObject,

        [Parameter(Mandatory)]
        [string]$Name,

        [ValidateSet('Scalar', 'Count', 'Sddl', 'FileTime')]
        [string]$As = 'Scalar'
    )

    if (-not $State.SchemaAttributes.ContainsKey($Name)) {
        return $null
    }
    switch ($As) {
        'Count' { return @(Get-ADSFRawList -InputObject $InputObject -Name $Name).Count }
        'Sddl' { return ConvertTo-ADSFSddl -Value (Get-ADSFRawValue -InputObject $InputObject -Name $Name) }
        'FileTime' { return ConvertFrom-ADSFFileTime -Value (Get-ADSFRawScalar -InputObject $InputObject -Name $Name) }
    }
    return Get-ADSFRawScalar -InputObject $InputObject -Name $Name
}

function Get-ADSFAccountCommonData {
    <#
    .SYNOPSIS
        Données communes aux comptes (utilisateurs, ordinateurs, comptes de service gérés).
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State,

        [Parameter(Mandatory)]
        [object]$InputObject
    )

    $sid = ConvertFrom-ADSFSidBytes -Value (Get-ADSFRawValue -InputObject $InputObject -Name 'objectSid')
    $uac = Get-ADSFRawScalar -InputObject $InputObject -Name 'userAccountControl'
    $encryption = Get-ADSFRawScalar -InputObject $InputObject -Name 'msDS-SupportedEncryptionTypes'
    $enabled = $null
    if ($null -ne $uac) {
        $enabled = (([long]$uac -band 2) -eq 0)
    }
    return [ordered]@{
        SamAccountName           = Get-ADSFRawScalar -InputObject $InputObject -Name 'sAMAccountName'
        DistinguishedName        = [string](Get-ADSFRawValue -InputObject $InputObject -Name 'DistinguishedName')
        Sid                      = $sid
        ObjectGuid               = Get-ADSFRawScalar -InputObject $InputObject -Name 'objectGUID'
        WellKnown                = Get-ADSFWellKnownKey -Sid $sid -Map $State.WellKnown
        Enabled                  = $enabled
        UserAccountControl       = $uac
        UacFlags                 = @(ConvertTo-ADSFFlagList -Value $uac -Flags $script:UacFlags)
        AdminCount               = Get-ADSFRawScalar -InputObject $InputObject -Name 'adminCount'
        PrimaryGroupId           = Get-ADSFRawScalar -InputObject $InputObject -Name 'primaryGroupID'
        ServicePrincipalNames    = @(Get-ADSFRawList -InputObject $InputObject -Name 'servicePrincipalName')
        AllowedToDelegateTo      = @(Get-ADSFRawList -InputObject $InputObject -Name 'msDS-AllowedToDelegateTo')
        SupportedEncryptionTypes = $encryption
        EncryptionTypes          = @(ConvertTo-ADSFFlagList -Value $encryption -Flags $script:EncryptionTypeFlags)
        SidHistory               = @(Get-ADSFRawSidList -InputObject $InputObject -Name 'sIDHistory')
        KeyCredentialCount       = Get-ADSFOptionalAttributeValue -State $State -InputObject $InputObject -Name 'msDS-KeyCredentialLink' -As Count
        LastLogonTimestamp       = ConvertFrom-ADSFFileTime -Value (Get-ADSFRawScalar -InputObject $InputObject -Name 'lastLogonTimestamp')
        PasswordLastSet          = ConvertFrom-ADSFFileTime -Value (Get-ADSFRawScalar -InputObject $InputObject -Name 'pwdLastSet')
        WhenCreated              = Get-ADSFRawScalar -InputObject $InputObject -Name 'whenCreated'
        WhenChanged              = Get-ADSFRawScalar -InputObject $InputObject -Name 'whenChanged'
    }
}

function Get-ADSFForestRecord {
    <#
    .SYNOPSIS
        Collecteur Forest : forêt, schéma, paramètres du service d'annuaire, fonctionnalités facultatives.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $forest = Get-ADSFCollectForest -Server $State.Server
    $schema = @(Get-ADSFCollectObject -SearchBase $State.SchemaNC -SearchScope Base -LDAPFilter '(objectClass=*)' -Properties @('objectVersion') -Server $State.Server) | Select-Object -First 1
    $directoryServiceDn = 'CN=Directory Service,CN=Windows NT,CN=Services,{0}' -f $State.ConfigNC
    $directoryService = @(Get-ADSFCollectObject -SearchBase $directoryServiceDn -SearchScope Base -LDAPFilter '(objectClass=*)' -Properties @('dSHeuristics', 'tombstoneLifetime', 'msDS-DeletedObjectLifetime') -Server $State.Server) | Select-Object -First 1
    $features = [System.Collections.Generic.List[object]]::new()
    foreach ($feature in Get-ADSFCollectObject -SearchBase ('CN=Optional Features,{0}' -f $directoryServiceDn) -SearchScope OneLevel -LDAPFilter '(objectClass=msDS-OptionalFeature)' -Properties @('msDS-OptionalFeatureGUID', 'msDS-EnabledFeatureBL') -Server $State.Server) {
        $enabledIn = @(Get-ADSFRawList -InputObject $feature -Name 'msDS-EnabledFeatureBL')
        $features.Add([ordered]@{
                Name        = [string](Get-ADSFRawValue -InputObject $feature -Name 'Name')
                FeatureGuid = Get-ADSFRawScalar -InputObject $feature -Name 'msDS-OptionalFeatureGUID'
                Enabled     = ($enabledIn.Count -gt 0)
                EnabledIn   = $enabledIn
            })
    }

    $name = [string](Get-ADSFRawScalar -InputObject $forest -Name 'Name')
    New-ADSFSnapshotRecord -Type 'Forest' -Id $name -Data ([ordered]@{
            Name                    = $name
            RootDomain              = Get-ADSFRawScalar -InputObject $forest -Name 'RootDomain'
            ForestMode              = Get-ADSFRawScalar -InputObject $forest -Name 'ForestMode'
            Domains                 = @(Get-ADSFRawList -InputObject $forest -Name 'Domains')
            Sites                   = @(Get-ADSFRawList -InputObject $forest -Name 'Sites')
            GlobalCatalogs          = @(Get-ADSFRawList -InputObject $forest -Name 'GlobalCatalogs')
            SchemaMaster            = Get-ADSFRawScalar -InputObject $forest -Name 'SchemaMaster'
            DomainNamingMaster      = Get-ADSFRawScalar -InputObject $forest -Name 'DomainNamingMaster'
            UpnSuffixes             = @(Get-ADSFRawList -InputObject $forest -Name 'UPNSuffixes')
            SpnSuffixes             = @(Get-ADSFRawList -InputObject $forest -Name 'SPNSuffixes')
            ConfigurationNamingContext = $State.ConfigNC
            SchemaNamingContext     = $State.SchemaNC
            SchemaVersion           = Get-ADSFRawScalar -InputObject $schema -Name 'objectVersion'
            ForestFunctionality     = Get-ADSFRawScalar -InputObject $State.RootDse -Name 'forestFunctionality'
            DSHeuristics            = Get-ADSFRawScalar -InputObject $directoryService -Name 'dSHeuristics'
            TombstoneLifetimeDays   = Get-ADSFRawScalar -InputObject $directoryService -Name 'tombstoneLifetime'
            DeletedObjectLifetimeDays = Get-ADSFRawScalar -InputObject $directoryService -Name 'msDS-DeletedObjectLifetime'
            OptionalFeatures        = $features.ToArray()
            SchemaOptionalAttributes = @($State.SchemaAttributes.Keys | Sort-Object)
        })
}

function Get-ADSFDomainRecord {
    <#
    .SYNOPSIS
        Collecteur Domain : domaine, maîtres d'opérations, politique de mots de passe par défaut, liens de GPO du domaine.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $domain = $State.Domain
    $properties = @('objectGUID', 'ms-DS-MachineAccountQuota', 'minPwdLength', 'pwdHistoryLength', 'pwdProperties', 'maxPwdAge',
        'minPwdAge', 'lockoutThreshold', 'lockoutDuration', 'lockOutObservationWindow', 'gPLink', 'gPOptions', 'whenCreated')
    $head = @(Get-ADSFCollectObject -SearchBase $State.DomainDN -SearchScope Base -LDAPFilter '(objectClass=*)' -Properties $properties -Server $State.Server) | Select-Object -First 1
    $pwdProperties = Get-ADSFRawScalar -InputObject $head -Name 'pwdProperties'
    $maxAge = ConvertFrom-ADSFInterval -Value (Get-ADSFRawValue -InputObject $head -Name 'maxPwdAge')
    $minAge = ConvertFrom-ADSFInterval -Value (Get-ADSFRawValue -InputObject $head -Name 'minPwdAge')
    if ($null -ne $maxAge) { $maxAge = [math]::Round($maxAge / 1440, 2) }
    if ($null -ne $minAge) { $minAge = [math]::Round($minAge / 1440, 2) }
    $gpLink = [string](Get-ADSFRawScalar -InputObject $head -Name 'gPLink')

    New-ADSFSnapshotRecord -Type 'Domain' -Id $State.DomainSid -Data ([ordered]@{
            DnsRoot               = Get-ADSFRawScalar -InputObject $domain -Name 'DNSRoot'
            NetBIOSName           = Get-ADSFRawScalar -InputObject $domain -Name 'NetBIOSName'
            DistinguishedName     = $State.DomainDN
            Sid                   = $State.DomainSid
            ObjectGuid            = Get-ADSFRawScalar -InputObject $head -Name 'objectGUID'
            DomainMode            = Get-ADSFRawScalar -InputObject $domain -Name 'DomainMode'
            DomainFunctionality   = Get-ADSFRawScalar -InputObject $State.RootDse -Name 'domainFunctionality'
            Forest                = Get-ADSFRawScalar -InputObject $domain -Name 'Forest'
            ParentDomain          = Get-ADSFRawScalar -InputObject $domain -Name 'ParentDomain'
            ChildDomains          = @(Get-ADSFRawList -InputObject $domain -Name 'ChildDomains')
            PdcEmulator           = Get-ADSFRawScalar -InputObject $domain -Name 'PDCEmulator'
            RidMaster             = Get-ADSFRawScalar -InputObject $domain -Name 'RIDMaster'
            InfrastructureMaster  = Get-ADSFRawScalar -InputObject $domain -Name 'InfrastructureMaster'
            DomainControllersContainer = $State.DomainControllersContainer
            MachineAccountQuota   = Get-ADSFRawScalar -InputObject $head -Name 'ms-DS-MachineAccountQuota'
            PasswordPolicy        = [ordered]@{
                MinPasswordLength            = Get-ADSFRawScalar -InputObject $head -Name 'minPwdLength'
                PasswordHistoryLength        = Get-ADSFRawScalar -InputObject $head -Name 'pwdHistoryLength'
                ComplexityEnabled            = ($null -ne $pwdProperties -and (([long]$pwdProperties -band 1) -eq 1))
                ReversibleEncryptionEnabled  = ($null -ne $pwdProperties -and (([long]$pwdProperties -band 16) -eq 16))
                MaxPasswordAgeDays           = $maxAge
                MinPasswordAgeDays           = $minAge
                LockoutThreshold             = Get-ADSFRawScalar -InputObject $head -Name 'lockoutThreshold'
                LockoutDurationMinutes       = ConvertFrom-ADSFInterval -Value (Get-ADSFRawValue -InputObject $head -Name 'lockoutDuration')
                LockoutObservationWindowMinutes = ConvertFrom-ADSFInterval -Value (Get-ADSFRawValue -InputObject $head -Name 'lockOutObservationWindow')
            }
            GpLinkCount           = @(ConvertFrom-ADSFGpLink -GpLink $gpLink).Count
            BlockInheritance      = ((Get-ADSFRawScalar -InputObject $head -Name 'gPOptions') -eq 1)
            WhenCreated           = Get-ADSFRawScalar -InputObject $head -Name 'whenCreated'
        })
    New-ADSFGpoLinkRecord -ContainerDistinguishedName $State.DomainDN -ContainerType Domain -GpLink $gpLink
}

function Get-ADSFDomainControllerRecord {
    <#
    .SYNOPSIS
        Collecteur DomainControllers : contrôleurs du domaine (système, site, rôles, catalogue global, RODC).
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    foreach ($controller in Get-ADSFCollectDomainController -Server $State.Server) {
        $hostName = [string](Get-ADSFRawScalar -InputObject $controller -Name 'HostName')
        New-ADSFSnapshotRecord -Type 'DomainController' -Id $hostName -Data ([ordered]@{
                Name                   = Get-ADSFRawScalar -InputObject $controller -Name 'Name'
                HostName               = $hostName
                Site                   = Get-ADSFRawScalar -InputObject $controller -Name 'Site'
                OperatingSystem        = Get-ADSFRawScalar -InputObject $controller -Name 'OperatingSystem'
                OperatingSystemVersion = Get-ADSFRawScalar -InputObject $controller -Name 'OperatingSystemVersion'
                IsGlobalCatalog        = Get-ADSFRawScalar -InputObject $controller -Name 'IsGlobalCatalog'
                IsReadOnly             = Get-ADSFRawScalar -InputObject $controller -Name 'IsReadOnly'
                Enabled                = Get-ADSFRawScalar -InputObject $controller -Name 'Enabled'
                OperationMasterRoles   = @(Get-ADSFRawList -InputObject $controller -Name 'OperationMasterRoles')
                IPv4Address            = Get-ADSFRawScalar -InputObject $controller -Name 'IPv4Address'
                IPv6Address            = Get-ADSFRawScalar -InputObject $controller -Name 'IPv6Address'
                ComputerObjectDN       = Get-ADSFRawScalar -InputObject $controller -Name 'ComputerObjectDN'
            })
    }
}

function Get-ADSFTrustRecord {
    <#
    .SYNOPSIS
        Collecteur Trusts : approbations du domaine (sens, type, filtrage des SID, authentification sélective, chiffrement).
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $properties = @('objectGUID', 'trustPartner', 'flatName', 'trustDirection', 'trustType', 'trustAttributes', 'securityIdentifier',
        'msDS-SupportedEncryptionTypes', 'whenCreated', 'whenChanged')
    foreach ($trust in Get-ADSFCollectObject -SearchBase ('CN=System,{0}' -f $State.DomainDN) -SearchScope OneLevel -LDAPFilter '(objectClass=trustedDomain)' -Properties $properties -Server $State.Server) {
        $direction = Get-ADSFRawScalar -InputObject $trust -Name 'trustDirection'
        $type = Get-ADSFRawScalar -InputObject $trust -Name 'trustType'
        $attributes = Get-ADSFRawScalar -InputObject $trust -Name 'trustAttributes'
        $encryption = Get-ADSFRawScalar -InputObject $trust -Name 'msDS-SupportedEncryptionTypes'
        $directionName = $null
        if ($null -ne $direction -and $script:TrustDirections.ContainsKey([int]$direction)) {
            $directionName = $script:TrustDirections[[int]$direction]
        }
        $typeName = $null
        if ($null -ne $type -and $script:TrustTypes.ContainsKey([int]$type)) {
            $typeName = $script:TrustTypes[[int]$type]
        }
        New-ADSFSnapshotRecord -Type 'Trust' -Id ([string](Get-ADSFRawScalar -InputObject $trust -Name 'objectGUID')) -Data ([ordered]@{
                TrustPartner             = Get-ADSFRawScalar -InputObject $trust -Name 'trustPartner'
                FlatName                 = Get-ADSFRawScalar -InputObject $trust -Name 'flatName'
                DistinguishedName        = [string](Get-ADSFRawValue -InputObject $trust -Name 'DistinguishedName')
                Sid                      = ConvertFrom-ADSFSidBytes -Value (Get-ADSFRawValue -InputObject $trust -Name 'securityIdentifier')
                TrustDirection           = $direction
                Direction                = $directionName
                TrustType                = $type
                Type                     = $typeName
                TrustAttributes          = $attributes
                AttributeFlags           = @(ConvertTo-ADSFFlagList -Value $attributes -Flags $script:TrustAttributeFlags)
                SupportedEncryptionTypes = $encryption
                EncryptionTypes          = @(ConvertTo-ADSFFlagList -Value $encryption -Flags $script:EncryptionTypeFlags)
                WhenCreated              = Get-ADSFRawScalar -InputObject $trust -Name 'whenCreated'
                WhenChanged              = Get-ADSFRawScalar -InputObject $trust -Name 'whenChanged'
            })
    }
}

function Get-ADSFPasswordPolicyRecord {
    <#
    .SYNOPSIS
        Collecteur PasswordPolicies : stratégies de mots de passe affinées (PSO) lisibles par le compte.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $properties = @('objectGUID', 'msDS-PasswordSettingsPrecedence', 'msDS-MinimumPasswordLength', 'msDS-PasswordHistoryLength',
        'msDS-PasswordComplexityEnabled', 'msDS-PasswordReversibleEncryptionEnabled', 'msDS-MaximumPasswordAge', 'msDS-MinimumPasswordAge',
        'msDS-LockoutThreshold', 'msDS-LockoutDuration', 'msDS-LockoutObservationWindow', 'msDS-PSOAppliesTo')
    $container = 'CN=Password Settings Container,CN=System,{0}' -f $State.DomainDN
    foreach ($policy in Get-ADSFCollectObject -SearchBase $container -SearchScope OneLevel -LDAPFilter '(objectClass=msDS-PasswordSettings)' -Properties $properties -Server $State.Server) {
        $maxAge = ConvertFrom-ADSFInterval -Value (Get-ADSFRawValue -InputObject $policy -Name 'msDS-MaximumPasswordAge')
        $minAge = ConvertFrom-ADSFInterval -Value (Get-ADSFRawValue -InputObject $policy -Name 'msDS-MinimumPasswordAge')
        if ($null -ne $maxAge) { $maxAge = [math]::Round($maxAge / 1440, 2) }
        if ($null -ne $minAge) { $minAge = [math]::Round($minAge / 1440, 2) }
        New-ADSFSnapshotRecord -Type 'PasswordPolicy' -Id ([string](Get-ADSFRawScalar -InputObject $policy -Name 'objectGUID')) -Data ([ordered]@{
                Name                            = [string](Get-ADSFRawValue -InputObject $policy -Name 'Name')
                DistinguishedName               = [string](Get-ADSFRawValue -InputObject $policy -Name 'DistinguishedName')
                Precedence                      = Get-ADSFRawScalar -InputObject $policy -Name 'msDS-PasswordSettingsPrecedence'
                MinPasswordLength               = Get-ADSFRawScalar -InputObject $policy -Name 'msDS-MinimumPasswordLength'
                PasswordHistoryLength           = Get-ADSFRawScalar -InputObject $policy -Name 'msDS-PasswordHistoryLength'
                ComplexityEnabled               = Get-ADSFRawScalar -InputObject $policy -Name 'msDS-PasswordComplexityEnabled'
                ReversibleEncryptionEnabled     = Get-ADSFRawScalar -InputObject $policy -Name 'msDS-PasswordReversibleEncryptionEnabled'
                MaxPasswordAgeDays              = $maxAge
                MinPasswordAgeDays              = $minAge
                LockoutThreshold                = Get-ADSFRawScalar -InputObject $policy -Name 'msDS-LockoutThreshold'
                LockoutDurationMinutes          = ConvertFrom-ADSFInterval -Value (Get-ADSFRawValue -InputObject $policy -Name 'msDS-LockoutDuration')
                LockoutObservationWindowMinutes = ConvertFrom-ADSFInterval -Value (Get-ADSFRawValue -InputObject $policy -Name 'msDS-LockoutObservationWindow')
                AppliesTo                       = @(Get-ADSFRawList -InputObject $policy -Name 'msDS-PSOAppliesTo')
            })
    }
}

function Get-ADSFOrganizationalUnitRecord {
    <#
    .SYNOPSIS
        Collecteur OrganizationalUnits : OU du périmètre (et OU des contrôleurs de domaine), avec leurs liens de GPO.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $properties = @('objectGUID', 'gPLink', 'gPOptions', 'whenCreated', 'whenChanged')
    $units = [System.Collections.Generic.List[object]]::new()
    $seen = @{}
    foreach ($unit in Get-ADSFCollectScopedObject -State $State -LDAPFilter '(objectClass=organizationalUnit)' -Properties $properties) {
        $seen[[string](Get-ADSFRawValue -InputObject $unit -Name 'DistinguishedName')] = $true
        $units.Add($unit)
    }
    if (-not [string]::IsNullOrEmpty($State.DomainControllersContainer) -and -not $seen.ContainsKey($State.DomainControllersContainer)) {
        foreach ($unit in Get-ADSFCollectObject -SearchBase $State.DomainControllersContainer -SearchScope Base -LDAPFilter '(objectClass=organizationalUnit)' -Properties $properties -Server $State.Server) {
            $units.Add($unit)
        }
    }
    foreach ($unit in $units) {
        $dn = [string](Get-ADSFRawValue -InputObject $unit -Name 'DistinguishedName')
        $gpLink = [string](Get-ADSFRawScalar -InputObject $unit -Name 'gPLink')
        New-ADSFSnapshotRecord -Type 'OrganizationalUnit' -Id ([string](Get-ADSFRawScalar -InputObject $unit -Name 'objectGUID')) -Data ([ordered]@{
                Name              = [string](Get-ADSFRawValue -InputObject $unit -Name 'Name')
                DistinguishedName = $dn
                ObjectGuid        = Get-ADSFRawScalar -InputObject $unit -Name 'objectGUID'
                GpLinkCount       = @(ConvertFrom-ADSFGpLink -GpLink $gpLink).Count
                BlockInheritance  = ((Get-ADSFRawScalar -InputObject $unit -Name 'gPOptions') -eq 1)
                IsDomainControllersContainer = ($dn -eq $State.DomainControllersContainer)
                WhenCreated       = Get-ADSFRawScalar -InputObject $unit -Name 'whenCreated'
                WhenChanged       = Get-ADSFRawScalar -InputObject $unit -Name 'whenChanged'
            })
        New-ADSFGpoLinkRecord -ContainerDistinguishedName $dn -ContainerType OrganizationalUnit -GpLink $gpLink
    }
}

function Get-ADSFUserRecord {
    <#
    .SYNOPSIS
        Collecteur Users : comptes utilisateurs du périmètre et comptes bien connus (Administrator, krbtgt).
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $properties = @('objectGUID', 'objectSid', 'sAMAccountName', 'userPrincipalName', 'userAccountControl', 'adminCount', 'primaryGroupID',
        'servicePrincipalName', 'msDS-AllowedToDelegateTo', 'msDS-SupportedEncryptionTypes', 'sIDHistory', 'lastLogonTimestamp', 'pwdLastSet',
        'accountExpires', 'whenCreated', 'whenChanged') + @(Get-ADSFOptionalAttribute -State $State -Name @('msDS-KeyCredentialLink'))
    foreach ($user in Get-ADSFCollectScopedObject -State $State -LDAPFilter '(&(objectCategory=person)(objectClass=user))' -Properties $properties -IncludeWellKnown) {
        $data = Get-ADSFAccountCommonData -State $State -InputObject $user
        $data['UserPrincipalName'] = Get-ADSFRawScalar -InputObject $user -Name 'userPrincipalName'
        $data['AccountExpires'] = ConvertFrom-ADSFFileTime -Value (Get-ADSFRawScalar -InputObject $user -Name 'accountExpires')
        New-ADSFSnapshotRecord -Type 'User' -Id ([string]$data.ObjectGuid) -Data $data
    }
}

function Get-ADSFComputerRecord {
    <#
    .SYNOPSIS
        Collecteur Computers : comptes ordinateurs du périmètre (système, délégations, couverture LAPS sans le mot de passe).
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $optional = @(Get-ADSFOptionalAttribute -State $State -Name @('msDS-KeyCredentialLink', 'msDS-AllowedToActOnBehalfOfOtherIdentity', 'ms-Mcs-AdmPwdExpirationTime', 'msLAPS-PasswordExpirationTime'))
    $properties = @('objectGUID', 'objectSid', 'sAMAccountName', 'dNSHostName', 'userAccountControl', 'adminCount', 'primaryGroupID',
        'operatingSystem', 'operatingSystemVersion', 'servicePrincipalName', 'msDS-AllowedToDelegateTo', 'msDS-SupportedEncryptionTypes',
        'sIDHistory', 'lastLogonTimestamp', 'pwdLastSet', 'whenCreated', 'whenChanged') + $optional
    foreach ($computer in Get-ADSFCollectScopedObject -State $State -LDAPFilter '(objectCategory=computer)' -Properties $properties) {
        $data = Get-ADSFAccountCommonData -State $State -InputObject $computer
        $data['DnsHostName'] = Get-ADSFRawScalar -InputObject $computer -Name 'dNSHostName'
        $data['OperatingSystem'] = Get-ADSFRawScalar -InputObject $computer -Name 'operatingSystem'
        $data['OperatingSystemVersion'] = Get-ADSFRawScalar -InputObject $computer -Name 'operatingSystemVersion'
        $data['AllowedToActOnBehalfSddl'] = Get-ADSFOptionalAttributeValue -State $State -InputObject $computer -Name 'msDS-AllowedToActOnBehalfOfOtherIdentity' -As Sddl
        $data['LegacyLapsExpiration'] = Get-ADSFOptionalAttributeValue -State $State -InputObject $computer -Name 'ms-Mcs-AdmPwdExpirationTime' -As FileTime
        $data['WindowsLapsExpiration'] = Get-ADSFOptionalAttributeValue -State $State -InputObject $computer -Name 'msLAPS-PasswordExpirationTime' -As FileTime
        New-ADSFSnapshotRecord -Type 'Computer' -Id ([string]$data.ObjectGuid) -Data $data
    }
}

function Get-ADSFGroupRecord {
    <#
    .SYNOPSIS
        Collecteur Groups : groupes du périmètre et groupes privilégiés bien connus, avec leurs membres directs.
    .DESCRIPTION
        Les membres sont les DN de l'attribut member (appartenance directe). Les membres par
        groupe principal (primaryGroupID) sont portés par les comptes ; l'appartenance
        récursive est calculée à l'analyse.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $properties = @('objectGUID', 'objectSid', 'sAMAccountName', 'groupType', 'adminCount', 'member', 'managedBy', 'sIDHistory', 'whenCreated', 'whenChanged')
    foreach ($group in Get-ADSFCollectScopedObject -State $State -LDAPFilter '(objectClass=group)' -Properties $properties -IncludeWellKnown) {
        $sid = ConvertFrom-ADSFSidBytes -Value (Get-ADSFRawValue -InputObject $group -Name 'objectSid')
        $groupType = Get-ADSFRawScalar -InputObject $group -Name 'groupType'
        $scope = $null
        $category = $null
        if ($null -ne $groupType) {
            $value = [long]$groupType
            if (($value -band 2) -eq 2) { $scope = 'Global' }
            elseif (($value -band 4) -eq 4) { $scope = 'DomainLocal' }
            elseif (($value -band 8) -eq 8) { $scope = 'Universal' }
            if (($value -band 0x80000000L) -ne 0) { $category = 'Security' } else { $category = 'Distribution' }
        }
        $members = @(Get-ADSFRawList -InputObject $group -Name 'member')
        New-ADSFSnapshotRecord -Type 'Group' -Id ([string](Get-ADSFRawScalar -InputObject $group -Name 'objectGUID')) -Data ([ordered]@{
                SamAccountName    = Get-ADSFRawScalar -InputObject $group -Name 'sAMAccountName'
                DistinguishedName = [string](Get-ADSFRawValue -InputObject $group -Name 'DistinguishedName')
                Sid               = $sid
                ObjectGuid        = Get-ADSFRawScalar -InputObject $group -Name 'objectGUID'
                WellKnown         = Get-ADSFWellKnownKey -Sid $sid -Map $State.WellKnown
                GroupType         = $groupType
                GroupScope        = $scope
                GroupCategory     = $category
                AdminCount        = Get-ADSFRawScalar -InputObject $group -Name 'adminCount'
                ManagedBy         = Get-ADSFRawScalar -InputObject $group -Name 'managedBy'
                MemberCount       = $members.Count
                Members           = $members
                SidHistory        = @(Get-ADSFRawSidList -InputObject $group -Name 'sIDHistory')
                WhenCreated       = Get-ADSFRawScalar -InputObject $group -Name 'whenCreated'
                WhenChanged       = Get-ADSFRawScalar -InputObject $group -Name 'whenChanged'
            })
    }
}

function Get-ADSFServiceAccountRecord {
    <#
    .SYNOPSIS
        Collecteur ServiceAccounts : comptes de service gérés (gMSA, sMSA), sans leur mot de passe.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $optional = @(Get-ADSFOptionalAttribute -State $State -Name @('msDS-KeyCredentialLink', 'msDS-GroupMSAMembership'))
    $properties = @('objectGUID', 'objectSid', 'objectClass', 'sAMAccountName', 'dNSHostName', 'userAccountControl', 'adminCount', 'primaryGroupID',
        'servicePrincipalName', 'msDS-AllowedToDelegateTo', 'msDS-SupportedEncryptionTypes', 'msDS-ManagedPasswordInterval', 'sIDHistory',
        'lastLogonTimestamp', 'pwdLastSet', 'whenCreated', 'whenChanged') + $optional
    $filter = '(|(objectClass=msDS-GroupManagedServiceAccount)(objectClass=msDS-ManagedServiceAccount))'
    foreach ($account in Get-ADSFCollectObject -SearchBase $State.DomainDN -LDAPFilter $filter -Properties $properties -Server $State.Server) {
        $data = Get-ADSFAccountCommonData -State $State -InputObject $account
        $classes = @(Get-ADSFRawList -InputObject $account -Name 'objectClass')
        $kind = 'StandaloneManagedServiceAccount'
        if ($classes -contains 'msDS-GroupManagedServiceAccount') {
            $kind = 'GroupManagedServiceAccount'
        }
        $data['Kind'] = $kind
        $data['DnsHostName'] = Get-ADSFRawScalar -InputObject $account -Name 'dNSHostName'
        $data['ManagedPasswordIntervalDays'] = Get-ADSFRawScalar -InputObject $account -Name 'msDS-ManagedPasswordInterval'
        $data['PasswordReadersSddl'] = Get-ADSFOptionalAttributeValue -State $State -InputObject $account -Name 'msDS-GroupMSAMembership' -As Sddl
        New-ADSFSnapshotRecord -Type 'ServiceAccount' -Id ([string]$data.ObjectGuid) -Data $data
    }
}

function Get-ADSFGroupPolicyRecord {
    <#
    .SYNOPSIS
        Collecteur GroupPolicies : conteneurs des GPO dans l'annuaire (état, versions, extensions, filtre WMI).
    .DESCRIPTION
        Seule la partie annuaire (GPC) est lue. Le contenu SYSVOL (GPT) relève d'un lot ultérieur.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $properties = @('objectGUID', 'displayName', 'gPCFileSysPath', 'flags', 'versionNumber', 'gPCMachineExtensionNames', 'gPCUserExtensionNames',
        'gPCWQLFilter', 'whenCreated', 'whenChanged')
    $container = 'CN=Policies,CN=System,{0}' -f $State.DomainDN
    foreach ($gpo in Get-ADSFCollectObject -SearchBase $container -SearchScope OneLevel -LDAPFilter '(objectClass=groupPolicyContainer)' -Properties $properties -Server $State.Server) {
        $flags = Get-ADSFRawScalar -InputObject $gpo -Name 'flags'
        $version = Get-ADSFRawScalar -InputObject $gpo -Name 'versionNumber'
        $userVersion = $null
        $computerVersion = $null
        if ($null -ne $version) {
            $userVersion = [int](([long]$version -shr 16) -band 0xFFFF)
            $computerVersion = [int]([long]$version -band 0xFFFF)
        }
        $status = $null
        if ($null -ne $flags -and $script:GpoStatuses.ContainsKey([int]$flags)) {
            $status = $script:GpoStatuses[[int]$flags]
        }
        $guid = ([string](Get-ADSFRawValue -InputObject $gpo -Name 'Name')).ToUpperInvariant()
        New-ADSFSnapshotRecord -Type 'GroupPolicy' -Id $guid -Data ([ordered]@{
                Guid                    = $guid
                DisplayName             = Get-ADSFRawScalar -InputObject $gpo -Name 'displayName'
                DistinguishedName       = [string](Get-ADSFRawValue -InputObject $gpo -Name 'DistinguishedName')
                ObjectGuid              = Get-ADSFRawScalar -InputObject $gpo -Name 'objectGUID'
                FileSysPath             = Get-ADSFRawScalar -InputObject $gpo -Name 'gPCFileSysPath'
                Flags                   = $flags
                Status                  = $status
                UserVersion             = $userVersion
                ComputerVersion         = $computerVersion
                MachineExtensionNames   = Get-ADSFRawScalar -InputObject $gpo -Name 'gPCMachineExtensionNames'
                UserExtensionNames      = Get-ADSFRawScalar -InputObject $gpo -Name 'gPCUserExtensionNames'
                WmiFilter               = Get-ADSFRawScalar -InputObject $gpo -Name 'gPCWQLFilter'
                WhenCreated             = Get-ADSFRawScalar -InputObject $gpo -Name 'whenCreated'
                WhenChanged             = Get-ADSFRawScalar -InputObject $gpo -Name 'whenChanged'
            })
    }
}

function Get-ADSFSiteRecord {
    <#
    .SYNOPSIS
        Collecteur Sites : sites et sous-réseaux de la forêt, avec les liens de GPO des sites.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $sitesDn = 'CN=Sites,{0}' -f $State.ConfigNC
    $subnetsBySite = @{}
    foreach ($subnet in Get-ADSFCollectObject -SearchBase ('CN=Subnets,{0}' -f $sitesDn) -SearchScope OneLevel -LDAPFilter '(objectClass=subnet)' -Properties @('siteObject') -Server $State.Server) {
        $site = [string](Get-ADSFRawScalar -InputObject $subnet -Name 'siteObject')
        if (-not $subnetsBySite.ContainsKey($site)) {
            $subnetsBySite[$site] = [System.Collections.Generic.List[string]]::new()
        }
        $subnetsBySite[$site].Add([string](Get-ADSFRawValue -InputObject $subnet -Name 'Name'))
    }
    foreach ($site in Get-ADSFCollectObject -SearchBase $sitesDn -SearchScope OneLevel -LDAPFilter '(objectClass=site)' -Properties @('objectGUID', 'gPLink', 'whenCreated') -Server $State.Server) {
        $dn = [string](Get-ADSFRawValue -InputObject $site -Name 'DistinguishedName')
        $gpLink = [string](Get-ADSFRawScalar -InputObject $site -Name 'gPLink')
        $subnets = @()
        if ($subnetsBySite.ContainsKey($dn)) {
            $subnets = @($subnetsBySite[$dn].ToArray() | Sort-Object)
        }
        New-ADSFSnapshotRecord -Type 'Site' -Id ([string](Get-ADSFRawScalar -InputObject $site -Name 'objectGUID')) -Data ([ordered]@{
                Name              = [string](Get-ADSFRawValue -InputObject $site -Name 'Name')
                DistinguishedName = $dn
                Subnets           = $subnets
                GpLinkCount       = @(ConvertFrom-ADSFGpLink -GpLink $gpLink).Count
                WhenCreated       = Get-ADSFRawScalar -InputObject $site -Name 'whenCreated'
            })
        New-ADSFGpoLinkRecord -ContainerDistinguishedName $dn -ContainerType Site -GpLink $gpLink
    }
}

function Get-ADSFAclRecord {
    <#
    .SYNOPSIS
        Collecteur Acl : descripteurs de sécurité (propriétaire et DACL, en SDDL) des objets sensibles.
    .DESCRIPTION
        Cibles : tête du domaine, AdminSDHolder, contextes Configuration et Schéma, conteneur
        des contrôleurs de domaine, OU du périmètre, conteneurs de GPO, objets protégés
        (adminCount=1) et identités bien connues. La SACL n'est pas lue.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $properties = @('objectGUID', 'nTSecurityDescriptor')
    $searches = [System.Collections.Generic.List[object]]::new()
    $searches.Add(@{ Reason = 'DomainRoot'; Base = $State.DomainDN; Scope = 'Base'; Filter = '(objectClass=*)' })
    $searches.Add(@{ Reason = 'AdminSDHolder'; Base = ('CN=AdminSDHolder,CN=System,{0}' -f $State.DomainDN); Scope = 'Base'; Filter = '(objectClass=*)' })
    $searches.Add(@{ Reason = 'Configuration'; Base = $State.ConfigNC; Scope = 'Base'; Filter = '(objectClass=*)' })
    $searches.Add(@{ Reason = 'Schema'; Base = $State.SchemaNC; Scope = 'Base'; Filter = '(objectClass=*)' })
    if (-not [string]::IsNullOrEmpty($State.DomainControllersContainer)) {
        $searches.Add(@{ Reason = 'DomainControllers'; Base = $State.DomainControllersContainer; Scope = 'Base'; Filter = '(objectClass=*)' })
    }
    foreach ($base in Get-ADSFCollectSearchBase -State $State) {
        $searches.Add(@{ Reason = 'OrganizationalUnit'; Base = $base; Scope = 'Subtree'; Filter = '(objectClass=organizationalUnit)' })
    }
    $searches.Add(@{ Reason = 'GroupPolicy'; Base = ('CN=Policies,CN=System,{0}' -f $State.DomainDN); Scope = 'OneLevel'; Filter = '(objectClass=groupPolicyContainer)' })
    $searches.Add(@{ Reason = 'AdminCount'; Base = $State.DomainDN; Scope = 'Subtree'; Filter = '(adminCount=1)' })
    $sidFilter = (@($State.WellKnown.Keys | Sort-Object | ForEach-Object -Process { '(objectSid={0})' -f $_ }) -join '')
    $searches.Add(@{ Reason = 'WellKnown'; Base = $State.DomainDN; Scope = 'Subtree'; Filter = ('(|{0})' -f $sidFilter) })

    $seen = @{}
    foreach ($search in $searches) {
        foreach ($item in Get-ADSFCollectObject -SearchBase $search.Base -SearchScope $search.Scope -LDAPFilter $search.Filter -Properties $properties -Server $State.Server) {
            $dn = [string](Get-ADSFRawValue -InputObject $item -Name 'DistinguishedName')
            $guid = [string](Get-ADSFRawScalar -InputObject $item -Name 'objectGUID')
            $key = $guid
            if ([string]::IsNullOrEmpty($key)) {
                $key = $dn
            }
            if ($seen.ContainsKey($key)) {
                continue
            }
            $seen[$key] = $true
            $sddl = ConvertTo-ADSFSddl -Value (Get-ADSFRawValue -InputObject $item -Name 'nTSecurityDescriptor')
            New-ADSFSnapshotRecord -Type 'Acl' -Id $key -Data ([ordered]@{
                    DistinguishedName = $dn
                    ObjectGuid        = $guid
                    ObjectClass       = [string](Get-ADSFRawValue -InputObject $item -Name 'ObjectClass')
                    Reason            = $search.Reason
                    Owner             = Get-ADSFSddlOwner -Sddl $sddl
                    Sddl              = $sddl
                })
        }
    }
}
