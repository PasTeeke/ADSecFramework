# Collections d'ADSF.Inventory. Chaque collection reçoit l'état de la collecte (topologie lue par
# ADSF.Discovery, bases de recherche du périmètre, table des SID bien connus, attributs facultatifs
# du schéma) et renvoie des enregistrements Type / Id / Forest / Domain / Data. Une collection lue
# en partie renseigne $State.Partial avec la cause.
# Minimisation : aucun attribut de secret (mots de passe, LAPS, gMSA, BitLocker) ni de données
# personnelles hors identification (description, téléphone, adresse) n'est demandé.

function New-ADSFInventoryRecord {
    <#
    .SYNOPSIS
        Enregistrement de snapshot portant la forêt et le domaine de la collecte.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit un objet en mémoire.')]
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

function ConvertTo-ADSFLdapFilterValue {
    <#
    .SYNOPSIS
        Échappe une valeur pour un filtre LDAP (RFC 4515).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Value
    )

    return $Value.Replace('\', '\5c').Replace('*', '\2a').Replace('(', '\28').Replace(')', '\29').Replace([string][char]0, '\00')
}

function Get-ADSFTopologyCollectionRecord {
    <#
    .SYNOPSIS
        Collection topology : forêt, domaine, DC et sites, repris de Get-ADSFTopology.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $missing = @($State.Topology.Parts | Where-Object -FilterScript { $_.Status -ne 'Collected' -and $_.Name -ne 'Trusts' })
    if ($missing.Count -gt 0) {
        $State.Partial = (@($missing | ForEach-Object -Process { '{0} : {1}' -f $_.Name, $_.Cause }) -join ' ; ')
    }
    return @($State.Topology.Records)
}

function Get-ADSFTrustCollectionRecord {
    <#
    .SYNOPSIS
        Collection trusts : approbations, reprises de Get-ADSFTopology.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $part = @($State.Topology.Parts | Where-Object -FilterScript { $_.Name -eq 'Trusts' })
    if ($part.Count -gt 0 -and $part[0].Status -ne 'Collected') {
        throw ([string]$part[0].Cause)
    }
    return @($State.Topology.Trusts)
}

function Get-ADSFGpoLinkCollectionRecord {
    <#
    .SYNOPSIS
        Collection gpolinks : liens de GPO de la racine du domaine, des OU du périmètre et des sites.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $containers = [System.Collections.Generic.List[object]]::new()
    foreach ($link in @($State.Topology.GpLinks)) {
        $containers.Add($link)
    }
    foreach ($unit in Get-ADSFInventoryScopedObject -State $State -LDAPFilter '(&(objectClass=organizationalUnit)(gPLink=*))' -Properties @('objectGUID', 'gPLink')) {
        $containers.Add([pscustomobject]@{
                ContainerDistinguishedName = [string](Get-ADSFRawValue -InputObject $unit -Name 'DistinguishedName')
                ContainerType              = 'OrganizationalUnit'
                GpLink                     = [string](Get-ADSFRawScalar -InputObject $unit -Name 'gPLink')
            })
    }
    if (-not [string]::IsNullOrEmpty($State.DomainControllersContainer)) {
        $known = @($containers | ForEach-Object -Process { $_.ContainerDistinguishedName })
        if ($known -notcontains $State.DomainControllersContainer) {
            foreach ($unit in Get-ADSFInventoryObject -SearchBase $State.DomainControllersContainer -SearchScope Base -LDAPFilter '(objectClass=organizationalUnit)' -Properties @('objectGUID', 'gPLink') -Server $State.Server) {
                $containers.Add([pscustomobject]@{
                        ContainerDistinguishedName = $State.DomainControllersContainer
                        ContainerType              = 'OrganizationalUnit'
                        GpLink                     = [string](Get-ADSFRawScalar -InputObject $unit -Name 'gPLink')
                    })
            }
        }
    }
    foreach ($container in $containers) {
        foreach ($link in ConvertFrom-ADSFGpLink -GpLink $container.GpLink) {
            New-ADSFInventoryRecord -State $State -Type 'GpoLink' -Id ('{0}@{1}' -f $link.GpoGuid, $container.ContainerDistinguishedName) -Data ([ordered]@{
                    ContainerDistinguishedName = $container.ContainerDistinguishedName
                    ContainerType              = $container.ContainerType
                    GpoGuid                    = $link.GpoGuid
                    GpoDistinguishedName       = $link.GpoDistinguishedName
                    Enabled                    = $link.Enabled
                    Enforced                   = $link.Enforced
                    LinkOrder                  = $link.LinkOrder
                })
        }
    }
}

function Get-ADSFInventorySearchBase {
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

function Get-ADSFInventoryScopedObject {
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
    foreach ($base in Get-ADSFInventorySearchBase -State $State) {
        $searches.Add(@{ Base = $base; Filter = $LDAPFilter })
    }
    if ($IncludeWellKnown -and @($State.ScopeOUs).Count -gt 0) {
        $sidFilter = (@($State.WellKnown.Keys | Sort-Object | ForEach-Object -Process { '(objectSid={0})' -f $_ }) -join '')
        $searches.Add(@{ Base = $State.DomainDN; Filter = ('(&{0}(|{1}))' -f $LDAPFilter, $sidFilter) })
    }
    foreach ($search in $searches) {
        foreach ($item in Get-ADSFInventoryObject -SearchBase $search.Base -LDAPFilter $search.Filter -Properties $Properties -Server $State.Server) {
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

    $sid = ConvertFrom-ADSFSidByteArray -Value (Get-ADSFRawValue -InputObject $InputObject -Name 'objectSid')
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
        ServicePrincipalNames    = @(Get-ADSFSortedList -InputObject (Get-ADSFRawList -InputObject $InputObject -Name 'servicePrincipalName'))
        AllowedToDelegateTo      = @(Get-ADSFSortedList -InputObject (Get-ADSFRawList -InputObject $InputObject -Name 'msDS-AllowedToDelegateTo'))
        SupportedEncryptionTypes = $encryption
        EncryptionTypes          = @(ConvertTo-ADSFFlagList -Value $encryption -Flags $script:EncryptionTypeFlags)
        SidHistory               = @(Get-ADSFSortedList -InputObject (Get-ADSFRawSidList -InputObject $InputObject -Name 'sIDHistory'))
        KeyCredentialCount       = Get-ADSFOptionalAttributeValue -State $State -InputObject $InputObject -Name 'msDS-KeyCredentialLink' -As Count
        LastLogonTimestamp       = ConvertFrom-ADSFFileTime -Value (Get-ADSFRawScalar -InputObject $InputObject -Name 'lastLogonTimestamp')
        PasswordLastSet          = ConvertFrom-ADSFFileTime -Value (Get-ADSFRawScalar -InputObject $InputObject -Name 'pwdLastSet')
        WhenCreated              = Get-ADSFRawScalar -InputObject $InputObject -Name 'whenCreated'
        WhenChanged              = Get-ADSFRawScalar -InputObject $InputObject -Name 'whenChanged'
    }
}

function Get-ADSFPasswordPolicyCollectionRecord {
    <#
    .SYNOPSIS
        Collection passwordpolicies : politique par défaut du domaine (lue par Discovery) et stratégies affinées (PSO) lisibles par le compte.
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
    $default = $State.Topology.DefaultPasswordPolicy
    if ($null -ne $default) {
        $data = [ordered]@{
            Kind              = 'Default'
            Name              = $null
            DistinguishedName = $State.DomainDN
            Precedence        = $null
        }
        foreach ($key in $default.Keys) {
            $data[$key] = $default[$key]
        }
        $data['AppliesTo'] = @()
        New-ADSFInventoryRecord -State $State -Type 'PasswordPolicy' -Id $State.DomainSid -Data $data
    }
    else {
        $State.Partial = $script:Strings.DefaultPolicyMissing
    }
    foreach ($policy in Get-ADSFInventoryObject -SearchBase $container -SearchScope OneLevel -LDAPFilter '(objectClass=msDS-PasswordSettings)' -Properties $properties -Server $State.Server) {
        $maxAge = ConvertFrom-ADSFInterval -Value (Get-ADSFRawValue -InputObject $policy -Name 'msDS-MaximumPasswordAge')
        $minAge = ConvertFrom-ADSFInterval -Value (Get-ADSFRawValue -InputObject $policy -Name 'msDS-MinimumPasswordAge')
        if ($null -ne $maxAge) { $maxAge = [math]::Round($maxAge / 1440, 2) }
        if ($null -ne $minAge) { $minAge = [math]::Round($minAge / 1440, 2) }
        New-ADSFInventoryRecord -State $State -Type 'PasswordPolicy' -Id ([string](Get-ADSFRawScalar -InputObject $policy -Name 'objectGUID')) -Data ([ordered]@{
                Kind                            = 'FineGrained'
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
                AppliesTo                       = @(Get-ADSFSortedList -InputObject (Get-ADSFRawList -InputObject $policy -Name 'msDS-PSOAppliesTo'))
            })
    }
}

function Get-ADSFOrganizationalUnitCollectionRecord {
    <#
    .SYNOPSIS
        Collection OrganizationalUnits : OU du périmètre et OU des contrôleurs de domaine (les liens de GPO sont dans la collection gpolinks).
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
    foreach ($unit in Get-ADSFInventoryScopedObject -State $State -LDAPFilter '(objectClass=organizationalUnit)' -Properties $properties) {
        $seen[[string](Get-ADSFRawValue -InputObject $unit -Name 'DistinguishedName')] = $true
        $units.Add($unit)
    }
    if (-not [string]::IsNullOrEmpty($State.DomainControllersContainer) -and -not $seen.ContainsKey($State.DomainControllersContainer)) {
        foreach ($unit in Get-ADSFInventoryObject -SearchBase $State.DomainControllersContainer -SearchScope Base -LDAPFilter '(objectClass=organizationalUnit)' -Properties $properties -Server $State.Server) {
            $units.Add($unit)
        }
    }
    foreach ($unit in $units) {
        $dn = [string](Get-ADSFRawValue -InputObject $unit -Name 'DistinguishedName')
        $gpLink = [string](Get-ADSFRawScalar -InputObject $unit -Name 'gPLink')
        New-ADSFInventoryRecord -State $State -Type 'OrganizationalUnit' -Id ([string](Get-ADSFRawScalar -InputObject $unit -Name 'objectGUID')) -Data ([ordered]@{
                Name              = [string](Get-ADSFRawValue -InputObject $unit -Name 'Name')
                DistinguishedName = $dn
                ObjectGuid        = Get-ADSFRawScalar -InputObject $unit -Name 'objectGUID'
                GpLinkCount       = @(ConvertFrom-ADSFGpLink -GpLink $gpLink).Count
                BlockInheritance  = ((Get-ADSFRawScalar -InputObject $unit -Name 'gPOptions') -eq 1)
                IsDomainControllersContainer = ($dn -eq $State.DomainControllersContainer)
                WhenCreated       = Get-ADSFRawScalar -InputObject $unit -Name 'whenCreated'
                WhenChanged       = Get-ADSFRawScalar -InputObject $unit -Name 'whenChanged'
            })
    }
}

function Get-ADSFUserCollectionRecord {
    <#
    .SYNOPSIS
        Collection Users : comptes utilisateurs du périmètre et comptes bien connus (Administrator, krbtgt).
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
    foreach ($user in Get-ADSFInventoryScopedObject -State $State -LDAPFilter '(&(objectCategory=person)(objectClass=user))' -Properties $properties -IncludeWellKnown) {
        $data = Get-ADSFAccountCommonData -State $State -InputObject $user
        $data['UserPrincipalName'] = Get-ADSFRawScalar -InputObject $user -Name 'userPrincipalName'
        $data['AccountExpires'] = ConvertFrom-ADSFFileTime -Value (Get-ADSFRawScalar -InputObject $user -Name 'accountExpires')
        New-ADSFInventoryRecord -State $State -Type 'User' -Id ([string]$data.ObjectGuid) -Data $data
    }
}

function Get-ADSFComputerCollectionRecord {
    <#
    .SYNOPSIS
        Collection Computers : comptes ordinateurs du périmètre (système, délégations, couverture LAPS sans le mot de passe).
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
    foreach ($computer in Get-ADSFInventoryScopedObject -State $State -LDAPFilter '(objectCategory=computer)' -Properties $properties) {
        $data = Get-ADSFAccountCommonData -State $State -InputObject $computer
        $data['DnsHostName'] = Get-ADSFRawScalar -InputObject $computer -Name 'dNSHostName'
        $data['OperatingSystem'] = Get-ADSFRawScalar -InputObject $computer -Name 'operatingSystem'
        $data['OperatingSystemVersion'] = Get-ADSFRawScalar -InputObject $computer -Name 'operatingSystemVersion'
        $data['AllowedToActOnBehalfSddl'] = Get-ADSFOptionalAttributeValue -State $State -InputObject $computer -Name 'msDS-AllowedToActOnBehalfOfOtherIdentity' -As Sddl
        $data['LegacyLapsExpiration'] = Get-ADSFOptionalAttributeValue -State $State -InputObject $computer -Name 'ms-Mcs-AdmPwdExpirationTime' -As FileTime
        $data['WindowsLapsExpiration'] = Get-ADSFOptionalAttributeValue -State $State -InputObject $computer -Name 'msLAPS-PasswordExpirationTime' -As FileTime
        New-ADSFInventoryRecord -State $State -Type 'Computer' -Id ([string]$data.ObjectGuid) -Data $data
    }
}

function Get-ADSFGroupCollectionRecord {
    <#
    .SYNOPSIS
        Collection Groups : groupes du périmètre et groupes privilégiés bien connus, avec leurs membres directs.
    .DESCRIPTION
        Les membres sont les DN de l'attribut member (appartenance directe), relus par memberOf
        au-delà de la limite de valeurs d'ADWS. Les membres par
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
    foreach ($group in Get-ADSFInventoryScopedObject -State $State -LDAPFilter '(objectClass=group)' -Properties $properties -IncludeWellKnown) {
        $sid = ConvertFrom-ADSFSidByteArray -Value (Get-ADSFRawValue -InputObject $group -Name 'objectSid')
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
        $groupDn = [string](Get-ADSFRawValue -InputObject $group -Name 'DistinguishedName')
        $membersSource = 'member'
        $membersComplete = $true
        if ($members.Count -ge $script:MemberValueLimit) {
            # ADWS limite le nombre de valeurs renvoyées : relecture par le lien inverse memberOf,
            # paginée, qui couvre aussi les principaux de sécurité étrangers du domaine.
            try {
                $filter = '(memberOf={0})' -f (ConvertTo-ADSFLdapFilterValue -Value $groupDn)
                $members = @(Get-ADSFInventoryObject -SearchBase $State.DomainDN -LDAPFilter $filter -Properties @('objectGUID') -Server $State.Server |
                        ForEach-Object -Process { [string](Get-ADSFRawValue -InputObject $_ -Name 'DistinguishedName') })
                $membersSource = 'memberOf'
            }
            catch {
                $membersComplete = $false
                $State.Partial = $script:Strings.MembersIncomplete -f $groupDn, $_.Exception.Message
            }
        }
        $members = @(Get-ADSFSortedList -InputObject $members)
        New-ADSFInventoryRecord -State $State -Type 'Group' -Id ([string](Get-ADSFRawScalar -InputObject $group -Name 'objectGUID')) -Data ([ordered]@{
                SamAccountName    = Get-ADSFRawScalar -InputObject $group -Name 'sAMAccountName'
                DistinguishedName = $groupDn
                Sid               = $sid
                ObjectGuid        = Get-ADSFRawScalar -InputObject $group -Name 'objectGUID'
                WellKnown         = Get-ADSFWellKnownKey -Sid $sid -Map $State.WellKnown
                GroupType         = $groupType
                GroupScope        = $scope
                GroupCategory     = $category
                AdminCount        = Get-ADSFRawScalar -InputObject $group -Name 'adminCount'
                ManagedBy         = Get-ADSFRawScalar -InputObject $group -Name 'managedBy'
                MemberCount       = $members.Count
                MembersComplete   = $membersComplete
                MembersSource     = $membersSource
                Members           = $members
                SidHistory        = @(Get-ADSFSortedList -InputObject (Get-ADSFRawSidList -InputObject $group -Name 'sIDHistory'))
                WhenCreated       = Get-ADSFRawScalar -InputObject $group -Name 'whenCreated'
                WhenChanged       = Get-ADSFRawScalar -InputObject $group -Name 'whenChanged'
            })
    }
}

function Get-ADSFServiceAccountCollectionRecord {
    <#
    .SYNOPSIS
        Collection ServiceAccounts : comptes de service gérés (gMSA, sMSA), sans leur mot de passe.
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
    foreach ($account in Get-ADSFInventoryObject -SearchBase $State.DomainDN -LDAPFilter $filter -Properties $properties -Server $State.Server) {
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
        New-ADSFInventoryRecord -State $State -Type 'ServiceAccount' -Id ([string]$data.ObjectGuid) -Data $data
    }
}

function Get-ADSFGroupPolicyCollectionRecord {
    <#
    .SYNOPSIS
        Collection GroupPolicies : conteneurs des GPO dans l'annuaire (état, versions, extensions, filtre WMI).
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
    foreach ($gpo in Get-ADSFInventoryObject -SearchBase $container -SearchScope OneLevel -LDAPFilter '(objectClass=groupPolicyContainer)' -Properties $properties -Server $State.Server) {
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
        New-ADSFInventoryRecord -State $State -Type 'GroupPolicy' -Id $guid -Data ([ordered]@{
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

function Get-ADSFAclCollectionRecord {
    <#
    .SYNOPSIS
        Collection Acl : descripteurs de sécurité (propriétaire et DACL, en SDDL) des objets sensibles.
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
    foreach ($base in Get-ADSFInventorySearchBase -State $State) {
        $searches.Add(@{ Reason = 'OrganizationalUnit'; Base = $base; Scope = 'Subtree'; Filter = '(objectClass=organizationalUnit)' })
    }
    $searches.Add(@{ Reason = 'GroupPolicy'; Base = ('CN=Policies,CN=System,{0}' -f $State.DomainDN); Scope = 'OneLevel'; Filter = '(objectClass=groupPolicyContainer)' })
    $searches.Add(@{ Reason = 'AdminCount'; Base = $State.DomainDN; Scope = 'Subtree'; Filter = '(adminCount=1)' })
    $sidFilter = (@($State.WellKnown.Keys | Sort-Object | ForEach-Object -Process { '(objectSid={0})' -f $_ }) -join '')
    $searches.Add(@{ Reason = 'WellKnown'; Base = $State.DomainDN; Scope = 'Subtree'; Filter = ('(|{0})' -f $sidFilter) })

    $seen = @{}
    foreach ($search in $searches) {
        foreach ($item in Get-ADSFInventoryObject -SearchBase $search.Base -SearchScope $search.Scope -LDAPFilter $search.Filter -Properties $properties -Server $State.Server) {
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
            New-ADSFInventoryRecord -State $State -Type 'Acl' -Id $key -Data ([ordered]@{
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
