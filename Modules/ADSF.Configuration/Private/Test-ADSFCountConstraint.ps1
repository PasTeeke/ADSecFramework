function Test-ADSFCountConstraint {
    <#
    .SYNOPSIS
        Applique les contraintes MinCount et MaxCount à une liste.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [int]$Count,

        [Parameter(Mandatory)]
        [hashtable]$Schema,

        [Parameter(Mandatory)]
        [string]$Label,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]]$Issues
    )

    $code = 'ADSF.CFG.002'
    if ($Schema.ContainsKey('MinCount') -and $Count -lt [int]$Schema['MinCount']) {
        $Issues.Add((New-ADSFValidationIssue -Path $Label -Message ($script:Strings.TooFewItems -f $Schema['MinCount']) -Code $code))
    }
    if ($Schema.ContainsKey('MaxCount') -and $Count -gt [int]$Schema['MaxCount']) {
        $Issues.Add((New-ADSFValidationIssue -Path $Label -Message ($script:Strings.TooManyItems -f $Schema['MaxCount']) -Code $code))
    }
}
