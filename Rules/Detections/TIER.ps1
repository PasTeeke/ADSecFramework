# Détections de la catégorie TIER : séparation des tiers. Elles demandent un modèle de tiering
# déclaré (lot 5) : en attendant, elles sortent Non applicable, quel que soit l'annuaire.

function Get-ADSFTierModelMarker {
    <#
    .SYNOPSIS
        Marqueur NotApplicable tant qu'aucun modèle de tiering n'est déclaré pour le client.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index
    )

    if (-not $Index.ContainsKey('TierModel') -or $null -eq $Index.TierModel) {
        return (New-ADSFRuleNotApplicable -Cause $script:Strings.TierModelMissing)
    }
    return (New-ADSFRuleNotEvaluated -Cause $script:Strings.TierModelNotSupported)
}

function Test-ADSFTierAdminOutsideOu {
    <#
    .SYNOPSIS
        ADSF-TIER-001 : comptes d'administration du Tier 0 hors de l'OU du Tier 0 (modèle de tiering requis).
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

    Get-ADSFTierModelMarker -Index $Index
}

function Test-ADSFTierCrossNesting {
    <#
    .SYNOPSIS
        ADSF-TIER-002 : groupe d'un tier imbriqué dans un groupe d'un autre tier (modèle de tiering requis).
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

    Get-ADSFTierModelMarker -Index $Index
}

function Test-ADSFTierLogonRestriction {
    <#
    .SYNOPSIS
        ADSF-TIER-003 : GPO de restriction d'ouverture de session par tier absentes ou non liées (modèle de tiering requis).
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

    Get-ADSFTierModelMarker -Index $Index
}
