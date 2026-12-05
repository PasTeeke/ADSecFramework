# Parties de la topologie lues par Get-ADSFTopology. Chaque fonction reçoit l'état de la
# lecture (DC, contextes de nommage, forêt et domaine) et renvoie des enregistrements
# Type / Id / Forest / Domain / Data, ou les données que Get-ADSFTopology range dans son résultat.

function Get-ADSFTopologyRecord {
    <#
    .SYNOPSIS
        Enregistrement de topologie, avec la forêt et le domaine de l'état.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State,

        [Parameter(Mandatory)]
        [string]$Type,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Id,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Data
    )

    return (New-ADSFSnapshotRecord -Type $Type -Id $Id -Forest $State.Forest -Domain $State.Domain -Data $Data)
}

function Get-ADSFWindowsServerVersion {
    <#
    .SYNOPSIS
        Version commerciale de Windows Server (2016, 2012 R2...) d'après le numéro de build, $null si inconnue.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()]
        [object]$Build
    )

    if ($null -eq $Build) {
        return $null
    }
    $number = [int]$Build
    if ($number -ge 26100) { return '2025' }
    if ($number -ge 20348) { return '2022' }
    if ($number -ge 17763) { return '2019' }
    if ($number -ge 14393) { return '2016' }
    if ($number -ge 9600) { return '2012 R2' }
    if ($number -ge 9200) { return '2012' }
    if ($number -ge 7600) { return '2008 R2' }
    if ($number -ge 6000) { return '2008' }
    return $null
}

function Get-ADSFOperatingSystemBuild {
    <#
    .SYNOPSIS
        Numéro de build extrait de operatingSystemVersion (« 10.0 (20348) » donne 20348), $null sinon.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [AllowNull()]
        [string]$Version
    )

    if ([string]::IsNullOrEmpty($Version)) {
        return $null
    }
    $match = [regex]::Match($Version, '\((?<build>\d+)\)')
    if ($match.Success) {
        return [int]$match.Groups['build'].Value
    }
    return $null
}

function Get-ADSFFunctionalLevelYear {
    <#
    .SYNOPSIS
        Année d'un niveau fonctionnel (Windows2016Domain donne 2016, Windows2012R2Forest donne 2012.5), $null s'il est inconnu.
    #>
    [CmdletBinding()]
    [OutputType([double])]
    param(
        [AllowNull()]
        [string]$Mode
    )

    if ([string]::IsNullOrEmpty($Mode)) {
        return $null
    }
    $match = [regex]::Match($Mode, '^Windows(?<year>\d{4})(?<r2>R2)?')
    if (-not $match.Success) {
        return $null
    }
    $year = [double]$match.Groups['year'].Value
    if ($match.Groups['r2'].Success) {
        $year += 0.5
    }
    return $year
}

function Get-ADSFTopologySchemaAttribute {
    <#
    .SYNOPSIS
        Attributs facultatifs (LAPS, Key Credential, RBCD, gMSA) présents dans le schéma de la forêt.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $probe = '(|{0})' -f (@($script:OptionalSchemaAttributes | ForEach-Object -Process { '(lDAPDisplayName={0})' -f $_ }) -join '')
    $names = [System.Collections.Generic.List[string]]::new()
    foreach ($attribute in Get-ADSFDiscoveryObject -SearchBase $State.SchemaNC -SearchScope OneLevel -LDAPFilter $probe -Properties @('lDAPDisplayName') -Server $State.Server) {
        $name = [string](Get-ADSFRawScalar -InputObject $attribute -Name 'lDAPDisplayName')
        if (-not [string]::IsNullOrEmpty($name)) {
            $names.Add($name)
        }
    }
    return @(Get-ADSFSortedList -InputObject $names.ToArray())
}

