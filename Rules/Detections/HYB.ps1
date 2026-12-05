# Détections de la catégorie HYB : identité hybride (Entra Connect, Entra Cloud Sync, SSO
# transparent). Sans indice de ces services dans le snapshot (collection tier0hints), elles
# sortent Non applicable.

function Get-ADSFHybridHint {
    <#
    .SYNOPSIS
        Indices d'actifs Tier 0 des types demandés (EntraConnectAccount, CloudSyncAccount, EntraSsoAccount).
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [string[]]$Kind
    )

    return @(Get-ADSFIndexRecord -Index $Index -Type 'Tier0Hint' | Where-Object -FilterScript { $Kind -contains [string]$_.Kind })
}

function Test-ADSFHybSyncServerExposure {
    <#
    .SYNOPSIS
        ADSF-HYB-001 : identités hors Tier 0 qui ont un chemin de contrôle vers le serveur Entra Connect ou vers un compte de synchronisation.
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

    $hints = @(Get-ADSFHybridHint -Index $Index -Kind @('EntraConnectAccount', 'CloudSyncAccount'))
    if ($hints.Count -eq 0) {
        return (New-ADSFRuleNotApplicable -Cause $script:Strings.HybridSyncMissing)
    }
    $graph = Get-ADSFRuleGraph -Index $Index
    if ($graph -isnot [hashtable]) {
        return $graph
    }
    $targets = [System.Collections.Generic.List[string]]::new()
    foreach ($node in $graph.Nodes.Values) {
        if ($node.Tier0 -and ($node.Tier0Reason -eq $script:Strings.Tier0EntraConnectAccount -or $node.Tier0Reason -eq $script:Strings.Tier0CloudSyncAccount -or
                $node.Tier0Reason -eq $script:Strings.Tier0EntraConnectServer)) {
            $targets.Add($node.Key)
        }
    }
    $next = Get-ADSFGraphReach -Graph $graph -Target $targets.ToArray()
    $paths = @(Get-ADSFGraphPath -Index $Index -Graph $graph -Next $next)
    $serverUnknown = @($graph.UnresolvedHint | Where-Object -FilterScript { $_ -like ('*' + $script:Strings.Tier0EntraConnectAccount + '*') })
    if ($paths.Count -eq 0 -and $serverUnknown.Count -gt 0) {
        return (New-ADSFRuleNotEvaluated -Cause ($script:Strings.HybridServerUnknown -f ($serverUnknown -join ', ')))
    }
    foreach ($path in $paths) {
        New-ADSFRuleItem -Object ([pscustomobject]@{ Name = $path.Principal; DistinguishedName = $path.DistinguishedName; Sid = $path.Sid }) -Detail $path.Explanation
    }
}

function Test-ADSFHybSyncReplication {
    <#
    .SYNOPSIS
        ADSF-HYB-002 : comptes de synchronisation (MSOL_, provAgentgMSA) qui détiennent les droits de réplication des secrets.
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

    $hints = @(Get-ADSFHybridHint -Index $Index -Kind @('EntraConnectAccount', 'CloudSyncAccount'))
    if ($hints.Count -eq 0) {
        return (New-ADSFRuleNotApplicable -Cause $script:Strings.HybridSyncMissing)
    }
    $graph = Get-ADSFRuleGraph -Index $Index
    if ($graph -isnot [hashtable]) {
        return $graph
    }
    $dcsync = @{}
    foreach ($edge in $graph.Edges) {
        if ($edge.Kind -eq 'DCSync') {
            $dcsync[$edge.From] = $true
        }
    }
    foreach ($hint in @($hints | Sort-Object -Property Name)) {
        $key = Get-ADSFGraphNodeKey -Index $Index -Sid ([string]$hint.Sid) -DistinguishedName ([string]$hint.DistinguishedName)
        if ($null -ne $key -and $dcsync.ContainsKey($key)) {
            New-ADSFRuleItem -Object ([pscustomobject]@{ Name = $hint.Name; DistinguishedName = $hint.DistinguishedName; Sid = $hint.Sid }) -Detail $script:Strings.DetailSyncReplication
        }
    }
}

function Test-ADSFHybSsoKeyAge {
    <#
    .SYNOPSIS
        ADSF-HYB-003 : clé Kerberos du compte AZUREADSSOACC plus ancienne que SsoKeyMaxAgeDays.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Parameters
    )

    $hints = @(Get-ADSFHybridHint -Index $Index -Kind @('EntraSsoAccount'))
    if ($hints.Count -eq 0) {
        return (New-ADSFRuleNotApplicable -Cause $script:Strings.HybridSsoMissing)
    }
    $limit = [int]$Parameters['SsoKeyMaxAgeDays']
    foreach ($hint in $hints) {
        $age = Get-ADSFAgeDay -Index $Index -Timestamp $hint.PasswordLastSet
        if ($null -eq $age -or $age -gt $limit) {
            $detail = $script:Strings.DetailSsoKeyUnknown
            if ($null -ne $age) {
                $detail = $script:Strings.DetailSsoKeyAge -f $age, $limit
            }
            New-ADSFRuleItem -Object ([pscustomobject]@{ Name = $hint.Name; DistinguishedName = $hint.DistinguishedName; Sid = $hint.Sid }) -Detail $detail
        }
    }
}
