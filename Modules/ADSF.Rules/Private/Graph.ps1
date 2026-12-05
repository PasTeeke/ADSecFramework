# Graphe des chemins de contrôle (lot 3a). Un arc A -> B signifie « A peut prendre le contrôle
# de B, ou agit avec les droits de B » (appartenance). Le graphe est construit à partir du
# snapshot seul : appartenance aux groupes, ACE dangereuses et propriétaires (collection
# permissions), héritage des conteneurs, portée des GPO, délégations et lecture des mots de
# passe gMSA. Un parcours en largeur inversé, depuis les actifs Tier 0, donne pour chaque
# objet exposé le chemin le plus court vers le Tier 0.
#
# Limites connues, rappelées dans les fiches : l'héritage bloqué des GPO n'est pas pris en
# compte (approche prudente : chemin signalé), les ACL des dossiers SYSVOL ne sont pas lues,
# un refus n'annule que l'autorisation de la même identité sur le même objet. L'écriture de
# gPLink n'ouvre pas de chemin : elle suppose de contrôler déjà une GPO, ce que le graphe ne
# présume pas (création de GPO réservée par défaut à Group Policy Creator Owners).

# Identités qui ne sont jamais la source d'un chemin : SELF, CREATOR OWNER, PRINCIPAL SELF.
$script:GraphIgnoredSids = @('S-1-5-10', 'S-1-3-0', 'S-1-3-1')
# Groupes bien connus traités comme actifs Tier 0 en plus des groupes d'administration :
# contrôleurs de domaine, contrôleurs en lecture seule, administrateurs clés.
$script:GraphTier0GroupKeys = @('D-516', 'D-521', 'F-498', 'D-526', 'F-527', 'F-519', 'F-518')
$script:GraphTier0FixedSids = @('S-1-5-18', 'S-1-5-9', 'S-1-5-32-544')
# Classes et leurs classes parentes (une ACE limitée à « user » s'applique aux ordinateurs).
$script:GraphClassChain = @{
    'user'                            = @('user')
    'inetOrgPerson'                   = @('inetOrgPerson', 'user')
    'computer'                        = @('computer', 'user')
    'msDS-GroupManagedServiceAccount' = @('msDS-GroupManagedServiceAccount', 'computer', 'user')
    'msDS-ManagedServiceAccount'      = @('msDS-ManagedServiceAccount', 'computer', 'user')
    'group'                           = @('group')
    'organizationalUnit'              = @('organizationalUnit')
    'container'                       = @('container')
    'groupPolicyContainer'            = @('groupPolicyContainer', 'container')
    'domainDNS'                       = @('domainDNS')
}
# Types de nœuds qui représentent une identité (source possible d'un chemin).
$script:GraphPrincipalTypes = @('User', 'Computer', 'ServiceAccount', 'Group', 'External')

function Get-ADSFGraphNodeKey {
    <#
    .SYNOPSIS
        Clé d'un nœud : DN en minuscules pour un objet du snapshot, SID sinon.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [AllowEmptyString()]
        [string]$Sid,

        [AllowEmptyString()]
        [string]$DistinguishedName
    )

    if (-not [string]::IsNullOrEmpty($Sid) -and $Index.BySid.ContainsKey($Sid)) {
        return ([string]$Index.BySid[$Sid].Data.DistinguishedName).ToLowerInvariant()
    }
    if (-not [string]::IsNullOrEmpty($DistinguishedName)) {
        $foreign = Get-ADSFForeignSidFromDn -DistinguishedName $DistinguishedName
        if ($null -ne $foreign) {
            return (Get-ADSFGraphNodeKey -Index $Index -Sid $foreign)
        }
        return $DistinguishedName.ToLowerInvariant()
    }
    if (-not [string]::IsNullOrEmpty($Sid)) {
        return $Sid.ToUpperInvariant()
    }
    return $null
}

function Add-ADSFGraphNode {
    <#
    .SYNOPSIS
        Ajoute un nœud au graphe s'il n'existe pas ; renvoie sa clé.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Graph,

        [Parameter(Mandatory)]
        [string]$Key,

        [Parameter(Mandatory)]
        [string]$Type,

        [AllowEmptyString()]
        [string]$Name,

        [AllowEmptyString()]
        [string]$DistinguishedName,

        [AllowEmptyString()]
        [string]$Sid
    )

    if (-not $Graph.Nodes.ContainsKey($Key)) {
        if ([string]::IsNullOrEmpty($Name)) {
            $Name = $DistinguishedName
            if ([string]::IsNullOrEmpty($Name)) {
                $Name = $Sid
            }
            if ([string]::IsNullOrEmpty($Name)) {
                $Name = $Key
            }
        }
        $Graph.Nodes[$Key] = [pscustomobject]@{ Key = $Key; Type = $Type; Name = $Name; DistinguishedName = $DistinguishedName; Sid = $Sid; Tier0 = $false; Tier0Reason = $null }
    }
    return $Key
}

function Get-ADSFGraphSidNode {
    <#
    .SYNOPSIS
        Clé du nœud d'une identité désignée par son SID (créé comme External s'il est absent du snapshot) ; $null pour une identité ignorée.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Graph,

        [Parameter(Mandatory)]
        [hashtable]$Index,

        [AllowEmptyString()]
        [string]$Sid
    )

    if ([string]::IsNullOrEmpty($Sid) -or $script:GraphIgnoredSids -contains $Sid) {
        return $null
    }
    $key = Get-ADSFGraphNodeKey -Index $Index -Sid $Sid
    if (-not $Graph.Nodes.ContainsKey($key)) {
        $name = $Sid
        if ($Graph.WellKnownNames.ContainsKey($Sid)) {
            $name = $Graph.WellKnownNames[$Sid]
        }
        $null = Add-ADSFGraphNode -Graph $Graph -Key $key -Type 'External' -Name $name -Sid $Sid
    }
    return $key
}

