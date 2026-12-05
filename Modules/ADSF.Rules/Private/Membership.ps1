# Appartenance effective aux groupes, calculée depuis les membres directs du snapshot :
# imbrication récursive, membres par groupe principal (primaryGroupID), principaux étrangers.
# Les boucles d'imbrication sont détectées sans bloquer le calcul.

# Groupes d'administration reconnus par clé de SID (voir Get-ADSFWellKnownSidMap).
$script:PrivilegedGroupKeys = @('D-512', 'F-518', 'F-519', 'B-544', 'B-548', 'B-549', 'B-550', 'B-551')
# Identités de confiance du Tier 0 (droits légitimes sur les objets sensibles).
$script:Tier0GroupKeys = @('D-512', 'F-518', 'F-519', 'B-544', 'D-516')
$script:Tier0FixedSids = @('S-1-5-18', 'S-1-5-9')

function Get-ADSFForeignSidFromDn {
    <#
    .SYNOPSIS
        SID d'un principal étranger à partir de son DN (CN=S-1-5-11,CN=ForeignSecurityPrincipals,...), $null sinon.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowEmptyString()]
        [string]$DistinguishedName
    )

    $match = [regex]::Match($DistinguishedName, '^(?i)CN=(?<sid>S-1-[0-9-]+),CN=ForeignSecurityPrincipals,')
    if ($match.Success) {
        return $match.Groups['sid'].Value
    }
    return $null
}

function Get-ADSFEffectiveMember {
    <#
    .SYNOPSIS
        Membres effectifs (non-groupes) d'un groupe : imbrication récursive et groupe principal.
    .DESCRIPTION
        Chaque membre est un objet Type / Data. Un DN absent du snapshot (autre domaine, hors
        périmètre, principal étranger) donne un membre de type External, avec le SID si le DN
        est celui d'un principal étranger. Le résultat est mis en cache dans l'index.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [object]$Group
    )

    $cacheKey = 'members:' + ([string]$Group.DistinguishedName).ToLowerInvariant()
    if ($Index.Cache.ContainsKey($cacheKey)) {
        return $Index.Cache[$cacheKey]
    }
    $members = [ordered]@{}
    $visited = @{}
    $pending = [System.Collections.Generic.Queue[object]]::new()
    $pending.Enqueue($Group)
    while ($pending.Count -gt 0) {
        $current = $pending.Dequeue()
        $currentKey = ([string]$current.DistinguishedName).ToLowerInvariant()
        if ($visited.ContainsKey($currentKey)) {
            continue
        }
        $visited[$currentKey] = $true
        foreach ($memberDn in @($current.Members)) {
            $key = ([string]$memberDn).ToLowerInvariant()
            if ($Index.ByDn.ContainsKey($key)) {
                $entry = $Index.ByDn[$key]
                if ($entry.Type -eq 'Group') {
                    $pending.Enqueue($entry.Data)
                }
                elseif (-not $members.Contains($key)) {
                    $members[$key] = $entry
                }
            }
            elseif (-not $members.Contains($key)) {
                $members[$key] = [pscustomobject]@{
                    Type = 'External'
                    Data = [pscustomobject]@{ DistinguishedName = [string]$memberDn; Sid = (Get-ADSFForeignSidFromDn -DistinguishedName ([string]$memberDn)); ObjectGuid = $null; SamAccountName = $null }
                }
            }
        }
        $sid = [string]$current.Sid
        if (-not [string]::IsNullOrEmpty($Index.DomainSid) -and $sid.StartsWith($Index.DomainSid + '-')) {
            $rid = $sid.Substring($Index.DomainSid.Length + 1)
            if ($Index.PrimaryMembers.ContainsKey($rid)) {
                foreach ($entry in $Index.PrimaryMembers[$rid]) {
                    $key = ([string]$entry.Data.DistinguishedName).ToLowerInvariant()
                    if (-not $members.Contains($key)) {
                        $members[$key] = $entry
                    }
                }
            }
        }
    }
    $result = @($members.Values)
    $Index.Cache[$cacheKey] = $result
    return $result
}

function Get-ADSFPrivilegedAccount {
    <#
    .SYNOPSIS
        Comptes privilégiés : membres effectifs des groupes d'administration, et compte RID 500.
    .DESCRIPTION
        Renvoie une table DN (minuscules) -> objet Entry (Type / Data) et Groups (clés des
        groupes d'administration qui donnent le privilège). Seuls les comptes (utilisateurs,
        ordinateurs, comptes de service gérés) sont retenus. Mis en cache dans l'index.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index
    )

    if ($Index.Cache.ContainsKey('privileged')) {
        return $Index.Cache['privileged']
    }
    $privileged = @{}
    foreach ($key in $script:PrivilegedGroupKeys) {
        if (-not $Index.GroupByKey.ContainsKey($key)) {
            continue
        }
        foreach ($member in Get-ADSFEffectiveMember -Index $Index -Group $Index.GroupByKey[$key]) {
            if (@('User', 'Computer', 'ServiceAccount') -notcontains $member.Type) {
                continue
            }
            $dn = ([string]$member.Data.DistinguishedName).ToLowerInvariant()
            if (-not $privileged.ContainsKey($dn)) {
                $privileged[$dn] = [pscustomobject]@{ Entry = $member; Groups = [System.Collections.Generic.List[string]]::new() }
            }
            if (-not $privileged[$dn].Groups.Contains($key)) {
                $privileged[$dn].Groups.Add($key)
            }
        }
    }
    foreach ($user in Get-ADSFIndexRecord -Index $Index -Type 'User') {
        if ([string]$user.WellKnown -eq 'D-500') {
            $dn = ([string]$user.DistinguishedName).ToLowerInvariant()
            if (-not $privileged.ContainsKey($dn)) {
                $privileged[$dn] = [pscustomobject]@{ Entry = [pscustomobject]@{ Type = 'User'; Data = $user }; Groups = [System.Collections.Generic.List[string]]::new() }
            }
            $privileged[$dn].Groups.Add('D-500')
        }
    }
    $Index.Cache['privileged'] = $privileged
    return $privileged
}

