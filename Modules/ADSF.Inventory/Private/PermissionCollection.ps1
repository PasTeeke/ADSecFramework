# Collection permissions (lot 3a) : propriétaire et ACE dangereuses de chaque objet qui peut se
# trouver sur un chemin de contrôle. Seules les ACE utiles au graphe sont gardées (autorisations
# et refus) ; les GUID d'attributs et de droits étendus sont lus dans le schéma et dans
# CN=Extended-Rights de la forêt, jamais codés en dur. La SACL n'est pas lue.

# Version du filtre : enregistrée dans le snapshot, pour qu'une règle qui demande davantage
# refuse un snapshot trop ancien plutôt que de conclure à tort.
$script:PermissionFilterVersion = '1.2'
# Attributs dont l'écriture donne le contrôle de l'objet. Les droits de lecture des attributs
# confidentiels (mots de passe LAPS notamment) sont retrouvés par l'indicateur « confidentiel »
# du schéma (searchFlags, bit 0x80), sans nommer ces attributs ni lire leur valeur.
$script:PermissionAttributes = @('member', 'servicePrincipalName', 'msDS-KeyCredentialLink', 'msDS-AllowedToActOnBehalfOfOtherIdentity',
    'gPLink', 'gPCFileSysPath', 'scriptPath')
# Droits étendus utiles au graphe.
$script:PermissionExtendedRights = @('User-Force-Change-Password', 'DS-Replication-Get-Changes', 'DS-Replication-Get-Changes-All',
    'DS-Replication-Get-Changes-In-Filtered-Set', 'Self-Membership')
# Classes dont le descripteur par défaut sert à reconnaître les ACE attendues.
$script:PermissionClasses = @('user', 'computer', 'group', 'organizationalUnit', 'container', 'groupPolicyContainer', 'domainDNS',
    'msDS-GroupManagedServiceAccount')
# Bits d'accès retenus (masques ADS_RIGHT_*).
$script:PermissionMask = @{
    CreateChild    = 0x1L
    Self           = 0x8L
    WriteProperty  = 0x20L
    ExtendedRight  = 0x100L
    WriteDacl      = 0x40000L
    WriteOwner     = 0x80000L
    GenericWrite   = 0x40000000L
    GenericAll     = 0x10000000L
    FullControlSet = 0xF01FFL
}

function ConvertTo-ADSFGuidString {
    <#
    .SYNOPSIS
        GUID en chaîne minuscule à partir d'un GUID, d'un tableau d'octets ou d'une chaîne ; $null sinon.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()]
        [object]$Value
    )

    if ($null -eq $Value) {
        return $null
    }
    if ($Value -is [guid]) {
        return $Value.ToString().ToLowerInvariant()
    }
    # Un tableau d'octets lu par Get-ADSFRawValue arrive déroulé en object[] par le pipeline.
    if ($Value -is [System.Array] -and $Value.Length -eq 16) {
        return ([guid]::new([byte[]]@($Value))).ToString().ToLowerInvariant()
    }
    if ($Value -is [System.Array] -and $Value.Length -eq 1) {
        $Value = $Value[0]
    }
    $text = [string]$Value
    $parsed = [guid]::Empty
    if ([guid]::TryParse($text, [ref]$parsed)) {
        return $parsed.ToString().ToLowerInvariant()
    }
    return $null
}

