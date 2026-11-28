function Merge-ADSFHashtable {
    <#
    .SYNOPSIS
        Fusionne récursivement deux tables : les valeurs de -Override remplacent celles de -Base.
    .DESCRIPTION
        Les sous-tables présentes des deux côtés sont fusionnées à leur tour ; toute autre valeur
        (chaîne, nombre, liste) est remplacée. Les tables d'origine ne sont pas modifiées.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Base,

        [AllowNull()]
        [System.Collections.IDictionary]$Override
    )

    $result = @{}
    foreach ($key in @($Base.Keys)) {
        $value = $Base[$key]
        if ($value -is [System.Collections.IDictionary]) {
            $result[$key] = Merge-ADSFHashtable -Base $value -Override $null
        }
        else {
            $result[$key] = $value
        }
    }
    if ($null -eq $Override) {
        return $result
    }
    foreach ($key in @($Override.Keys)) {
        $value = $Override[$key]
        if ($value -is [System.Collections.IDictionary] -and $result[$key] -is [System.Collections.IDictionary]) {
            $result[$key] = Merge-ADSFHashtable -Base $result[$key] -Override $value
        }
        elseif ($value -is [System.Collections.IDictionary]) {
            $result[$key] = Merge-ADSFHashtable -Base @{} -Override $value
        }
        else {
            $result[$key] = $value
        }
    }
    return $result
}
