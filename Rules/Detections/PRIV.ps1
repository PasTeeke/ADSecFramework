# Détections de la catégorie PRIV : groupes d'administration et comptes privilégiés.
# Chaque fonction reçoit l'index du snapshot et les paramètres de la règle, et renvoie les
# objets en écart (New-ADSFRuleItem) ou un marqueur NotApplicable / NotEvaluated.

function Get-ADSFPrivilegedUser {
    <#
    .SYNOPSIS
        Comptes utilisateurs privilégiés activés : objets Data / Groups (clés des groupes qui donnent le privilège).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index
    )

    $privileged = Get-ADSFPrivilegedAccount -Index $Index
    foreach ($dn in @(Get-ADSFSortedList -InputObject @($privileged.Keys))) {
        $entry = $privileged[$dn]
        if ($entry.Entry.Type -ne 'User' -or $entry.Entry.Data.Enabled -eq $false) {
            continue
        }
        [pscustomobject]@{ Data = $entry.Entry.Data; Groups = (@($entry.Groups) -join ', ') }
    }
}

function Get-ADSFGroupMemberItem {
    <#
    .SYNOPSIS
        Membres effectifs d'un groupe sous forme d'objets en écart ; NotApplicable ou NotEvaluated si le groupe manque.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [string]$Key,

        [Parameter(Mandatory)]
        [string]$Label
    )

    if (-not $Index.GroupByKey.ContainsKey($Key)) {
        if ($Key.StartsWith('F-') -and -not [string]::Equals($Index.Forest, $Index.Domain, [System.StringComparison]::OrdinalIgnoreCase)) {
            return (New-ADSFRuleNotApplicable -Cause ('{0} appartient au domaine racine de la forêt ({1}), hors du domaine collecté.' -f $Label, $Index.Forest))
        }
        return (New-ADSFRuleNotEvaluated -Cause ('Groupe {0} ({1}) absent du snapshot.' -f $Label, $Key))
    }
    $group = $Index.GroupByKey[$Key]
    foreach ($member in @(Get-ADSFEffectiveMember -Index $Index -Group $group)) {
        New-ADSFRuleItem -Object $member.Data -Detail ('Membre effectif de {0} ({1}).' -f $Label, $group.SamAccountName)
    }
}

function Test-ADSFPrivSchemaAdminGroup {
    <#
    .SYNOPSIS
        ADSF-PRIV-001 : membres effectifs de Schema Admins (F-518).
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

    Get-ADSFGroupMemberItem -Index $Index -Key 'F-518' -Label $script:Strings.GroupF518
}

function Test-ADSFPrivEnterpriseAdminGroup {
    <#
    .SYNOPSIS
        ADSF-PRIV-002 : membres effectifs d'Enterprise Admins (F-519).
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

    Get-ADSFGroupMemberItem -Index $Index -Key 'F-519' -Label $script:Strings.GroupF519
}

function Test-ADSFPrivDomainAdminCount {
    <#
    .SYNOPSIS
        ADSF-PRIV-003 : nombre de comptes membres effectifs de Domain Admins au-delà du seuil MaxDomainAdmins.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Parameters
    )

    if (-not $Index.GroupByKey.ContainsKey('D-512')) {
        return (New-ADSFRuleNotEvaluated -Cause ($script:Strings.GroupMissing -f $script:Strings.GroupD512, 'D-512'))
    }
    $maximum = [int]$Parameters['MaxDomainAdmins']
    $accounts = @(Get-ADSFEffectiveMember -Index $Index -Group $Index.GroupByKey['D-512'] |
            Where-Object -FilterScript { @('User', 'Computer', 'ServiceAccount', 'External') -contains $_.Type })
    if ($accounts.Count -le $maximum) {
        return
    }
    foreach ($member in $accounts) {
        New-ADSFRuleItem -Object $member.Data -Detail ($script:Strings.DetailDomainAdminCount -f $accounts.Count, $maximum)
    }
}

function Test-ADSFPrivOperatorGroup {
    <#
    .SYNOPSIS
        ADSF-PRIV-004 : membres effectifs des groupes Account, Server, Print et Backup Operators.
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

    $labels = [ordered]@{ 'B-548' = $script:Strings.GroupB548; 'B-549' = $script:Strings.GroupB549; 'B-550' = $script:Strings.GroupB550; 'B-551' = $script:Strings.GroupB551 }
    $found = 0
    foreach ($key in $labels.Keys) {
        if (-not $Index.GroupByKey.ContainsKey($key)) {
            continue
        }
        $found++
        foreach ($member in @(Get-ADSFEffectiveMember -Index $Index -Group $Index.GroupByKey[$key])) {
            New-ADSFRuleItem -Object $member.Data -Detail ('Membre effectif de {0}.' -f $labels[$key])
        }
    }
    if ($found -eq 0) {
        return (New-ADSFRuleNotEvaluated -Cause 'Aucun groupe opérateur (B-548 à B-551) dans le snapshot.')
    }
}