function Get-ADSFTopologyForestRecord {
    <#
    .SYNOPSIS
        Enregistrement Forest : niveau fonctionnel, domaines, maîtres d'opérations, schéma, dSHeuristics, fonctionnalités facultatives.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $forest = $State.RawForest
    $schema = @(Get-ADSFDiscoveryObject -SearchBase $State.SchemaNC -SearchScope Base -LDAPFilter '(objectClass=*)' -Properties @('objectVersion') -Server $State.Server) | Select-Object -First 1
    $directoryServiceDn = 'CN=Directory Service,CN=Windows NT,CN=Services,{0}' -f $State.ConfigNC
    $directoryService = @(Get-ADSFDiscoveryObject -SearchBase $directoryServiceDn -SearchScope Base -LDAPFilter '(objectClass=*)' -Properties @('dSHeuristics', 'tombstoneLifetime', 'msDS-DeletedObjectLifetime') -Server $State.Server) | Select-Object -First 1
    $features = [System.Collections.Generic.List[object]]::new()
    foreach ($feature in Get-ADSFDiscoveryObject -SearchBase ('CN=Optional Features,{0}' -f $directoryServiceDn) -SearchScope OneLevel -LDAPFilter '(objectClass=msDS-OptionalFeature)' -Properties @('msDS-OptionalFeatureGUID', 'msDS-EnabledFeatureBL') -Server $State.Server) {
        $enabledIn = @(Get-ADSFSortedList -InputObject (Get-ADSFRawList -InputObject $feature -Name 'msDS-EnabledFeatureBL'))
        $features.Add([ordered]@{
                Name        = [string](Get-ADSFRawValue -InputObject $feature -Name 'Name')
                FeatureGuid = [string](Get-ADSFRawScalar -InputObject $feature -Name 'msDS-OptionalFeatureGUID')
                Enabled     = ($enabledIn.Count -gt 0)
                EnabledIn   = $enabledIn
            })
    }
    $sortedFeatures = @($features.ToArray() | Sort-Object -Property { $_.FeatureGuid })

    Get-ADSFTopologyRecord -State $State -Type 'Forest' -Id $State.Forest -Data ([ordered]@{
            Name                       = $State.Forest
            RootDomain                 = Get-ADSFRawScalar -InputObject $forest -Name 'RootDomain'
            ForestMode                 = Get-ADSFRawScalar -InputObject $forest -Name 'ForestMode'
            ForestFunctionality        = Get-ADSFRawScalar -InputObject $State.RootDse -Name 'forestFunctionality'
            Domains                    = @(Get-ADSFSortedList -InputObject (Get-ADSFRawList -InputObject $forest -Name 'Domains'))
            Sites                      = @(Get-ADSFSortedList -InputObject (Get-ADSFRawList -InputObject $forest -Name 'Sites'))
            GlobalCatalogs             = @(Get-ADSFSortedList -InputObject (Get-ADSFRawList -InputObject $forest -Name 'GlobalCatalogs'))
            SchemaMaster               = Get-ADSFRawScalar -InputObject $forest -Name 'SchemaMaster'
            DomainNamingMaster         = Get-ADSFRawScalar -InputObject $forest -Name 'DomainNamingMaster'
            UpnSuffixes                = @(Get-ADSFSortedList -InputObject (Get-ADSFRawList -InputObject $forest -Name 'UPNSuffixes'))
            SpnSuffixes                = @(Get-ADSFSortedList -InputObject (Get-ADSFRawList -InputObject $forest -Name 'SPNSuffixes'))
            ConfigurationNamingContext = $State.ConfigNC
            SchemaNamingContext        = $State.SchemaNC
            SchemaVersion              = Get-ADSFRawScalar -InputObject $schema -Name 'objectVersion'
            DSHeuristics               = Get-ADSFRawScalar -InputObject $directoryService -Name 'dSHeuristics'
            TombstoneLifetimeDays      = Get-ADSFRawScalar -InputObject $directoryService -Name 'tombstoneLifetime'
            DeletedObjectLifetimeDays  = Get-ADSFRawScalar -InputObject $directoryService -Name 'msDS-DeletedObjectLifetime'
            OptionalFeatures           = $sortedFeatures
            SchemaOptionalAttributes   = @($State.SchemaAttributes)
        })
}

