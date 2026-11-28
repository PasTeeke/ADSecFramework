function Get-ADSFUtcTimestamp {
    <#
    .SYNOPSIS
        Horodatage UTC au format canonique d'ADSF : yyyy-MM-ddTHH:mm:ss.fffZ.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [datetime]$Date = [datetime]::UtcNow
    )

    return $Date.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ', [System.Globalization.CultureInfo]::InvariantCulture)
}
