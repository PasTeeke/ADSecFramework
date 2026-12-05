# Détections de la catégorie ACL : chemins de contrôle vers le Tier 0, droits de réplication,
# AdminSDHolder, propriétaires et héritage de GPO bloqué. Toutes lisent le graphe calculé sur
# le snapshot (Graph.ps1), sauf ACL-006.

function Get-ADSFRuleGraph {
    <#
    .SYNOPSIS
        Graphe des chemins de contrôle pour une règle, ou marqueur NotEvaluated si le snapshot ne porte pas le filtre de permissions attendu.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index
    )

    if (@(Get-ADSFIndexRecord -Index $Index -Type 'PermissionFilter').Count -eq 0) {
        return (New-ADSFRuleNotEvaluated -Cause $script:Strings.PermissionFilterMissing)
    }
    return (New-ADSFControlGraph -Index $Index)
}

function Get-ADSFGraphNodeName {
    <#
    .SYNOPSIS
        Nom lisible du nœud d'un SID (nom du compte, nom bien connu ou SID).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Graph,

        [AllowEmptyString()]
        [string]$Key
    )

    if (-not [string]::IsNullOrEmpty($Key) -and $Graph.Nodes.ContainsKey($Key)) {
        return [string]$Graph.Nodes[$Key].Name
    }
    return $Key
}

function Test-ADSFAclControlPath {
    <#
    .SYNOPSIS
        ADSF-ACL-001 : identités hors Tier 0 qui ont un chemin de contrôle vers un actif Tier 0 (une par identité d'entrée, chemin le plus court).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Parameters', Justification = 'Signature commune des fonctions de détection.')]
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Parameters
    )

    $graph = Get-ADSFRuleGraph -Index $Index
    if ($graph -isnot [hashtable]) {
        return $graph
    }
    foreach ($path in Get-ADSFGraphPath -Index $Index -Graph $graph) {
        $detail = $path.Explanation
        if ($null -ne $path.MemberCount -and $path.MemberCount -gt 0) {
            $detail = $script:Strings.DetailPathMembers -f $detail, $path.MemberCount
        }
        New-ADSFRuleItem -Object ([pscustomobject]@{ Name = $path.Principal; DistinguishedName = $path.DistinguishedName; Sid = $path.Sid }) -Detail $detail
    }
}

function Test-ADSFAclReplicationRight {
    <#
    .SYNOPSIS
        ADSF-ACL-002 : identités hors Tier 0 qui détiennent les deux droits de réplication des secrets (DCSync) sur le domaine.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Parameters', Justification = 'Signature commune des fonctions de détection.')]
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Parameters
    )

    $graph = Get-ADSFRuleGraph -Index $Index
    if ($graph -isnot [hashtable]) {
        return $graph
    }
    foreach ($edge in @($graph.Edges | Where-Object -FilterScript { $_.Kind -eq 'DCSync' } | Sort-Object -Property From)) {
        if ($graph.Tier0.ContainsKey($edge.From)) {
            continue
        }
        $node = $graph.Nodes[$edge.From]
        $detail = $script:Strings.DetailReplication -f $graph.Nodes[$edge.To].Name
        if (-not [string]::IsNullOrEmpty($edge.Detail)) {
            $detail = '{0} ({1})' -f $detail, $edge.Detail
        }
        New-ADSFRuleItem -Object ([pscustomobject]@{ Name = $node.Name; DistinguishedName = $node.DistinguishedName; Sid = $node.Sid }) -Detail $detail
    }
}