function Get-ADSFTopologyDomainData {
    <#
    .SYNOPSIS
        Enregistrement Domain, politique de mots de passe par défaut et gPLink de la racine du domaine.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $domain = $State.RawDomain
    $properties = @('objectGUID', 'ms-DS-MachineAccountQuota', 'minPwdLength', 'pwdHistoryLength', 'pwdProperties', 'maxPwdAge',
        'minPwdAge', 'lockoutThreshold', 'lockoutDuration', 'lockOutObservationWindow', 'gPLink', 'gPOptions', 'whenCreated')
    $head = @(Get-ADSFDiscoveryObject -SearchBase $State.DomainDN -SearchScope Base -LDAPFilter '(objectClass=*)' -Properties $properties -Server $State.Server) | Select-Object -First 1
    $pwdProperties = Get-ADSFRawScalar -InputObject $head -Name 'pwdProperties'
    $maxAge = ConvertFrom-ADSFInterval -Value (Get-ADSFRawValue -InputObject $head -Name 'maxPwdAge')
    $minAge = ConvertFrom-ADSFInterval -Value (Get-ADSFRawValue -InputObject $head -Name 'minPwdAge')
    if ($null -ne $maxAge) { $maxAge = [math]::Round($maxAge / 1440, 2) }
    if ($null -ne $minAge) { $minAge = [math]::Round($minAge / 1440, 2) }
    $gpLink = [string](Get-ADSFRawScalar -InputObject $head -Name 'gPLink')

    $record = Get-ADSFTopologyRecord -State $State -Type 'Domain' -Id $State.DomainSid -Data ([ordered]@{
            DnsRoot                    = $State.Domain
            NetBIOSName                = Get-ADSFRawScalar -InputObject $domain -Name 'NetBIOSName'
            DistinguishedName          = $State.DomainDN
            Sid                        = $State.DomainSid
            ObjectGuid                 = Get-ADSFRawScalar -InputObject $head -Name 'objectGUID'
            DomainMode                 = Get-ADSFRawScalar -InputObject $domain -Name 'DomainMode'
            DomainFunctionality        = Get-ADSFRawScalar -InputObject $State.RootDse -Name 'domainFunctionality'
            ParentDomain               = Get-ADSFRawScalar -InputObject $domain -Name 'ParentDomain'
            ChildDomains               = @(Get-ADSFSortedList -InputObject (Get-ADSFRawList -InputObject $domain -Name 'ChildDomains'))
            PdcEmulator                = Get-ADSFRawScalar -InputObject $domain -Name 'PDCEmulator'
            RidMaster                  = Get-ADSFRawScalar -InputObject $domain -Name 'RIDMaster'
            InfrastructureMaster       = Get-ADSFRawScalar -InputObject $domain -Name 'InfrastructureMaster'
            DomainControllersContainer = $State.DomainControllersContainer
            MachineAccountQuota        = Get-ADSFRawScalar -InputObject $head -Name 'ms-DS-MachineAccountQuota'
            GpLinkCount                = @(ConvertFrom-ADSFGpLink -GpLink $gpLink).Count
            BlockInheritance           = ((Get-ADSFRawScalar -InputObject $head -Name 'gPOptions') -eq 1)
            WhenCreated                = Get-ADSFRawScalar -InputObject $head -Name 'whenCreated'
        })
    $policy = [ordered]@{
        MinPasswordLength               = Get-ADSFRawScalar -InputObject $head -Name 'minPwdLength'
        PasswordHistoryLength           = Get-ADSFRawScalar -InputObject $head -Name 'pwdHistoryLength'
        ComplexityEnabled               = ($null -ne $pwdProperties -and (([long]$pwdProperties -band 1) -eq 1))
        ReversibleEncryptionEnabled     = ($null -ne $pwdProperties -and (([long]$pwdProperties -band 16) -eq 16))
        MaxPasswordAgeDays              = $maxAge
        MinPasswordAgeDays              = $minAge
        LockoutThreshold                = Get-ADSFRawScalar -InputObject $head -Name 'lockoutThreshold'
        LockoutDurationMinutes          = ConvertFrom-ADSFInterval -Value (Get-ADSFRawValue -InputObject $head -Name 'lockoutDuration')
        LockoutObservationWindowMinutes = ConvertFrom-ADSFInterval -Value (Get-ADSFRawValue -InputObject $head -Name 'lockOutObservationWindow')
    }
    return @{ Record = $record; DefaultPasswordPolicy = $policy; GpLink = $gpLink }
}

function Get-ADSFTopologyControllerRecord {
    <#
    .SYNOPSIS
        Enregistrements DomainController : système, version de Windows Server, site, rôles FSMO, catalogue global, lecture seule.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    foreach ($controller in Get-ADSFDiscoveryDomainController -Server $State.Server) {
        $hostName = [string](Get-ADSFRawScalar -InputObject $controller -Name 'HostName')
        $version = [string](Get-ADSFRawScalar -InputObject $controller -Name 'OperatingSystemVersion')
        $build = Get-ADSFOperatingSystemBuild -Version $version
        Get-ADSFTopologyRecord -State $State -Type 'DomainController' -Id $hostName -Data ([ordered]@{
                Name                   = Get-ADSFRawScalar -InputObject $controller -Name 'Name'
                HostName               = $hostName
                Site                   = Get-ADSFRawScalar -InputObject $controller -Name 'Site'
                OperatingSystem        = Get-ADSFRawScalar -InputObject $controller -Name 'OperatingSystem'
                OperatingSystemVersion = $version
                OperatingSystemBuild   = $build
                WindowsServerVersion   = Get-ADSFWindowsServerVersion -Build $build
                IsGlobalCatalog        = Get-ADSFRawScalar -InputObject $controller -Name 'IsGlobalCatalog'
                IsReadOnly             = Get-ADSFRawScalar -InputObject $controller -Name 'IsReadOnly'
                Enabled                = Get-ADSFRawScalar -InputObject $controller -Name 'Enabled'
                OperationMasterRoles   = @(Get-ADSFSortedList -InputObject (Get-ADSFRawList -InputObject $controller -Name 'OperationMasterRoles'))
                IPv4Address            = Get-ADSFRawScalar -InputObject $controller -Name 'IPv4Address'
                IPv6Address            = Get-ADSFRawScalar -InputObject $controller -Name 'IPv6Address'
                ComputerObjectDN       = Get-ADSFRawScalar -InputObject $controller -Name 'ComputerObjectDN'
            })
    }
}