function Get-ADSFPermissionReference {
    <#
    .SYNOPSIS
        Lit les GUID des attributs, droits étendus et classes utiles au graphe, et les descripteurs par défaut des classes.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $reference = @{ Attributes = @{}; ExtendedRights = @{}; Confidential = @{}; Classes = @{}; Names = @{} }
    $attributeFilter = '(|{0})' -f ((@($script:PermissionAttributes + $script:PermissionClasses) | ForEach-Object -Process { '(lDAPDisplayName={0})' -f (ConvertTo-ADSFLdapFilterValue -Value $_) }) -join '')
    foreach ($item in Get-ADSFInventoryObject -SearchBase $State.SchemaNC -SearchScope 'OneLevel' -LDAPFilter $attributeFilter -Properties @('lDAPDisplayName', 'schemaIDGUID', 'defaultSecurityDescriptor') -Server $State.Server) {
        $name = [string](Get-ADSFRawScalar -InputObject $item -Name 'lDAPDisplayName')
        $guid = ConvertTo-ADSFGuidString -Value (Get-ADSFRawValue -InputObject $item -Name 'schemaIDGUID')
        if ([string]::IsNullOrEmpty($name) -or $null -eq $guid) {
            continue
        }
        if ($script:PermissionClasses -contains $name) {
            $reference.Classes[$name] = @{ Guid = $guid; Sddl = [string](Get-ADSFRawScalar -InputObject $item -Name 'defaultSecurityDescriptor') }
        }
        else {
            $reference.Attributes[$guid] = $name
        }
        $reference.Names[$guid] = $name
    }
    foreach ($item in Get-ADSFInventoryObject -SearchBase $State.SchemaNC -SearchScope 'OneLevel' -LDAPFilter '(&(objectClass=attributeSchema)(searchFlags:1.2.840.113556.1.4.803:=128))' -Properties @('lDAPDisplayName', 'schemaIDGUID') -Server $State.Server) {
        $name = [string](Get-ADSFRawScalar -InputObject $item -Name 'lDAPDisplayName')
        $guid = ConvertTo-ADSFGuidString -Value (Get-ADSFRawValue -InputObject $item -Name 'schemaIDGUID')
        if (-not [string]::IsNullOrEmpty($name) -and $null -ne $guid) {
            $reference.Confidential[$guid] = $name
            $reference.Names[$guid] = $name
        }
    }
    $rightsFilter = '(|{0})' -f (($script:PermissionExtendedRights | ForEach-Object -Process { '(name={0})' -f (ConvertTo-ADSFLdapFilterValue -Value $_) }) -join '')
    $rightsBase = 'CN=Extended-Rights,{0}' -f $State.ConfigNC
    foreach ($item in Get-ADSFInventoryObject -SearchBase $rightsBase -SearchScope 'OneLevel' -LDAPFilter $rightsFilter -Properties @('name', 'rightsGuid') -Server $State.Server) {
        $name = [string](Get-ADSFRawValue -InputObject $item -Name 'Name')
        $guid = ConvertTo-ADSFGuidString -Value (Get-ADSFRawScalar -InputObject $item -Name 'rightsGuid')
        if (-not [string]::IsNullOrEmpty($name) -and $null -ne $guid) {
            $reference.ExtendedRights[$guid] = $name
            if (-not $reference.Names.ContainsKey($guid)) {
                $reference.Names[$guid] = $name
            }
        }
    }
    return $reference
}

function Get-ADSFPermissionRight {
    <#
    .SYNOPSIS
        Droits dangereux portés par une ACE (noms), ou tableau vide si elle ne sert à aucun chemin.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [long]$Mask,

        [AllowEmptyString()]
        [string]$ObjectType,

        [Parameter(Mandatory)]
        [hashtable]$Reference
    )

    $rights = [System.Collections.Generic.List[string]]::new()
    $m = $script:PermissionMask
    if (($Mask -band $m.GenericAll) -ne 0 -or ($Mask -band $m.FullControlSet) -eq $m.FullControlSet) {
        $rights.Add('GenericAll')
    }
    foreach ($name in @('GenericWrite', 'WriteDacl', 'WriteOwner')) {
        if (($Mask -band $m[$name]) -ne 0) {
            $rights.Add($name)
        }
    }
    $known = (-not [string]::IsNullOrEmpty($ObjectType)) -and ($Reference.Attributes.ContainsKey($ObjectType) -or $Reference.ExtendedRights.ContainsKey($ObjectType))
    if (($Mask -band $m.WriteProperty) -ne 0 -and ([string]::IsNullOrEmpty($ObjectType) -or $known)) {
        $rights.Add('WriteProperty')
    }
    $confidential = (-not [string]::IsNullOrEmpty($ObjectType)) -and $Reference.Confidential.ContainsKey($ObjectType)
    if (($Mask -band $m.ExtendedRight) -ne 0 -and ([string]::IsNullOrEmpty($ObjectType) -or $known)) {
        $rights.Add('ExtendedRight')
    }
    elseif (($Mask -band $m.ExtendedRight) -ne 0 -and $confidential) {
        $rights.Add('ReadConfidential')
    }
    if (($Mask -band $m.Self) -ne 0 -and ([string]::IsNullOrEmpty($ObjectType) -or $known)) {
        $rights.Add('Self')
    }
    if (($Mask -band $m.CreateChild) -ne 0) {
        $rights.Add('CreateChild')
    }
    return $rights.ToArray()
}

