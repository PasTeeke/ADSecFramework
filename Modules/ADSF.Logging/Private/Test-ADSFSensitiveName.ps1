function Test-ADSFSensitiveName {
    <#
    .SYNOPSIS
        Indique si un nom de clé désigne une donnée secrète à masquer dans le journal.
    .DESCRIPTION
        Une clé est sensible si son nom contient Password, Passwd, Pwd, Secret, Credential,
        Token ou Key, sauf si elle figure dans la liste des attributs AD connus et non secrets
        (tokenGroups, msDS-KeyVersionNumber...).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [AllowEmptyString()]
        [string]$Name
    )

    if ([string]::IsNullOrEmpty($Name)) {
        return $false
    }
    foreach ($allowed in $script:SensitiveNameAllowList) {
        if ([string]::Equals($Name, $allowed, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $false
        }
    }
    return ($Name -match $script:SensitiveNamePattern)
}
