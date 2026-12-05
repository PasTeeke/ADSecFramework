# Détections de la catégorie DC : contrôleurs de domaine. DC-004 à DC-006 sont de niveau hôte
# (lot 3b) et n'ont pas de fonction ici.

# Fin du support étendu Microsoft (UTC), relevée sur learn.microsoft.com/lifecycle le 2026-12-05.
# Les versions antérieures à 2008 R2 sont hors support depuis plus longtemps encore.
$script:WindowsServerEndOfSupport = @{
    '2008 R2' = '2020-01-15T06:59:59Z'
    '2012'    = '2023-10-11T06:59:59Z'
    '2012 R2' = '2023-10-11T06:59:59Z'
    '2016'    = '2027-01-13T06:59:59Z'
    '2019'    = '2029-01-10T06:59:59Z'
    '2022'    = '2031-10-15T06:59:59Z'
    '2025'    = '2034-11-15T06:59:59Z'
}

function Get-ADSFDcSupportState {
    <#
    .SYNOPSIS
        Pour chaque DC : version, date de fin du support étendu et nombre de jours restants à la date du snapshot.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index
    )

    foreach ($dc in @($Index.DomainController)) {
        $version = [string]$dc.WindowsServerVersion
        $end = $null
        $remaining = $null
        if ($script:WindowsServerEndOfSupport.ContainsKey($version)) {
            $end = [datetime]::ParseExact($script:WindowsServerEndOfSupport[$version], 'yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture,
                [System.Globalization.DateTimeStyles]::AdjustToUniversal -bor [System.Globalization.DateTimeStyles]::AssumeUniversal)
            $remaining = [math]::Floor(($end - $Index.ReferenceDate).TotalDays)
        }
        elseif ($version -eq '2008' -or ($null -ne $dc.OperatingSystemBuild -and [int]$dc.OperatingSystemBuild -gt 0 -and [int]$dc.OperatingSystemBuild -lt 7600)) {
            $remaining = -1
        }
        [pscustomobject]@{ Dc = $dc; Version = $version; End = $end; Remaining = $remaining }
    }
}

function Test-ADSFDcObsoleteSystem {
    <#
    .SYNOPSIS
        ADSF-DC-001 : DC dont la version de Windows Server est hors support étendu à la date du snapshot.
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

    $states = @(Get-ADSFDcSupportState -Index $Index)
    if ($states.Count -eq 0) {
        return (New-ADSFRuleNotEvaluated -Cause 'Aucun DC dans la topologie du snapshot.')
    }
    if (@($states | Where-Object -FilterScript { $null -ne $_.Remaining }).Count -eq 0) {
        return (New-ADSFRuleNotEvaluated -Cause 'Version de Windows Server inconnue pour tous les DC.')
    }
    foreach ($state in $states) {
        if ($null -ne $state.Remaining -and $state.Remaining -lt 0) {
            $detail = 'Windows Server {0}, hors support étendu' -f $state.Version
            if ($null -ne $state.End) {
                $detail += (' depuis le {0}' -f $state.End.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture))
            }
            New-ADSFRuleItem -Object $state.Dc -Detail ($detail + '.')
        }
    }
}

function Test-ADSFDcEndOfSupport {
    <#
    .SYNOPSIS
        ADSF-DC-002 : DC dont le support étendu se termine dans moins de EndOfSupportWarningDays jours.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Parameters
    )

    $warning = [int]$Parameters['EndOfSupportWarningDays']
    $states = @(Get-ADSFDcSupportState -Index $Index)
    if ($states.Count -eq 0) {
        return (New-ADSFRuleNotEvaluated -Cause 'Aucun DC dans la topologie du snapshot.')
    }
    foreach ($state in $states) {
        if ($null -ne $state.End -and $state.Remaining -ge 0 -and $state.Remaining -lt $warning) {
            New-ADSFRuleItem -Object $state.Dc -Detail ('Windows Server {0}, fin du support étendu le {1} ({2} jours).' -f $state.Version, $state.End.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture), $state.Remaining)
        }
    }
}

function Test-ADSFDcOutsideOu {
    <#
    .SYNOPSIS
        ADSF-DC-003 : comptes ordinateurs de DC hors de l'OU des contrôleurs de domaine.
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

    if ($null -eq $Index.DomainRecord -or [string]::IsNullOrEmpty([string]$Index.DomainRecord.DomainControllersContainer)) {
        return (New-ADSFRuleNotEvaluated -Cause $script:Strings.DcContainerUnknown)
    }
    $suffix = ',' + ([string]$Index.DomainRecord.DomainControllersContainer)
    foreach ($computer in @(Get-ADSFIndexRecord -Index $Index -Type 'Computer')) {
        if ((Test-ADSFDomainController -Account $computer) -and -not ([string]$computer.DistinguishedName).EndsWith($suffix, [System.StringComparison]::OrdinalIgnoreCase)) {
            New-ADSFRuleItem -Object $computer -Detail $script:Strings.DetailDcOutsideOu
        }
    }
}