function ConvertTo-ADSFPermissionData {
    <#
    .SYNOPSIS
        Données d'un enregistrement Permission à partir de la SDDL d'un objet : propriétaire, DACL protégée, ACE retenues.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [AllowEmptyString()]
        [string]$Sddl,

        [Parameter(Mandatory)]
        [hashtable]$Reference,

        [AllowEmptyString()]
        [string]$DomainSid,

        [AllowEmptyString()]
        [string]$ForestRootSid,

        [string[]]$SkipSid = @()
    )

    $parsed = ConvertFrom-ADSFSddlString -Sddl $Sddl -DomainSid $DomainSid -ForestRootSid $ForestRootSid
    $aces = [System.Collections.Generic.List[object]]::new()
    $total = 0
    foreach ($ace in @($parsed.Aces)) {
        $total++
        if (@('A', 'OA', 'D', 'OD') -notcontains [string]$ace.Type -or $SkipSid -contains [string]$ace.Sid) {
            continue
        }
        $objectType = ConvertTo-ADSFGuidString -Value $ace.ObjectType
        $rights = @(Get-ADSFPermissionRight -Mask ([long]$ace.Mask) -ObjectType $objectType -Reference $Reference)
        if ($rights.Count -eq 0) {
            continue
        }
        $kind = 'Allow'
        if (@('D', 'OD') -contains [string]$ace.Type) {
            $kind = 'Deny'
        }
        $objectTypeName = $null
        if ($null -ne $objectType -and $Reference.Names.ContainsKey($objectType)) {
            $objectTypeName = $Reference.Names[$objectType]
        }
        $inheritedType = ConvertTo-ADSFGuidString -Value $ace.InheritedType
        $inheritedTypeName = $null
        if ($null -ne $inheritedType -and $Reference.Names.ContainsKey($inheritedType)) {
            $inheritedTypeName = $Reference.Names[$inheritedType]
        }
        $flags = [string]$ace.Flags
        $aces.Add([ordered]@{
                Kind                    = $kind
                Sid                     = [string]$ace.Sid
                Mask                    = [long]$ace.Mask
                Rights                  = @($rights)
                ObjectType              = $objectType
                ObjectTypeName          = $objectTypeName
                InheritedObjectType     = $inheritedType
                InheritedObjectTypeName = $inheritedTypeName
                Inherited               = ($flags -match 'ID')
                InheritOnly             = ($flags -match 'IO')
                Inheritable             = ($flags -match 'CI')
            })
    }
    $protected = $false
    $daclStart = $Sddl.IndexOf('D:')
    if ($daclStart -ge 0) {
        $controls = [regex]::Match($Sddl.Substring($daclStart + 2), '^[A-Z]*').Value
        $protected = ($controls -match 'P')
    }
    return [ordered]@{
        Owner         = $parsed.Owner
        DaclProtected = $protected
        AceCount      = $total
        Aces          = $aces.ToArray()
    }
}

