function ConvertTo-ADSFLogValue {
    <#
    .SYNOPSIS
        Normalise une valeur avant sa sérialisation dans le journal.
    .DESCRIPTION
        - Masque les secrets (SecureString, PSCredential, clés au nom sensible).
        - Convertit les dates en chaîne UTC canonique : PowerShell 5.1 et 7 ne sérialisent
          pas les dates de la même façon, ce qui casserait la comparaison des journaux.
        - Convertit énumérations, GUID, SID et versions en chaînes.
        - Parcourt dictionnaires, collections et PSCustomObject, avec une profondeur bornée.
        Les autres objets .NET sont réduits à leur représentation texte.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [AllowNull()]
        [object]$InputObject,

        [Parameter(Position = 1)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$Name,

        [Parameter(Position = 2)]
        [int]$Depth = 0
    )

    if ($null -eq $InputObject) {
        return $null
    }
    if ($InputObject -is [System.Security.SecureString] -or $InputObject -is [System.Management.Automation.PSCredential]) {
        return $script:Strings.Masked
    }
    if (Test-ADSFSensitiveName -Name $Name) {
        return $script:Strings.Masked
    }
    if ($Depth -gt 8) {
        return $script:Strings.MaxDepthReached
    }
    if ($InputObject -is [string]) {
        return $InputObject
    }
    if ($InputObject -is [datetime]) {
        return Get-ADSFUtcTimestamp -Date $InputObject
    }
    if ($InputObject -is [System.DateTimeOffset]) {
        return Get-ADSFUtcTimestamp -Date $InputObject.UtcDateTime
    }
    if ($InputObject -is [bool] -or $InputObject -is [decimal]) {
        return $InputObject
    }
    if ($InputObject -is [enum]) {
        return $InputObject.ToString()
    }
    if ($InputObject.GetType().IsPrimitive) {
        return $InputObject
    }
    if ($InputObject -is [guid] -or $InputObject -is [version] -or $InputObject -is [uri] -or
        $InputObject -is [System.Security.Principal.SecurityIdentifier] -or $InputObject -is [timespan]) {
        return $InputObject.ToString()
    }
    if ($InputObject -is [System.Collections.IDictionary]) {
        $result = [ordered]@{}
        foreach ($key in @($InputObject.Keys)) {
            $keyName = [string]$key
            $result[$keyName] = ConvertTo-ADSFLogValue -InputObject $InputObject[$key] -Name $keyName -Depth ($Depth + 1)
        }
        return $result
    }
    if ($InputObject.GetType().FullName -eq 'System.Management.Automation.PSCustomObject') {
        $result = [ordered]@{}
        foreach ($property in $InputObject.PSObject.Properties) {
            $result[$property.Name] = ConvertTo-ADSFLogValue -InputObject $property.Value -Name $property.Name -Depth ($Depth + 1)
        }
        return $result
    }
    if ($InputObject -is [System.Collections.IEnumerable]) {
        $list = [System.Collections.Generic.List[object]]::new()
        foreach ($item in $InputObject) {
            $list.Add((ConvertTo-ADSFLogValue -InputObject $item -Name $null -Depth ($Depth + 1)))
        }
        return , $list.ToArray()
    }
    return $InputObject.ToString()
}