function Test-ADSFAclAdminSdHolder {
    <#
    .SYNOPSIS
        ADSF-ACL-003 : ACE dangereuses d'identités hors Tier 0 sur AdminSDHolder (recopiées toutes les heures sur les comptes protégés).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Parameters', Justification = 'Signature commune des fonctions de détection.')]
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Parameters
    )

    $graph = Get-ADSFRuleGraph -Index $Index
    if ($graph -isnot [hashtable]) {
        return $graph
    }
    $holderDn = ('CN=AdminSDHolder,CN=System,{0}' -f $Index.DomainDN)
    foreach ($permission in Get-ADSFIndexRecord -Index $Index -Type 'Permission') {
        if (-not [string]::Equals([string]$permission.DistinguishedName, $holderDn, [System.StringComparison]::OrdinalIgnoreCase)) {
            continue
        }
        foreach ($ace in @($permission.Aces)) {
            if ([string]$ace.Kind -ne 'Allow' -or $ace.InheritOnly -eq $true) { continue }
            $key = Get-ADSFGraphSidNode -Graph $graph -Index $Index -Sid ([string]$ace.Sid)
            if ($null -eq $key -or $graph.Tier0.ContainsKey($key)) { continue }
            $rights = @($ace.Rights) -join ', '
            if (-not [string]::IsNullOrEmpty([string]$ace.ObjectTypeName)) {
                $rights = '{0} ({1})' -f $rights, $ace.ObjectTypeName
            }
            $node = $graph.Nodes[$key]
            New-ADSFRuleItem -Object ([pscustomobject]@{ Name = $node.Name; DistinguishedName = $node.DistinguishedName; Sid = $node.Sid }) -Detail ($script:Strings.DetailAdminSdHolderAce -f $rights)
        }
    }
}

function Test-ADSFAclTier0Owner {
    <#
    .SYNOPSIS
        ADSF-ACL-004 : actifs Tier 0 dont le propriétaire est une identité hors Tier 0.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Parameters', Justification = 'Signature commune des fonctions de détection.')]
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Parameters
    )

    $graph = Get-ADSFRuleGraph -Index $Index
    if ($graph -isnot [hashtable]) {
        return $graph
    }
    foreach ($permission in @(Get-ADSFIndexRecord -Index $Index -Type 'Permission' | Sort-Object -Property DistinguishedName)) {
        $key = ([string]$permission.DistinguishedName).ToLowerInvariant()
        if (-not $graph.Tier0.ContainsKey($key)) { continue }
        $owner = Get-ADSFGraphSidNode -Graph $graph -Index $Index -Sid ([string]$permission.Owner)
        if ($null -eq $owner -or $graph.Tier0.ContainsKey($owner)) { continue }
        $node = $graph.Nodes[$key]
        New-ADSFRuleItem -Object ([pscustomobject]@{ Name = $node.Name; DistinguishedName = $node.DistinguishedName; Sid = $node.Sid }) -Detail ($script:Strings.DetailTier0Owner -f (Get-ADSFGraphNodeName -Graph $graph -Key $owner), $node.Tier0Reason)
    }
}

function Test-ADSFAclBlockedInheritance {
    <#
    .SYNOPSIS
        ADSF-ACL-006 : OU à l'héritage des GPO bloqué qui contiennent des comptes privilégiés.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Parameters', Justification = 'Signature commune des fonctions de détection.')]
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Parameters
    )

    $privileged = Get-ADSFPrivilegedAccount -Index $Index
    foreach ($ou in @(Get-ADSFIndexRecord -Index $Index -Type 'OrganizationalUnit' | Sort-Object -Property DistinguishedName)) {
        if ($ou.BlockInheritance -ne $true) { continue }
        $suffix = ',' + ([string]$ou.DistinguishedName).ToLowerInvariant()
        $inside = @($privileged.Keys | Where-Object -FilterScript { $_.EndsWith($suffix) } | Sort-Object)
        if ($inside.Count -eq 0) { continue }
        $names = @($inside | Select-Object -First 5 | ForEach-Object -Process { [string]$privileged[$_].Entry.Data.SamAccountName }) -join ', '
        New-ADSFRuleItem -Object $ou -Detail ($script:Strings.DetailBlockedInheritance -f $inside.Count, $names)
    }
}