function Get-ADSFPermissionCollectionRecord {
    <#
    .SYNOPSIS
        Collection Permissions : propriétaire et ACE dangereuses des comptes, groupes, ordinateurs, OU, conteneurs, GPO et objets sensibles.
    .DESCRIPTION
        Produit aussi un enregistrement PermissionFilter (version du filtre, identités ignorées,
        attributs et droits retenus avec leurs GUID) et un enregistrement ClassDefault par classe
        (descripteur par défaut du schéma). Un objet sans ACE retenue, dont le propriétaire est une
        identité ignorée et dont l'héritage est actif, n'est pas enregistré. Un objet dont le
        descripteur est illisible passe la collection en Partial.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $reference = Get-ADSFPermissionReference -State $State
    $domainSid = [string]$State.DomainSid
    $forestRootSid = [string]$State.ForestRootSid
    if ([string]::IsNullOrEmpty($forestRootSid)) {
        $forestRootSid = $domainSid
    }
    # Les ACE des identités Tier 0 par définition (SYSTEM, contrôleurs de domaine de l'entreprise,
    # Administrateurs et opérateurs intégrés, Admins du domaine, de l'entreprise et du schéma,
    # contrôleurs de domaine, administrateurs de clés) ne sont pas gardées : leurs droits n'ouvrent
    # aucun chemin vers le Tier 0. Sans ce filtre, les ACE héritées par défaut (Opérateurs de
    # compte, Administrateurs de clés) se répètent sur chaque objet. Le volume du snapshot reste
    # ainsi proportionnel aux délégations réelles. SELF, CREATOR OWNER et CREATOR GROUP sont aussi
    # écartés : un droit d'un objet sur lui-même n'ouvre aucun chemin (SELF peut par défaut écrire
    # sa délégation RBCD et, pour un ordinateur, son SPN), et le propriétaire est relevé à part.
    $skipSid = @('S-1-5-10', 'S-1-3-0', 'S-1-3-1', 'S-1-5-18', 'S-1-5-9', 'S-1-5-32-544', 'S-1-5-32-548', 'S-1-5-32-549', 'S-1-5-32-550', 'S-1-5-32-551',
        ('{0}-512' -f $domainSid), ('{0}-516' -f $domainSid), ('{0}-526' -f $domainSid),
        ('{0}-518' -f $forestRootSid), ('{0}-519' -f $forestRootSid), ('{0}-527' -f $forestRootSid))
    New-ADSFInventoryRecord -State $State -Type 'PermissionFilter' -Id 'filter' -Data ([ordered]@{
            Version        = $script:PermissionFilterVersion
            SkippedSids    = @($skipSid)
            Attributes     = @(Get-ADSFSortedList -InputObject @($reference.Attributes.Values))
            ExtendedRights = @(Get-ADSFSortedList -InputObject @($reference.ExtendedRights.Values))
            Confidential   = @(Get-ADSFSortedList -InputObject @($reference.Confidential.Values))
            Guids          = @(Get-ADSFSortedList -InputObject @($reference.Names.Keys | ForEach-Object -Process { '{0}={1}' -f $_, $reference.Names[$_] }))
        })
    foreach ($class in @(Get-ADSFSortedList -InputObject @($reference.Classes.Keys))) {
        $entry = $reference.Classes[$class]
        $defaults = ConvertTo-ADSFPermissionData -Sddl ([string]$entry.Sddl) -Reference $reference -DomainSid $domainSid -ForestRootSid $forestRootSid -SkipSid $skipSid
        New-ADSFInventoryRecord -State $State -Type 'ClassDefault' -Id $class -Data ([ordered]@{
                Class = $class
                Guid  = $entry.Guid
                Aces  = $defaults.Aces
            })
    }

    $properties = @('objectGUID', 'objectSid', 'nTSecurityDescriptor')
    $classFilter = '(|(objectClass=user)(objectClass=group)(objectClass=organizationalUnit)(objectClass=container)(objectClass=groupPolicyContainer)(objectClass=domainDNS))'
    $searches = [System.Collections.Generic.List[object]]::new()
    foreach ($base in Get-ADSFInventorySearchBase -State $State) {
        $searches.Add(@{ Base = $base; Scope = 'Subtree'; Filter = $classFilter })
    }
    $searches.Add(@{ Base = $State.DomainDN; Scope = 'Base'; Filter = '(objectClass=*)' })
    $searches.Add(@{ Base = ('CN=AdminSDHolder,CN=System,{0}' -f $State.DomainDN); Scope = 'Base'; Filter = '(objectClass=*)' })
    $searches.Add(@{ Base = ('CN=Policies,CN=System,{0}' -f $State.DomainDN); Scope = 'OneLevel'; Filter = '(objectClass=groupPolicyContainer)' })
    if (-not [string]::IsNullOrEmpty($State.DomainControllersContainer)) {
        $searches.Add(@{ Base = $State.DomainControllersContainer; Scope = 'Subtree'; Filter = '(objectClass=*)' })
    }
    if (@($State.ScopeOUs).Count -gt 0) {
        $searches.Add(@{ Base = $State.DomainDN; Scope = 'Subtree'; Filter = '(adminCount=1)' })
        $sidFilter = (@($State.WellKnown.Keys | Sort-Object | ForEach-Object -Process { '(objectSid={0})' -f $_ }) -join '')
        $searches.Add(@{ Base = $State.DomainDN; Scope = 'Subtree'; Filter = ('(|{0})' -f $sidFilter) })
    }

    $seen = @{}
    $unreadable = 0
    # Beaucoup d'objets portent exactement le même descripteur : il n'est décodé qu'une fois.
    $parsedSddl = @{}
    foreach ($search in $searches) {
        foreach ($item in Get-ADSFInventoryObject -SearchBase $search.Base -SearchScope $search.Scope -LDAPFilter $search.Filter -Properties $properties -Server $State.Server) {
            $dn = [string](Get-ADSFRawValue -InputObject $item -Name 'DistinguishedName')
            $guid = ConvertTo-ADSFGuidString -Value (Get-ADSFRawValue -InputObject $item -Name 'objectGUID')
            $key = $guid
            if ([string]::IsNullOrEmpty($key)) {
                $key = $dn.ToLowerInvariant()
            }
            if ($seen.ContainsKey($key)) {
                continue
            }
            $seen[$key] = $true
            $sddl = ConvertTo-ADSFSddl -Value (Get-ADSFRawValue -InputObject $item -Name 'nTSecurityDescriptor')
            if ([string]::IsNullOrEmpty($sddl)) {
                $unreadable++
                continue
            }
            $data = [ordered]@{
                DistinguishedName = $dn
                ObjectGuid        = $guid
                Sid               = [string](ConvertTo-ADSFSnapshotValue -Value (Get-ADSFRawValue -InputObject $item -Name 'objectSid'))
                ObjectClass       = [string](Get-ADSFRawValue -InputObject $item -Name 'ObjectClass')
            }
            if ([string]::IsNullOrEmpty($data.Sid)) {
                $data.Sid = $null
            }
            $permission = $parsedSddl[$sddl]
            if ($null -eq $permission) {
                $permission = ConvertTo-ADSFPermissionData -Sddl $sddl -Reference $reference -DomainSid $domainSid -ForestRootSid $forestRootSid -SkipSid $skipSid
                $parsedSddl[$sddl] = $permission
            }
            # Objet sans rien à signaler (aucune ACE retenue, propriétaire de confiance, héritage
            # actif) : pas d'enregistrement. Le graphe le traite comme un objet ordinaire.
            if (@($permission.Aces).Count -eq 0 -and $skipSid -contains [string]$permission.Owner -and -not $permission.DaclProtected) {
                continue
            }
            foreach ($name in $permission.Keys) {
                $data[$name] = $permission[$name]
            }
            New-ADSFInventoryRecord -State $State -Type 'Permission' -Id $key -Data $data
        }
    }
    if ($unreadable -gt 0) {
        $State.Partial = $script:Strings.PermissionsUnreadable -f $unreadable
    }
}