function Test-ADSFPrivDnsAdminGroup {
    <#
    .SYNOPSIS
        ADSF-PRIV-005 : membres effectifs du groupe DnsAdmins (repéré par son nom, son RID n'étant pas fixe).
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

    # Le nom DnsAdmins n'est pas traduit par Windows ; c'est le seul repère stable de ce groupe.
    $group = @(Get-ADSFIndexRecord -Index $Index -Type 'Group' | Where-Object -FilterScript { [string]::Equals([string]$_.SamAccountName, 'DnsAdmins', [System.StringComparison]::OrdinalIgnoreCase) })
    if ($group.Count -eq 0) {
        return (New-ADSFRuleNotApplicable -Cause 'Groupe DnsAdmins absent : rôle DNS non intégré à l''annuaire.')
    }
    foreach ($member in @(Get-ADSFEffectiveMember -Index $Index -Group $group[0])) {
        New-ADSFRuleItem -Object $member.Data -Detail 'Membre effectif de DnsAdmins.'
    }
}

function Test-ADSFPrivProtectedUserGroup {
    <#
    .SYNOPSIS
        ADSF-PRIV-006 : comptes utilisateurs privilégiés activés hors du groupe Protected Users (D-525).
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

    if (-not $Index.GroupByKey.ContainsKey('D-525')) {
        return (New-ADSFRuleNotEvaluated -Cause ($script:Strings.GroupMissingProtectedUsers -f $script:Strings.GroupD525))
    }
    $protected = @{}
    foreach ($member in @(Get-ADSFEffectiveMember -Index $Index -Group $Index.GroupByKey['D-525'])) {
        $protected[([string]$member.Data.DistinguishedName).ToLowerInvariant()] = $true
    }
    foreach ($user in @(Get-ADSFPrivilegedUser -Index $Index)) {
        if (-not $protected.ContainsKey(([string]$user.Data.DistinguishedName).ToLowerInvariant())) {
            New-ADSFRuleItem -Object $user.Data -Detail ($script:Strings.DetailOutsideProtectedUsers -f $user.Groups, $script:Strings.GroupD525)
        }
    }
}

function Test-ADSFPrivDelegable {
    <#
    .SYNOPSIS
        ADSF-PRIV-007 : comptes utilisateurs privilégiés activés sans l'indicateur NOT_DELEGATED.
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

    foreach ($user in @(Get-ADSFPrivilegedUser -Index $Index)) {
        if (-not (Test-ADSFUacFlag -Account $user.Data -Flag 'NOT_DELEGATED')) {
            New-ADSFRuleItem -Object $user.Data -Detail ('Privilégié par {0}, délégable.' -f $user.Groups)
        }
    }
}

function Test-ADSFPrivAdminCountOrphan {
    <#
    .SYNOPSIS
        ADSF-PRIV-008 : comptes et groupes avec adminCount=1 qui ne sont plus protégés par AdminSDHolder.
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

    # Groupes protégés par AdminSDHolder, en plus des groupes d'administration.
    $protectedKeys = @('D-512', 'D-516', 'D-521', 'D-526', 'F-518', 'F-519', 'F-527', 'B-544', 'B-548', 'B-549', 'B-550', 'B-551', 'B-552')
    $protectedDn = @{}
    foreach ($key in $protectedKeys) {
        if (-not $Index.GroupByKey.ContainsKey($key)) {
            continue
        }
        $group = $Index.GroupByKey[$key]
        $protectedDn[([string]$group.DistinguishedName).ToLowerInvariant()] = $true
        foreach ($member in @(Get-ADSFEffectiveMember -Index $Index -Group $group)) {
            $protectedDn[([string]$member.Data.DistinguishedName).ToLowerInvariant()] = $true
        }
    }
    $nested = Get-ADSFNestedPrivilegedGroup -Index $Index
    foreach ($type in @('User', 'Group')) {
        foreach ($record in @(Get-ADSFIndexRecord -Index $Index -Type $type)) {
            if ([string]$record.AdminCount -ne '1') {
                continue
            }
            if (@('D-500', 'D-502') -contains [string]$record.WellKnown) {
                continue
            }
            $dn = ([string]$record.DistinguishedName).ToLowerInvariant()
            if ($protectedDn.ContainsKey($dn) -or $nested.ContainsKey($dn)) {
                continue
            }
            New-ADSFRuleItem -Object $record -Detail 'adminCount=1 sans appartenance à un groupe protégé.'
        }
    }
}

function Test-ADSFPrivPasswordAge {
    <#
    .SYNOPSIS
        ADSF-PRIV-009 : comptes utilisateurs privilégiés activés dont le mot de passe dépasse AdminPasswordMaxAgeDays.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Parameters
    )

    $maximum = [int]$Parameters['AdminPasswordMaxAgeDays']
    foreach ($user in @(Get-ADSFPrivilegedUser -Index $Index)) {
        $age = Get-ADSFAgeDay -Index $Index -Timestamp $user.Data.PasswordLastSet
        if ($null -eq $age) {
            New-ADSFRuleItem -Object $user.Data -Detail 'Date du dernier changement de mot de passe inconnue (pwdLastSet vide).'
        }
        elseif ($age -gt $maximum) {
            New-ADSFRuleItem -Object $user.Data -Detail ('Mot de passe changé il y a {0} jours, seuil {1}.' -f $age, $maximum)
        }
    }
}

function Test-ADSFPrivGroupLoop {
    <#
    .SYNOPSIS
        ADSF-PRIV-010 : boucles d'imbrication de groupes.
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

    foreach ($loop in @(Get-ADSFGroupLoop -Index $Index)) {
        New-ADSFRuleItem -Object $loop.Group -Detail ('Boucle : {0}.' -f (@($loop.Path) -join ' -> '))
    }
}