function Add-ADSFGraphEdge {
    <#
    .SYNOPSIS
        Ajoute un arc From -> To (une seule fois par couple et par nature).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Graph,

        [AllowEmptyString()]
        [string]$From,

        [AllowEmptyString()]
        [string]$To,

        [Parameter(Mandatory)]
        [string]$Kind,

        [AllowEmptyString()]
        [string]$Detail
    )

    if ([string]::IsNullOrEmpty($From) -or [string]::IsNullOrEmpty($To) -or $From -eq $To) {
        return
    }
    $signature = '{0}|{1}|{2}' -f $From, $To, $Kind
    if ($Graph.EdgeSet.ContainsKey($signature)) {
        return
    }
    $Graph.EdgeSet[$signature] = $true
    $edge = [pscustomobject]@{ From = $From; To = $To; Kind = $Kind; Detail = $Detail }
    $Graph.Edges.Add($edge)
    if (-not $Graph.Incoming.ContainsKey($To)) {
        $Graph.Incoming[$To] = [System.Collections.Generic.List[object]]::new()
    }
    $Graph.Incoming[$To].Add($edge)
}

function Get-ADSFParentDn {
    <#
    .SYNOPSIS
        DN du parent (minuscules), en tenant compte des virgules échappées ; $null à la racine.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowEmptyString()]
        [string]$DistinguishedName
    )

    $match = [regex]::Match($DistinguishedName, '^(?:[^,\\]|\\.)+,(?<parent>.+)$')
    if (-not $match.Success) {
        return $null
    }
    return $match.Groups['parent'].Value.ToLowerInvariant()
}

function Get-ADSFAceEdgeKind {
    <#
    .SYNOPSIS
        Nature de l'arc donné par une ACE autorisée sur un objet d'une classe, $null si elle ne donne pas le contrôle.
    .DESCRIPTION
        Renvoie aussi 'DCSync:Changes' / 'DCSync:All' pour les droits de réplication sur la
        racine du domaine (il faut les deux pour un DCSync) et 'GpLink' pour l'écriture de
        gPLink (contrôle de la portée de l'OU).
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [object]$Ace,

        [AllowEmptyString()]
        [string]$ObjectClass
    )

    $kinds = [System.Collections.Generic.List[string]]::new()
    $rights = @($Ace.Rights)
    $name = [string]$Ace.ObjectTypeName
    $isAccount = @('user', 'inetOrgPerson', 'computer', 'msDS-GroupManagedServiceAccount', 'msDS-ManagedServiceAccount') -contains $ObjectClass
    foreach ($right in @('GenericAll', 'WriteDacl', 'WriteOwner', 'GenericWrite')) {
        if ($rights -contains $right) {
            $kinds.Add($right)
        }
    }
    if ($rights -contains 'WriteProperty') {
        switch ($name) {
            '' { $kinds.Add('WriteAllProperties') }
            'member' { if ($ObjectClass -eq 'group') { $kinds.Add('AddMember') } }
            'msDS-KeyCredentialLink' { if ($isAccount) { $kinds.Add('ShadowCredentials') } }
            'msDS-AllowedToActOnBehalfOfOtherIdentity' { if ($isAccount) { $kinds.Add('WriteRbcd') } }
            'servicePrincipalName' { if ($isAccount) { $kinds.Add('WriteSpn') } }
            'scriptPath' { if ($isAccount) { $kinds.Add('WriteScriptPath') } }
            'gPCFileSysPath' { if ($ObjectClass -eq 'groupPolicyContainer') { $kinds.Add('WriteGpoPath') } }
            'gPLink' { if (@('organizationalUnit', 'domainDNS') -contains $ObjectClass) { $kinds.Add('GpLink') } }
        }
    }
    if ($rights -contains 'Self' -and $ObjectClass -eq 'group' -and ($name -eq '' -or $name -eq 'member')) {
        $kinds.Add('AddSelf')
    }
    if ($rights -contains 'ExtendedRight') {
        switch ($name) {
            '' {
                if ($isAccount) { $kinds.Add('ForceChangePassword') }
                if ($ObjectClass -eq 'domainDNS') { $kinds.Add('DCSync:Changes'); $kinds.Add('DCSync:All') }
            }
            'User-Force-Change-Password' { if ($isAccount) { $kinds.Add('ForceChangePassword') } }
            'DS-Replication-Get-Changes' { if ($ObjectClass -eq 'domainDNS') { $kinds.Add('DCSync:Changes') } }
            'DS-Replication-Get-Changes-All' { if ($ObjectClass -eq 'domainDNS') { $kinds.Add('DCSync:All') } }
        }
    }
    if ($rights -contains 'ReadConfidential' -and @('computer') -contains $ObjectClass) {
        $kinds.Add('ReadConfidential')
    }
    return $kinds.ToArray()
}

function Get-ADSFGraphTrustee {
    <#
    .SYNOPSIS
        Identités autorisées par une SDDL (RBCD, lecteurs du mot de passe gMSA) : SID des ACE d'autorisation.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [AllowEmptyString()]
        [string]$Sddl,

        [AllowEmptyString()]
        [string]$DomainSid,

        [AllowEmptyString()]
        [string]$ForestRootSid
    )

    if ([string]::IsNullOrEmpty($Sddl)) {
        return @()
    }
    $parsed = ConvertFrom-ADSFSddlString -Sddl $Sddl -DomainSid $DomainSid -ForestRootSid $ForestRootSid
    $sids = [System.Collections.Generic.List[string]]::new()
    foreach ($ace in @($parsed.Aces)) {
        if (@('A', 'OA') -contains [string]$ace.Type -and -not $sids.Contains([string]$ace.Sid)) {
            $sids.Add([string]$ace.Sid)
        }
    }
    return $sids.ToArray()
}