function Get-ADSFTier0HintCollectionRecord {
    <#
    .SYNOPSIS
        Collection Tier0Hints : indices d'actifs Tier 0 hors AD (AD CS, Entra Connect, Cloud Sync, AD FS, Configuration Manager, Exchange).
    .DESCRIPTION
        Une base absente (pas d'AD CS, pas d'AD FS...) ne donne aucun indice, sans erreur. La
        description des seuls comptes MSOL_ est lue, pour en extraire le nom du serveur
        Entra Connect ; elle n'est pas conservée.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $searches = @(
        @{ Kind = 'CertificationAuthority'; Base = ('CN=Enrollment Services,CN=Public Key Services,CN=Services,{0}' -f $State.ConfigNC); Scope = 'OneLevel'; Filter = '(objectClass=pKIEnrollmentService)'; Properties = @('objectGUID', 'dNSHostName') }
        @{ Kind = 'EntraConnectAccount'; Base = $State.DomainDN; Scope = 'Subtree'; Filter = '(&(objectCategory=person)(sAMAccountName=MSOL_*))'; Properties = @('objectGUID', 'objectSid', 'sAMAccountName', 'description') }
        @{ Kind = 'EntraSsoAccount'; Base = $State.DomainDN; Scope = 'Subtree'; Filter = '(&(objectCategory=computer)(sAMAccountName=AZUREADSSOACC$))'; Properties = @('objectGUID', 'objectSid', 'sAMAccountName', 'pwdLastSet') }
        @{ Kind = 'CloudSyncAccount'; Base = $State.DomainDN; Scope = 'Subtree'; Filter = '(&(objectClass=msDS-GroupManagedServiceAccount)(sAMAccountName=provAgentgMSA*))'; Properties = @('objectGUID', 'objectSid', 'sAMAccountName') }
        @{ Kind = 'AdfsContainer'; Base = ('CN=ADFS,CN=Microsoft,CN=Program Data,{0}' -f $State.DomainDN); Scope = 'Base'; Filter = '(objectClass=*)'; Properties = @('objectGUID') }
        @{ Kind = 'ConfigMgrContainer'; Base = ('CN=System Management,CN=System,{0}' -f $State.DomainDN); Scope = 'Base'; Filter = '(objectClass=*)'; Properties = @('objectGUID') }
        @{ Kind = 'ExchangeGroup'; Base = $State.DomainDN; Scope = 'Subtree'; Filter = '(&(objectCategory=group)(|(sAMAccountName=Exchange Windows Permissions)(sAMAccountName=Exchange Trusted Subsystem)))'; Properties = @('objectGUID', 'objectSid', 'sAMAccountName') }
    )
    foreach ($search in $searches) {
        $items = @()
        try {
            $items = @(Get-ADSFInventoryObject -SearchBase $search.Base -SearchScope $search.Scope -LDAPFilter $search.Filter -Properties $search.Properties -Server $State.Server)
        }
        catch {
            # Base absente : aucun indice de ce type.
            $items = @()
        }
        foreach ($item in $items) {
            $dn = [string](Get-ADSFRawValue -InputObject $item -Name 'DistinguishedName')
            $guid = ConvertTo-ADSFGuidString -Value (Get-ADSFRawValue -InputObject $item -Name 'objectGUID')
            $name = [string](Get-ADSFRawScalar -InputObject $item -Name 'sAMAccountName')
            if ([string]::IsNullOrEmpty($name)) {
                $name = [string](Get-ADSFRawValue -InputObject $item -Name 'Name')
            }
            $server = $null
            $passwordLastSet = $null
            switch ($search.Kind) {
                'CertificationAuthority' { $server = [string](Get-ADSFRawScalar -InputObject $item -Name 'dNSHostName') }
                'EntraConnectAccount' {
                    $match = [regex]::Match([string](Get-ADSFRawScalar -InputObject $item -Name 'description'), '(?i)running on computer\s+(?<server>[A-Za-z0-9._-]+)')
                    if ($match.Success) { $server = $match.Groups['server'].Value }
                }
                'EntraSsoAccount' { $passwordLastSet = ConvertFrom-ADSFFileTime -Value (Get-ADSFRawScalar -InputObject $item -Name 'pwdLastSet') }
            }
            $sid = [string](ConvertTo-ADSFSnapshotValue -Value (Get-ADSFRawValue -InputObject $item -Name 'objectSid'))
            if ([string]::IsNullOrEmpty($sid)) { $sid = $null }
            if ([string]::IsNullOrEmpty($server)) { $server = $null }
            $id = '{0}:{1}' -f $search.Kind, $guid
            New-ADSFInventoryRecord -State $State -Type 'Tier0Hint' -Id $id -Data ([ordered]@{
                    Kind              = $search.Kind
                    Name              = $name
                    DistinguishedName = $dn
                    ObjectGuid        = $guid
                    Sid               = $sid
                    ServerName        = $server
                    PasswordLastSet   = $passwordLastSet
                })
        }
    }
}
