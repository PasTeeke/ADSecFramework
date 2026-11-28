function ConvertTo-ADSFPsd1Literal {
    <#
    .SYNOPSIS
        Convertit une valeur en littéral .psd1 sûr : $null ou chaîne entre apostrophes.
    .DESCRIPTION
        Les apostrophes sont doublées, ce qui empêche toute injection de code dans le fichier
        généré. Les nombres et booléens sont écrits tels quels.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()]
        [object]$Value
    )

    if ($null -eq $Value) {
        return '$null'
    }
    if ($Value -is [bool]) {
        if ($Value) {
            return '$true'
        }
        return '$false'
    }
    if ($Value -is [int] -or $Value -is [long]) {
        return $Value.ToString([System.Globalization.CultureInfo]::InvariantCulture)
    }
    $text = [string]$Value
    # Les guillemets typographiques simples (U+2018 à U+201B) sont aussi des délimiteurs
    # pour PowerShell : chacun est doublé tel quel, ce qui conserve le caractère d'origine.
    $text = [regex]::Replace($text, "['\u2018\u2019\u201A\u201B]", '$0$0')
    return "'" + $text + "'"
}