function New-ADSFControlGraph {
    <#
    .SYNOPSIS
        Construit le graphe des chemins de contrôle d'un snapshot indexé et calcule les chemins vers le Tier 0.
    .DESCRIPTION
        Le résultat (mis en cache dans l'index pour un même jeu d'actifs supplémentaires) contient
        Nodes, Edges, Incoming, Tier0 (clés des actifs Tier 0), Next (arc suivant vers le
        Tier 0 pour chaque nœud exposé) et Distance. Available est faux si la collection
        permissions manque : seuls l'appartenance, les délégations et les GPO sont alors
        connus, et les règles qui en dépendent ne sont pas évaluées.
    .PARAMETER AdditionalTier0
        DN ou SID d'objets à traiter comme Tier 0 en plus de ceux reconnus (Tier0Assets du client).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit un objet en mémoire.')]
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [string[]]$AdditionalTier0 = @()
    )

    if (@($AdditionalTier0).Count -eq 0 -and $Index.ContainsKey('AdditionalTier0')) {
        $AdditionalTier0 = @($Index.AdditionalTier0)
    }
    $cacheKey = 'graph:' + ((@($AdditionalTier0) | ForEach-Object -Process { ([string]$_).ToLowerInvariant() } | Sort-Object) -join '|')
    if ($Index.Cache.ContainsKey($cacheKey)) {
        return $Index.Cache[$cacheKey]
    }

    $graph = @{
        Nodes          = @{}
        Edges          = [System.Collections.Generic.List[object]]::new()
        EdgeSet        = @{}
        Incoming       = @{}
        Tier0          = @{}
        Next           = @{}
        Distance       = @{}
        WellKnownNames = @{}
        Available      = $Index.ByType.ContainsKey('Permission') -or $Index.ByType.ContainsKey('PermissionFilter')
        FilterVersion  = $null
        Unresolved     = [System.Collections.Generic.List[string]]::new()
        UnresolvedHint = [System.Collections.Generic.List[string]]::new()
        Assets         = [System.Collections.Generic.List[object]]::new()
    }
    $domainSid = [string]$Index.DomainSid
    $forestRootSid = $domainSid
    $filter = @(Get-ADSFIndexRecord -Index $Index -Type 'PermissionFilter')
    if ($filter.Count -gt 0) {
        $graph.FilterVersion = [string]$filter[0].Version
        foreach ($sid in @($filter[0].SkippedSids)) {
            if ([string]$sid -match '^(?<root>S-1-5-21-\d+-\d+-\d+)-519$') {
                $forestRootSid = $Matches['root']
            }
        }
    }
    foreach ($entry in @{ 'S-1-1-0' = 'IdentityWorld'; 'S-1-5-11' = 'IdentityAuthenticatedUsers'; 'S-1-5-7' = 'IdentityAnonymous'; 'S-1-5-18' = 'IdentitySystem'; 'S-1-5-9' = 'IdentityEnterpriseDcs'; 'S-1-5-32-544' = 'IdentityAdministrators' }.GetEnumerator()) {
        $graph.WellKnownNames[$entry.Key] = $script:Strings[$entry.Value]
    }

    # Nœuds : comptes et groupes, OU, GPO, racine du domaine, objets de la collection permissions.
    $typeOf = @{ User = 'User'; Computer = 'Computer'; ServiceAccount = 'ServiceAccount'; Group = 'Group' }
    foreach ($type in $typeOf.Keys) {
        foreach ($data in Get-ADSFIndexRecord -Index $Index -Type $type) {
            $dn = [string]$data.DistinguishedName
            if ([string]::IsNullOrEmpty($dn)) { continue }
            $null = Add-ADSFGraphNode -Graph $graph -Key $dn.ToLowerInvariant() -Type $typeOf[$type] -Name ([string]$data.SamAccountName) -DistinguishedName $dn -Sid ([string]$data.Sid)
        }
    }
    foreach ($data in Get-ADSFIndexRecord -Index $Index -Type 'OrganizationalUnit') {
        $dn = [string]$data.DistinguishedName
        $null = Add-ADSFGraphNode -Graph $graph -Key $dn.ToLowerInvariant() -Type 'OrganizationalUnit' -Name ([string]$data.Name) -DistinguishedName $dn
    }
    foreach ($data in Get-ADSFIndexRecord -Index $Index -Type 'GroupPolicy') {
        $dn = [string]$data.DistinguishedName
        if ([string]::IsNullOrEmpty($dn)) { continue }
        $null = Add-ADSFGraphNode -Graph $graph -Key $dn.ToLowerInvariant() -Type 'GroupPolicy' -Name ([string]$data.DisplayName) -DistinguishedName $dn
    }
    if (-not [string]::IsNullOrEmpty($Index.DomainDN)) {
        $null = Add-ADSFGraphNode -Graph $graph -Key $Index.DomainDN.ToLowerInvariant() -Type 'Domain' -Name $Index.Domain -DistinguishedName $Index.DomainDN
    }
    $permissions = @(Get-ADSFIndexRecord -Index $Index -Type 'Permission')
    $protected = @{}
    $classOf = @{}
    foreach ($data in $permissions) {
        $dn = [string]$data.DistinguishedName
        $key = $dn.ToLowerInvariant()
        $class = [string]$data.ObjectClass
        $classOf[$key] = $class
        if ($data.DaclProtected -eq $true) {
            $protected[$key] = $true
        }
        if (-not $graph.Nodes.ContainsKey($key)) {
            $nodeType = switch ($class) {
                'organizationalUnit' { 'OrganizationalUnit' }
                'groupPolicyContainer' { 'GroupPolicy' }
                'domainDNS' { 'Domain' }
                default { 'Container' }
            }
            $name = ($dn -split ',', 2)[0] -replace '^[A-Za-z]+=', ''
            $null = Add-ADSFGraphNode -Graph $graph -Key $key -Type $nodeType -Name $name -DistinguishedName $dn
        }
    }

    # Appartenance aux groupes (membres directs, groupe principal) et historique de SID.
    foreach ($group in Get-ADSFIndexRecord -Index $Index -Type 'Group') {
        $groupKey = ([string]$group.DistinguishedName).ToLowerInvariant()
        foreach ($memberDn in @($group.Members)) {
            if ([string]::IsNullOrEmpty([string]$memberDn)) { continue }
            $memberKey = Get-ADSFGraphNodeKey -Index $Index -DistinguishedName ([string]$memberDn)
            if (-not $graph.Nodes.ContainsKey($memberKey)) {
                $foreign = Get-ADSFForeignSidFromDn -DistinguishedName ([string]$memberDn)
                if ($null -ne $foreign) {
                    $memberKey = Get-ADSFGraphSidNode -Graph $graph -Index $Index -Sid $foreign
                }
                else {
                    $null = Add-ADSFGraphNode -Graph $graph -Key $memberKey -Type 'External' -DistinguishedName ([string]$memberDn)
                }
            }
            Add-ADSFGraphEdge -Graph $graph -From $memberKey -To $groupKey -Kind 'MemberOf'
        }
        $rid = ([string]$group.Sid -split '-')[-1]
        if ($Index.PrimaryMembers.ContainsKey($rid) -and ([string]$group.Sid).StartsWith($domainSid)) {
            foreach ($entry in $Index.PrimaryMembers[$rid]) {
                Add-ADSFGraphEdge -Graph $graph -From ([string]$entry.Data.DistinguishedName).ToLowerInvariant() -To $groupKey -Kind 'MemberOf' -Detail 'primaryGroupID'
            }
        }
    }
    foreach ($type in @('User', 'Computer', 'ServiceAccount', 'Group')) {
        foreach ($data in Get-ADSFIndexRecord -Index $Index -Type $type) {
            foreach ($sid in @($data.SidHistory)) {
                if ([string]::IsNullOrEmpty([string]$sid)) { continue }
                Add-ADSFGraphEdge -Graph $graph -From ([string]$data.DistinguishedName).ToLowerInvariant() -To (Get-ADSFGraphSidNode -Graph $graph -Index $Index -Sid ([string]$sid)) -Kind 'SidHistory'
            }
        }
    }

    # Délégations : RBCD posée, délégation contrainte, lecture du mot de passe gMSA.
    $hostKey = @{}
    foreach ($computer in Get-ADSFIndexRecord -Index $Index -Type 'Computer') {
        $key = ([string]$computer.DistinguishedName).ToLowerInvariant()
        if (-not [string]::IsNullOrEmpty([string]$computer.DnsHostName)) {
            $hostKey[([string]$computer.DnsHostName).ToLowerInvariant()] = $key
        }
        $short = ([string]$computer.SamAccountName).TrimEnd('$').ToLowerInvariant()
        if (-not [string]::IsNullOrEmpty($short) -and -not $hostKey.ContainsKey($short)) {
            $hostKey[$short] = $key
        }
        foreach ($sid in Get-ADSFGraphTrustee -Sddl ([string]$computer.AllowedToActOnBehalfSddl) -DomainSid $domainSid -ForestRootSid $forestRootSid) {
            Add-ADSFGraphEdge -Graph $graph -From (Get-ADSFGraphSidNode -Graph $graph -Index $Index -Sid $sid) -To $key -Kind 'AllowedToAct'
        }
    }
    foreach ($type in @('User', 'Computer', 'ServiceAccount')) {
        foreach ($data in Get-ADSFIndexRecord -Index $Index -Type $type) {
            $from = ([string]$data.DistinguishedName).ToLowerInvariant()
            foreach ($spn in @($data.AllowedToDelegateTo)) {
                $hostName = ((([string]$spn) -split '/')[1] -split ':')[0]
                if ([string]::IsNullOrEmpty($hostName)) { continue }
                $target = $hostKey[$hostName.ToLowerInvariant()]
                if ($null -eq $target) {
                    $target = $hostKey[($hostName -split '\.')[0].ToLowerInvariant()]
                }
                Add-ADSFGraphEdge -Graph $graph -From $from -To $target -Kind 'ConstrainedDelegation' -Detail ([string]$spn)
            }
            if ($type -eq 'ServiceAccount') {
                foreach ($sid in Get-ADSFGraphTrustee -Sddl ([string]$data.PasswordReadersSddl) -DomainSid $domainSid -ForestRootSid $forestRootSid) {
                    Add-ADSFGraphEdge -Graph $graph -From (Get-ADSFGraphSidNode -Graph $graph -Index $Index -Sid $sid) -To $from -Kind 'ReadGmsaPassword'
                }
            }
        }
    }

    # Héritage des conteneurs et portée des GPO. Le contrôle d'un conteneur donne celui de ses
    # enfants dont l'héritage est actif ; la portée d'une OU couvre ses comptes et ses sous-OU.
    $containerTypes = @('OrganizationalUnit', 'Container', 'Domain')
    foreach ($node in @($graph.Nodes.Values)) {
        if ([string]::IsNullOrEmpty($node.DistinguishedName)) { continue }
        $parent = Get-ADSFParentDn -DistinguishedName $node.DistinguishedName
        if ($null -eq $parent -or -not $graph.Nodes.ContainsKey($parent) -or $containerTypes -notcontains $graph.Nodes[$parent].Type) {
            continue
        }
        if (-not $protected.ContainsKey($node.Key)) {
            Add-ADSFGraphEdge -Graph $graph -From $parent -To $node.Key -Kind 'Contains'
        }
        $scope = 'scope:' + $parent
        if (@('User', 'Computer', 'ServiceAccount') -contains $node.Type) {
            $null = Add-ADSFGraphNode -Graph $graph -Key $scope -Type 'Scope' -Name ($script:Strings.GraphScope -f $graph.Nodes[$parent].Name) -DistinguishedName $graph.Nodes[$parent].DistinguishedName
            Add-ADSFGraphEdge -Graph $graph -From $scope -To $node.Key -Kind 'GpoApplies'
        }
        elseif ($containerTypes -contains $node.Type) {
            $null = Add-ADSFGraphNode -Graph $graph -Key $scope -Type 'Scope' -Name ($script:Strings.GraphScope -f $graph.Nodes[$parent].Name) -DistinguishedName $graph.Nodes[$parent].DistinguishedName
            $childScope = 'scope:' + $node.Key
            $null = Add-ADSFGraphNode -Graph $graph -Key $childScope -Type 'Scope' -Name ($script:Strings.GraphScope -f $node.Name) -DistinguishedName $node.DistinguishedName
            Add-ADSFGraphEdge -Graph $graph -From $scope -To $childScope -Kind 'GpoApplies'
        }
    }
    $gpoByGuid = @{}
    foreach ($data in Get-ADSFIndexRecord -Index $Index -Type 'GroupPolicy') {
        if ($null -ne $data.PSObject.Properties['Guid'] -and -not [string]::IsNullOrEmpty([string]$data.Guid)) {
            $gpoByGuid[([string]$data.Guid).ToLowerInvariant()] = ([string]$data.DistinguishedName).ToLowerInvariant()
        }
    }
    foreach ($link in Get-ADSFIndexRecord -Index $Index -Type 'GpoLink') {
        if ($link.Enabled -eq $false) { continue }
        $gpo = $null
        if ($null -ne $link.PSObject.Properties['GpoDistinguishedName'] -and -not [string]::IsNullOrEmpty([string]$link.GpoDistinguishedName)) {
            $gpo = ([string]$link.GpoDistinguishedName).ToLowerInvariant()
        }
        elseif ($null -ne $link.PSObject.Properties['GpoGuid'] -and $gpoByGuid.ContainsKey(([string]$link.GpoGuid).ToLowerInvariant())) {
            $gpo = $gpoByGuid[([string]$link.GpoGuid).ToLowerInvariant()]
        }
        if ($null -eq $gpo) { continue }
        $scope = 'scope:' + ([string]$link.ContainerDistinguishedName).ToLowerInvariant()
        if ($graph.Nodes.ContainsKey($gpo) -and $graph.Nodes.ContainsKey($scope)) {
            Add-ADSFGraphEdge -Graph $graph -From $gpo -To $scope -Kind 'GpoLink'
        }
    }

    # ACE et propriétaires. Les ACE du descripteur par défaut de la classe (non héritées) sont
    # attendues ; un refus annule l'autorisation de la même identité pour le même droit.
    $defaults = @{}
    foreach ($class in Get-ADSFIndexRecord -Index $Index -Type 'ClassDefault') {
        $set = @{}
        foreach ($ace in @($class.Aces)) {
            $set[('{0}|{1}|{2}|{3}' -f $ace.Kind, $ace.Sid, $ace.Mask, $ace.ObjectType)] = $true
        }
        $defaults[[string]$class.Class] = @{ Guid = [string]$class.Guid; Aces = $set }
    }
    $classGuid = @{}
    foreach ($name in $defaults.Keys) {
        $classGuid[$name] = $defaults[$name].Guid
    }
    $replication = @{ Changes = @{}; All = @{} }
    foreach ($data in $permissions) {
        $key = ([string]$data.DistinguishedName).ToLowerInvariant()
        $class = [string]$data.ObjectClass
        $chain = @($class)
        if ($script:GraphClassChain.ContainsKey($class)) {
            $chain = $script:GraphClassChain[$class]
        }
        $chainGuids = @($chain | Where-Object -FilterScript { $classGuid.ContainsKey($_) } | ForEach-Object -Process { $classGuid[$_] })
        $owner = [string]$data.Owner
        Add-ADSFGraphEdge -Graph $graph -From (Get-ADSFGraphSidNode -Graph $graph -Index $Index -Sid $owner) -To $key -Kind 'Owner'
        $denied = @{}
        foreach ($ace in @($data.Aces)) {
            if ([string]$ace.Kind -eq 'Deny') {
                # Refus sans type d'objet : couvre toutes les autorisations de ce droit (clé « * »).
                $typeName = [string]$ace.ObjectTypeName
                if ([string]::IsNullOrEmpty($typeName)) {
                    $typeName = '*'
                }
                foreach ($right in @($ace.Rights)) {
                    $denied[('{0}|{1}|{2}' -f $ace.Sid, $right, $typeName)] = $true
                }
            }
        }
        foreach ($ace in @($data.Aces)) {
            if ([string]$ace.Kind -ne 'Allow' -or $ace.InheritOnly -eq $true) { continue }
            if (-not [string]::IsNullOrEmpty([string]$ace.InheritedObjectType) -and $chainGuids -notcontains [string]$ace.InheritedObjectType) { continue }
            if ($ace.Inherited -ne $true -and $defaults.ContainsKey($class) -and $defaults[$class].Aces.ContainsKey(('{0}|{1}|{2}|{3}' -f $ace.Kind, $ace.Sid, $ace.Mask, $ace.ObjectType))) { continue }
            $allowedRights = @($ace.Rights | Where-Object -FilterScript {
                    -not $denied.ContainsKey(('{0}|{1}|*' -f $ace.Sid, $_)) -and
                    -not $denied.ContainsKey(('{0}|{1}|{2}' -f $ace.Sid, $_, [string]$ace.ObjectTypeName))
                })
            if ($allowedRights.Count -eq 0) { continue }
            $effective = [pscustomobject]@{ Rights = $allowedRights; ObjectTypeName = $ace.ObjectTypeName }
            $from = Get-ADSFGraphSidNode -Graph $graph -Index $Index -Sid ([string]$ace.Sid)
            if ($null -eq $from) { continue }
            foreach ($kind in Get-ADSFAceEdgeKind -Ace $effective -ObjectClass $class) {
                switch ($kind) {
                    'DCSync:Changes' { $replication.Changes[$from] = $key }
                    'DCSync:All' { $replication.All[$from] = $key }
                    'GpLink' { }
                    default {
                        $detail = $null
                        if (-not [string]::IsNullOrEmpty([string]$ace.ObjectTypeName)) { $detail = [string]$ace.ObjectTypeName }
                        Add-ADSFGraphEdge -Graph $graph -From $from -To $key -Kind $kind -Detail $detail
                    }
                }
            }
        }
    }

    # DCSync : il faut les deux droits de réplication, détenus directement ou par appartenance.
    $memberClosure = {
        param($Start)
        $seen = @{ $Start = $true }
        $queue = [System.Collections.Generic.Queue[string]]::new()
        $queue.Enqueue($Start)
        while ($queue.Count -gt 0) {
            $current = $queue.Dequeue()
            if (-not $graph.Incoming.ContainsKey($current)) { continue }
            foreach ($edge in $graph.Incoming[$current]) {
                if (@('MemberOf', 'SidHistory') -contains $edge.Kind -and -not $seen.ContainsKey($edge.From)) {
                    $seen[$edge.From] = $true
                    $queue.Enqueue($edge.From)
                }
            }
        }
        return $seen
    }
    $changesReach = @{}
    foreach ($holder in $replication.Changes.Keys) {
        foreach ($node in (& $memberClosure $holder).Keys) { $changesReach[$node] = $replication.Changes[$holder] }
    }
    $direct = @{}
    foreach ($holder in $replication.All.Keys) {
        if ($replication.Changes.ContainsKey($holder)) {
            Add-ADSFGraphEdge -Graph $graph -From $holder -To $replication.All[$holder] -Kind 'DCSync'
            $direct[$holder] = $true
        }
    }
    foreach ($holder in $replication.All.Keys) {
        if ($direct.ContainsKey($holder)) { continue }
        foreach ($node in (& $memberClosure $holder).Keys) {
            if ($changesReach.ContainsKey($node) -and -not $direct.ContainsKey($node)) {
                $covered = $false
                foreach ($other in $direct.Keys) {
                    if ((& $memberClosure $other).ContainsKey($node)) { $covered = $true; break }
                }
                if (-not $covered) {
                    Add-ADSFGraphEdge -Graph $graph -From $node -To $replication.All[$holder] -Kind 'DCSync' -Detail $script:Strings.GraphDcSyncCumulated
                }
            }
        }
    }

    # Actifs Tier 0.
    $markTier0 = {
        param([string]$Key, [string]$Reason)
        if (-not [string]::IsNullOrEmpty($Key) -and $graph.Nodes.ContainsKey($Key) -and -not $graph.Tier0.ContainsKey($Key)) {
            $graph.Tier0[$Key] = $Reason
            $graph.Nodes[$Key].Tier0 = $true
            $graph.Nodes[$Key].Tier0Reason = $Reason
        }
    }
    if (-not [string]::IsNullOrEmpty($Index.DomainDN)) {
        & $markTier0 $Index.DomainDN.ToLowerInvariant() $script:Strings.Tier0DomainRoot
        & $markTier0 ('cn=adminsdholder,cn=system,{0}' -f $Index.DomainDN.ToLowerInvariant()) $script:Strings.Tier0AdminSdHolder
    }
    $dcContainer = $null
    if ($null -ne $Index.DomainRecord -and $null -ne $Index.DomainRecord.PSObject.Properties['DomainControllersContainer']) {
        $dcContainer = [string]$Index.DomainRecord.DomainControllersContainer
    }
    if (-not [string]::IsNullOrEmpty($dcContainer)) {
        & $markTier0 $dcContainer.ToLowerInvariant() $script:Strings.Tier0DcContainer
    }
    foreach ($computer in Get-ADSFIndexRecord -Index $Index -Type 'Computer') {
        if (Test-ADSFDomainController -Account $computer) {
            & $markTier0 ([string]$computer.DistinguishedName).ToLowerInvariant() $script:Strings.Tier0DomainController
        }
    }
    foreach ($sid in @((Get-ADSFTier0Sid -Index $Index).Keys) + $script:GraphTier0FixedSids) {
        $key = Get-ADSFGraphNodeKey -Index $Index -Sid ([string]$sid)
        if (-not $graph.Nodes.ContainsKey($key)) {
            $key = Get-ADSFGraphSidNode -Graph $graph -Index $Index -Sid ([string]$sid)
        }
        & $markTier0 $key $script:Strings.Tier0AdminIdentity
    }
    foreach ($groupKey in @($script:PrivilegedGroupKeys + $script:GraphTier0GroupKeys)) {
        if ($Index.GroupByKey.ContainsKey($groupKey)) {
            & $markTier0 ([string]$Index.GroupByKey[$groupKey].DistinguishedName).ToLowerInvariant() ($script:Strings.Tier0AdminGroup -f $groupKey)
        }
    }
    $privileged = Get-ADSFPrivilegedAccount -Index $Index
    foreach ($dn in $privileged.Keys) {
        & $markTier0 $dn $script:Strings.Tier0PrivilegedAccount
    }
    foreach ($dn in (Get-ADSFNestedPrivilegedGroup -Index $Index).Keys) {
        & $markTier0 $dn $script:Strings.Tier0NestedGroup
    }
    foreach ($hint in Get-ADSFIndexRecord -Index $Index -Type 'Tier0Hint') {
        $reason = switch ([string]$hint.Kind) {
            'CertificationAuthority' { $script:Strings.Tier0CertificationAuthority }
            'EntraConnectAccount' { $script:Strings.Tier0EntraConnectAccount }
            'EntraSsoAccount' { $script:Strings.Tier0EntraSsoAccount }
            'CloudSyncAccount' { $script:Strings.Tier0CloudSyncAccount }
            'ExchangeGroup' { $script:Strings.Tier0ExchangeGroup }
            default { $script:Strings.Tier0Hint }
        }
        $hintResolved = $false
        if (-not [string]::IsNullOrEmpty([string]$hint.Sid) -or $graph.Nodes.ContainsKey(([string]$hint.DistinguishedName).ToLowerInvariant())) {
            $hintKey = Get-ADSFGraphNodeKey -Index $Index -Sid ([string]$hint.Sid) -DistinguishedName ([string]$hint.DistinguishedName)
            & $markTier0 $hintKey $reason
            $hintResolved = (-not [string]::IsNullOrEmpty($hintKey) -and $graph.Nodes.ContainsKey($hintKey))
        }
        if ($hintResolved) {
            $graph.Assets.Add([ordered]@{ Name = [string]$hint.Name; Source = 'Detected'; Role = $reason; Resolved = $true })
        }
        $server = [string]$hint.ServerName
        if (-not [string]::IsNullOrEmpty($server) -and @('CertificationAuthority', 'EntraConnectAccount') -contains [string]$hint.Kind) {
            $serverKey = $hostKey[$server.ToLowerInvariant()]
            if ($null -eq $serverKey) {
                $serverKey = $hostKey[($server -split '\.')[0].ToLowerInvariant()]
            }
            if ($null -ne $serverKey) {
                $serverReason = $script:Strings.Tier0EntraConnectServer
                if ([string]$hint.Kind -eq 'CertificationAuthority') {
                    $serverReason = $script:Strings.Tier0CaServer
                }
                & $markTier0 $serverKey $serverReason
                $graph.Assets.Add([ordered]@{ Name = [string]$graph.Nodes[$serverKey].Name; Source = 'Detected'; Role = $serverReason; Resolved = $true })
            }
            else {
                $graph.UnresolvedHint.Add(('{0} ({1})' -f $server, $reason))
                $graph.Assets.Add([ordered]@{ Name = $server; Source = 'Detected'; Role = $reason; Resolved = $false })
            }
        }
    }
    foreach ($asset in @($AdditionalTier0)) {
        $text = [string]$asset
        if ([string]::IsNullOrEmpty($text)) { continue }
        $key = $null
        if ($text -match '^S-1-') {
            $key = Get-ADSFGraphNodeKey -Index $Index -Sid $text
        }
        elseif ($graph.Nodes.ContainsKey($text.ToLowerInvariant())) {
            $key = $text.ToLowerInvariant()
        }
        else {
            $key = $hostKey[$text.ToLowerInvariant()]
        }
        if ($null -ne $key -and $graph.Nodes.ContainsKey($key)) {
            & $markTier0 $key $script:Strings.Tier0Declared
            $graph.Assets.Add([ordered]@{ Name = [string]$graph.Nodes[$key].Name; Source = 'Declared'; Role = $script:Strings.Tier0Declared; Resolved = $true })
        }
        else {
            $graph.Unresolved.Add($text)
            $graph.Assets.Add([ordered]@{ Name = $text; Source = 'Declared'; Role = $script:Strings.Tier0Declared; Resolved = $false })
        }
    }

    # Parcours en largeur inversé depuis les actifs Tier 0 : chemin le plus court pour chaque nœud.
    $queue = [System.Collections.Generic.Queue[string]]::new()
    foreach ($key in @(Get-ADSFSortedList -InputObject @($graph.Tier0.Keys))) {
        $graph.Distance[$key] = 0
        $queue.Enqueue($key)
    }
    while ($queue.Count -gt 0) {
        $current = $queue.Dequeue()
        if (-not $graph.Incoming.ContainsKey($current)) { continue }
        foreach ($edge in @($graph.Incoming[$current] | Sort-Object -Property From, Kind)) {
            if ($graph.Distance.ContainsKey($edge.From)) { continue }
            $graph.Distance[$edge.From] = $graph.Distance[$current] + 1
            $graph.Next[$edge.From] = $edge
            $queue.Enqueue($edge.From)
        }
    }
    $Index.Cache[$cacheKey] = $graph
    return $graph
}