function Get-ADSFTopologySiteData {
    <#
    .SYNOPSIS
        Enregistrements Site (avec leurs sous-réseaux) et gPLink de chaque site.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $sitesDn = 'CN=Sites,{0}' -f $State.ConfigNC
    $subnetsBySite = @{}
    foreach ($subnet in Get-ADSFDiscoveryObject -SearchBase ('CN=Subnets,{0}' -f $sitesDn) -SearchScope OneLevel -LDAPFilter '(objectClass=subnet)' -Properties @('siteObject') -Server $State.Server) {
        $site = [string](Get-ADSFRawScalar -InputObject $subnet -Name 'siteObject')
        if (-not $subnetsBySite.ContainsKey($site)) {
            $subnetsBySite[$site] = [System.Collections.Generic.List[string]]::new()
        }
        $subnetsBySite[$site].Add([string](Get-ADSFRawValue -InputObject $subnet -Name 'Name'))
    }
    $records = [System.Collections.Generic.List[object]]::new()
    $links = [System.Collections.Generic.List[object]]::new()
    foreach ($site in Get-ADSFDiscoveryObject -SearchBase $sitesDn -SearchScope OneLevel -LDAPFilter '(objectClass=site)' -Properties @('objectGUID', 'gPLink', 'whenCreated') -Server $State.Server) {
        $dn = [string](Get-ADSFRawValue -InputObject $site -Name 'DistinguishedName')
        $gpLink = [string](Get-ADSFRawScalar -InputObject $site -Name 'gPLink')
        $subnets = @()
        if ($subnetsBySite.ContainsKey($dn)) {
            $subnets = @(Get-ADSFSortedList -InputObject $subnetsBySite[$dn].ToArray())
        }
        $records.Add((Get-ADSFTopologyRecord -State $State -Type 'Site' -Id ([string](Get-ADSFRawScalar -InputObject $site -Name 'objectGUID')) -Data ([ordered]@{
                        Name              = [string](Get-ADSFRawValue -InputObject $site -Name 'Name')
                        DistinguishedName = $dn
                        Subnets           = $subnets
                        GpLinkCount       = @(ConvertFrom-ADSFGpLink -GpLink $gpLink).Count
                        WhenCreated       = Get-ADSFRawScalar -InputObject $site -Name 'whenCreated'
                    })))
        $links.Add([pscustomobject]@{ ContainerDistinguishedName = $dn; ContainerType = 'Site'; GpLink = $gpLink })
    }
    return @{ Records = $records.ToArray(); GpLinks = $links.ToArray() }
}

function Get-ADSFTopologyTrustRecord {
    <#
    .SYNOPSIS
        Enregistrements Trust : sens, type, filtrage des SID, authentification sélective, délégation TGT, chiffrement.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $properties = @('objectGUID', 'trustPartner', 'flatName', 'trustDirection', 'trustType', 'trustAttributes', 'securityIdentifier',
        'msDS-SupportedEncryptionTypes', 'whenCreated', 'whenChanged')
    foreach ($trust in Get-ADSFDiscoveryObject -SearchBase ('CN=System,{0}' -f $State.DomainDN) -SearchScope OneLevel -LDAPFilter '(objectClass=trustedDomain)' -Properties $properties -Server $State.Server) {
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
        Get-ADSFTopologyRecord -State $State -Type 'Trust' -Id ([string](Get-ADSFRawScalar -InputObject $trust -Name 'objectGUID')) -Data ([ordered]@{
                TrustPartner             = Get-ADSFRawScalar -InputObject $trust -Name 'trustPartner'
                FlatName                 = Get-ADSFRawScalar -InputObject $trust -Name 'flatName'
                DistinguishedName        = [string](Get-ADSFRawValue -InputObject $trust -Name 'DistinguishedName')
                Sid                      = ConvertFrom-ADSFSidByteArray -Value (Get-ADSFRawValue -InputObject $trust -Name 'securityIdentifier')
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