function Get-ADSFNestedPrivilegedGroup {
    <#
    .SYNOPSIS
        DN (minuscules) des groupes imbriqués, directement ou non, dans un groupe d'administration.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index
    )

    if ($Index.Cache.ContainsKey('nestedPrivileged')) {
        return $Index.Cache['nestedPrivileged']
    }
    $nested = @{}
    $pending = [System.Collections.Generic.Queue[object]]::new()
    foreach ($key in $script:PrivilegedGroupKeys) {
        if ($Index.GroupByKey.ContainsKey($key)) {
            $pending.Enqueue($Index.GroupByKey[$key])
        }
    }
    while ($pending.Count -gt 0) {
        $group = $pending.Dequeue()
        foreach ($memberDn in @($group.Members)) {
            $key = ([string]$memberDn).ToLowerInvariant()
            if ($Index.ByDn.ContainsKey($key) -and $Index.ByDn[$key].Type -eq 'Group' -and -not $nested.ContainsKey($key)) {
                $nested[$key] = $true
                $pending.Enqueue($Index.ByDn[$key].Data)
            }
        }
    }
    $Index.Cache['nestedPrivileged'] = $nested
    return $nested
}

function Get-ADSFGroupLoop {
    <#
    .SYNOPSIS
        Boucles d'imbrication de groupes : une entrée par boucle, avec la suite des groupes qui la forment.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index
    )

    $groups = @{}
    foreach ($group in Get-ADSFIndexRecord -Index $Index -Type 'Group') {
        $groups[([string]$group.DistinguishedName).ToLowerInvariant()] = $group
    }
    $state = @{}
    $loops = [System.Collections.Generic.List[object]]::new()
    $seenLoops = @{}
    foreach ($start in @(Get-ADSFSortedList -InputObject @($groups.Keys))) {
        if ($state.ContainsKey($start)) {
            continue
        }
        # Parcours en profondeur itératif : pile de (groupe, indice du prochain membre).
        $stack = [System.Collections.Generic.List[object]]::new()
        $stack.Add(@{ Key = $start; Next = 0 })
        $state[$start] = 'Open'
        while ($stack.Count -gt 0) {
            $frame = $stack[$stack.Count - 1]
            $members = @($groups[$frame.Key].Members | ForEach-Object -Process { ([string]$_).ToLowerInvariant() } | Where-Object -FilterScript { $groups.ContainsKey($_) })
            if ($frame.Next -ge $members.Count) {
                $state[$frame.Key] = 'Done'
                $stack.RemoveAt($stack.Count - 1)
                continue
            }
            $child = $members[$frame.Next]
            $frame.Next++
            if (-not $state.ContainsKey($child)) {
                $state[$child] = 'Open'
                $stack.Add(@{ Key = $child; Next = 0 })
            }
            elseif ($state[$child] -eq 'Open') {
                $path = [System.Collections.Generic.List[string]]::new()
                $collect = $false
                foreach ($item in $stack) {
                    if ($item.Key -eq $child) { $collect = $true }
                    if ($collect) { $path.Add([string]$groups[$item.Key].DistinguishedName) }
                }
                $signature = (@(Get-ADSFSortedList -InputObject $path.ToArray()) -join '|')
                if (-not $seenLoops.ContainsKey($signature)) {
                    $seenLoops[$signature] = $true
                    $loops.Add([pscustomobject]@{ Group = $groups[$child]; Path = $path.ToArray() })
                }
            }
        }
    }
    return $loops.ToArray()
}

function Get-ADSFTier0Sid {
    <#
    .SYNOPSIS
        SID des identités de confiance du Tier 0 : groupes d'administration, DC, SYSTEM, contrôleurs de l'entreprise, compte RID 500.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index
    )

    if ($Index.Cache.ContainsKey('tier0')) {
        return $Index.Cache['tier0']
    }
    $sids = @{}
    foreach ($sid in $script:Tier0FixedSids) {
        $sids[$sid] = $true
    }
    foreach ($key in $script:Tier0GroupKeys) {
        if ($Index.GroupByKey.ContainsKey($key)) {
            $sids[[string]$Index.GroupByKey[$key].Sid] = $true
        }
    }
    if (-not [string]::IsNullOrEmpty($Index.DomainSid)) {
        foreach ($rid in @('500', '512', '516')) {
            $sids[('{0}-{1}' -f $Index.DomainSid, $rid)] = $true
        }
    }
    $Index.Cache['tier0'] = $sids
    return $sids
}
