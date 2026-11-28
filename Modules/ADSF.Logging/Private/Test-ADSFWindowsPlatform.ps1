function Test-ADSFWindowsPlatform {
    <#
    .SYNOPSIS
        Indique si le processus tourne sous Windows (compatible PowerShell 5.1 et 7).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    return ([System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT)
}
