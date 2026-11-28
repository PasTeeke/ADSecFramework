function Test-ADSFSchemaNode {
    <#
    .SYNOPSIS
        Valide récursivement une valeur contre un nœud de schéma ADSF.
    .DESCRIPTION
        Types reconnus : String, Int, Bool, Date (chaîne aaaa-MM-jj), Hashtable, Array,
        StringArray, Any. Contraintes : Required (portée par le parent), Nullable,
        AllowedValues (casse exacte), Pattern et ItemPattern (expressions régulières,
        sensibles à la casse sauf (?i)), MinLength, MaxLength, Min, Max, MinCount,
        MaxCount, Items, Keys, AllowUnknownKeys.
        Un élément scalaire fourni à la place d'une liste est accepté comme liste d'un élément.
        Chaque écart est ajouté à -Issues sous forme d'ADSF.ValidationIssue.
    #>
    [CmdletBinding()]
    param(
        [AllowNull()]
        [object]$Value,

        [Parameter(Mandatory)]
        [hashtable]$Schema,

        [AllowEmptyString()]
        [string]$Path = '',

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]]$Issues
    )

    $code = 'ADSF.CFG.002'
    $label = $Path
    if ([string]::IsNullOrEmpty($label)) {
        $label = '(racine)'
    }

    if ($null -eq $Value) {
        if (-not $Schema['Nullable']) {
            $Issues.Add((New-ADSFValidationIssue -Path $label -Message $script:Strings.ValueNull -Code $code))
        }
        return
    }

    $type = [string]$Schema['Type']
    switch ($type) {
        'Any' {
            return
        }
        'String' {
            if ($Value -isnot [string]) {
                $Issues.Add((New-ADSFValidationIssue -Path $label -Message ($script:Strings.TypeString -f $Value.GetType().Name) -Code $code))
                return
            }
            Test-ADSFStringConstraint -Value $Value -Schema $Schema -Label $label -Issues $Issues
        }
        'Int' {
            if (-not ($Value -is [int] -or $Value -is [long])) {
                $Issues.Add((New-ADSFValidationIssue -Path $label -Message ($script:Strings.TypeInt -f $Value.GetType().Name) -Code $code))
                return
            }
            if ($Schema.ContainsKey('Min') -and $Value -lt $Schema['Min']) {
                $Issues.Add((New-ADSFValidationIssue -Path $label -Message ($script:Strings.BelowMinimum -f $Schema['Min']) -Code $code))
            }
            if ($Schema.ContainsKey('Max') -and $Value -gt $Schema['Max']) {
                $Issues.Add((New-ADSFValidationIssue -Path $label -Message ($script:Strings.AboveMaximum -f $Schema['Max']) -Code $code))
            }
        }
        'Bool' {
            if ($Value -isnot [bool]) {
                $Issues.Add((New-ADSFValidationIssue -Path $label -Message ($script:Strings.TypeBool -f $Value.GetType().Name) -Code $code))
            }
        }
        'Date' {
            $parsed = [datetime]::MinValue
            $isDate = ($Value -is [string]) -and ($Value -match '^\d{4}-\d{2}-\d{2}$') -and
                [datetime]::TryParseExact($Value, 'yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$parsed)
            if (-not $isDate) {
                $Issues.Add((New-ADSFValidationIssue -Path $label -Message ($script:Strings.TypeDate -f $Value) -Code $code))
            }
        }
        'Hashtable' {
            if ($Value -isnot [System.Collections.IDictionary]) {
                $Issues.Add((New-ADSFValidationIssue -Path $label -Message ($script:Strings.TypeHashtable -f $Value.GetType().Name) -Code $code))
                return
            }
            $keys = @{}
            if ($Schema['Keys'] -is [hashtable]) {
                $keys = $Schema['Keys']
            }
            foreach ($keyName in @($keys.Keys)) {
                $childPath = $keyName
                if (-not [string]::IsNullOrEmpty($Path)) {
                    $childPath = '{0}.{1}' -f $Path, $keyName
                }
                $childSchema = $keys[$keyName]
                if ($Value.Contains($keyName)) {
                    Test-ADSFSchemaNode -Value $Value[$keyName] -Schema $childSchema -Path $childPath -Issues $Issues
                }
                elseif ($childSchema['Required']) {
                    $Issues.Add((New-ADSFValidationIssue -Path $childPath -Message $script:Strings.KeyRequired -Code $code))
                }
            }
            if (-not $Schema['AllowUnknownKeys']) {
                foreach ($keyName in @($Value.Keys)) {
                    if (-not $keys.ContainsKey([string]$keyName)) {
                        $childPath = [string]$keyName
                        if (-not [string]::IsNullOrEmpty($Path)) {
                            $childPath = '{0}.{1}' -f $Path, $keyName
                        }
                        $Issues.Add((New-ADSFValidationIssue -Path $childPath -Message $script:Strings.KeyUnknown -Code $code))
                    }
                }
            }
        }
        'Array' {
            $items = @($Value)
            Test-ADSFCountConstraint -Count $items.Count -Schema $Schema -Label $label -Issues $Issues
            if ($Schema['Items'] -is [hashtable]) {
                for ($index = 0; $index -lt $items.Count; $index++) {
                    Test-ADSFSchemaNode -Value $items[$index] -Schema $Schema['Items'] -Path ('{0}[{1}]' -f $Path, $index) -Issues $Issues
                }
            }
        }
        'StringArray' {
            $items = @($Value)
            Test-ADSFCountConstraint -Count $items.Count -Schema $Schema -Label $label -Issues $Issues
            for ($index = 0; $index -lt $items.Count; $index++) {
                $itemLabel = '{0}[{1}]' -f $Path, $index
                $item = $items[$index]
                if ($item -isnot [string]) {
                    $typeName = 'null'
                    if ($null -ne $item) {
                        $typeName = $item.GetType().Name
                    }
                    $Issues.Add((New-ADSFValidationIssue -Path $itemLabel -Message ($script:Strings.TypeString -f $typeName) -Code $code))
                    continue
                }
                if ($Schema.ContainsKey('ItemPattern') -and -not [regex]::IsMatch($item, [string]$Schema['ItemPattern'])) {
                    $Issues.Add((New-ADSFValidationIssue -Path $itemLabel -Message ($script:Strings.PatternMismatch -f $item) -Code $code))
                }
            }
        }
        default {
            $Issues.Add((New-ADSFValidationIssue -Path $label -Message ($script:Strings.TypeUnknown -f $type) -Code $code))
        }
    }
}
