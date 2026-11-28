function Test-ADSFStringConstraint {
    <#
    .SYNOPSIS
        Applique les contraintes AllowedValues, Pattern, MinLength et MaxLength à une chaîne.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Value,

        [Parameter(Mandatory)]
        [hashtable]$Schema,

        [Parameter(Mandatory)]
        [string]$Label,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]]$Issues
    )

    $code = 'ADSF.CFG.002'
    if ($Schema.ContainsKey('AllowedValues')) {
        $allowed = @($Schema['AllowedValues'])
        if ($allowed -cnotcontains $Value) {
            $Issues.Add((New-ADSFValidationIssue -Path $Label -Message ($script:Strings.NotAllowed -f $Value, ($allowed -join ', ')) -Code $code))
        }
    }
    if ($Schema.ContainsKey('Pattern') -and -not [regex]::IsMatch($Value, [string]$Schema['Pattern'])) {
        $Issues.Add((New-ADSFValidationIssue -Path $Label -Message ($script:Strings.PatternMismatch -f $Value) -Code $code))
    }
    if ($Schema.ContainsKey('MinLength') -and $Value.Length -lt [int]$Schema['MinLength']) {
        $Issues.Add((New-ADSFValidationIssue -Path $Label -Message ($script:Strings.TooShort -f $Schema['MinLength']) -Code $code))
    }
    if ($Schema.ContainsKey('MaxLength') -and $Value.Length -gt [int]$Schema['MaxLength']) {
        $Issues.Add((New-ADSFValidationIssue -Path $Label -Message ($script:Strings.TooLong -f $Schema['MaxLength']) -Code $code))
    }
}
