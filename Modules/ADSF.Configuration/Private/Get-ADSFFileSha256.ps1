function Get-ADSFFileSha256 {
    <#
    .SYNOPSIS
        Empreinte SHA-256 d'un fichier, en hexadécimal minuscule.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