function Get-ADSFGraphReach {
    <#
    .SYNOPSIS
        Parcours inversé depuis quelques cibles seulement : arc suivant vers ces cibles pour chaque objet qui les atteint sans passer par un autre actif Tier 0.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Graph,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Target
    )

    $next = @{}
    $seen = @{}
    $queue = [System.Collections.Generic.Queue[string]]::new()
    foreach ($key in $Target) {
        $seen[$key] = $true
        $queue.Enqueue($key)
    }
    while ($queue.Count -gt 0) {
        $current = $queue.Dequeue()
        if (-not $Graph.Incoming.ContainsKey($current)) { continue }
        foreach ($edge in @($Graph.Incoming[$current] | Sort-Object -Property From, Kind)) {
            if ($seen.ContainsKey($edge.From)) { continue }
            $seen[$edge.From] = $true
            if ($Graph.Tier0.ContainsKey($edge.From)) { continue }
            $next[$edge.From] = $edge
            $queue.Enqueue($edge.From)
        }
    }
    return $next
}

function Get-ADSFGraphPath {
    <#
    .SYNOPSIS
        Chemins vers le Tier 0 des identités d'entrée : objets qui détiennent eux-mêmes un droit (pas seulement par appartenance).
    .DESCRIPTION
        Une identité qui n'atteint le Tier 0 que parce qu'elle est membre d'un groupe exposé
        n'est pas listée : le groupe l'est, avec son nombre de membres effectifs.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Graph,

        [hashtable]$Next
    )

    if ($null -eq $Next) {
        $Next = $Graph.Next
    }
    foreach ($key in @(Get-ADSFSortedList -InputObject @($Next.Keys))) {
        $node = $Graph.Nodes[$key]
        if ($script:GraphPrincipalTypes -notcontains $node.Type -or $node.Tier0) { continue }
        $first = $Next[$key]
        if (@('MemberOf', 'SidHistory') -contains $first.Kind) { continue }
        $steps = [System.Collections.Generic.List[object]]::new()
        $current = $key
        while ($Next.ContainsKey($current)) {
            $edge = $Next[$current]
            $steps.Add([pscustomobject]@{ From = $Graph.Nodes[$edge.From].Name; Kind = $edge.Kind; Detail = $edge.Detail; To = $Graph.Nodes[$edge.To].Name; ToDistinguishedName = $Graph.Nodes[$edge.To].DistinguishedName })
            $current = $edge.To
        }
        $target = $Graph.Nodes[$current]
        $memberCount = $null
        if ($node.Type -eq 'Group' -and $Index.ByDn.ContainsKey($key)) {
            $memberCount = @(Get-ADSFEffectiveMember -Index $Index -Group $Index.ByDn[$key].Data).Count
        }
        $text = ($steps | ForEach-Object -Process {
                $label = $_.Kind
                if (-not [string]::IsNullOrEmpty($_.Detail)) { $label = '{0} ({1})' -f $_.Kind, $_.Detail }
                '-[{0}]-> {1}' -f $label, $_.To
            }) -join ' '
        $sentences = foreach ($step in $steps) {
            $format = $script:Strings[('Edge' + $step.Kind)]
            if ([string]::IsNullOrEmpty($format)) { $format = '{0} -> {1}' }
            $format -f $step.From, $step.To
        }
        $explanation = $script:Strings.PathExplanation -f (@($sentences) -join $script:Strings.PathSeparator), $target.Name, $target.Tier0Reason
        [pscustomobject]@{
            PSTypeName        = 'ADSF.ControlPath'
            Principal         = $node.Name
            PrincipalType     = $node.Type
            DistinguishedName = $node.DistinguishedName
            Sid               = $node.Sid
            MemberCount       = $memberCount
            FirstRight        = $first.Kind
            Target            = $target.Name
            TargetReason      = $target.Tier0Reason
            Hops              = $steps.Count
            Steps             = $steps.ToArray()
            Path              = ('{0} {1}' -f $node.Name, $text)
            Explanation       = $explanation
        }
    }
}

function Export-ADSFControlGraph {
    <#
    .SYNOPSIS
        Écrit le sous-graphe utile (actifs Tier 0, objets exposés, arcs entre eux) dans un fichier JSON.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Graph,

        [Parameter(Mandatory)]
        [string]$Path
    )

    $nodes = [System.Collections.Generic.List[object]]::new()
    foreach ($key in @(Get-ADSFSortedList -InputObject @($Graph.Distance.Keys))) {
        $node = $Graph.Nodes[$key]
        $nodes.Add([ordered]@{
                Key               = $node.Key
                Type              = $node.Type
                Name              = $node.Name
                DistinguishedName = $node.DistinguishedName
                Sid               = $node.Sid
                Tier0             = $node.Tier0
                Tier0Reason       = $node.Tier0Reason
                Distance          = $Graph.Distance[$key]
            })
    }
    $edges = [System.Collections.Generic.List[object]]::new()
    foreach ($edge in $Graph.Edges) {
        if ($Graph.Distance.ContainsKey($edge.From) -and $Graph.Distance.ContainsKey($edge.To) -and -not $Graph.Tier0.ContainsKey($edge.From)) {
            $edges.Add([ordered]@{ From = $edge.From; To = $edge.To; Kind = $edge.Kind; Detail = $edge.Detail; Shortest = ($Graph.Next.ContainsKey($edge.From) -and $Graph.Next[$edge.From] -eq $edge) })
        }
    }
    $paths = [System.Collections.Generic.List[object]]::new()
    foreach ($controlPath in Get-ADSFGraphPath -Index $Index -Graph $Graph) {
        $paths.Add([ordered]@{
                Principal         = $controlPath.Principal
                PrincipalType     = $controlPath.PrincipalType
                DistinguishedName = $controlPath.DistinguishedName
                Sid               = $controlPath.Sid
                MemberCount       = $controlPath.MemberCount
                FirstRight        = $controlPath.FirstRight
                Target            = $controlPath.Target
                TargetReason      = $controlPath.TargetReason
                Hops              = $controlPath.Hops
                Path              = $controlPath.Path
                Explanation       = $controlPath.Explanation
                Steps             = @($controlPath.Steps | ForEach-Object -Process { [ordered]@{ Kind = $_.Kind; Detail = $_.Detail; To = $_.To } })
            })
    }
    $document = [ordered]@{
        SchemaVersion = '1.1'
        SnapshotId    = [string]$Index.SnapshotId
        FilterVersion = $Graph.FilterVersion
        Assets        = $Graph.Assets.ToArray()
        Paths         = $paths.ToArray()
        Nodes         = $nodes.ToArray()
        Edges         = $edges.ToArray()
    }
    $folder = Split-Path -Path $Path -Parent
    if (-not [string]::IsNullOrEmpty($folder) -and -not (Test-Path -LiteralPath $folder)) {
        $null = New-Item -Path $folder -ItemType Directory -Force -WhatIf:$false -Confirm:$false
    }
    [System.IO.File]::WriteAllText($Path, (ConvertTo-Json -InputObject $document -Depth 5 -Compress), $script:Utf8NoBom)
}
