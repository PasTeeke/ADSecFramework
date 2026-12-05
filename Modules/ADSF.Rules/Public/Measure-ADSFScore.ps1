function Measure-ADSFScore {
    <#
    .SYNOPSIS
        Calcule les scores d'un ensemble de constats : par catégorie, global, conformité, couverture, niveau ANSSI estimé.
    .DESCRIPTION
        Selon le dossier d'architecture : le score d'une catégorie est la somme des points de
        ses règles NonCompliant, plafonnée à 100 ; le score global est celui de la catégorie
        la plus exposée. L'indice de conformité rapporte les règles conformes (Compliant et
        Exception) aux règles évaluées, hors NotApplicable. La couverture rapporte les règles
        évaluées à toutes les règles. Le niveau ANSSI estimé est le plus petit niveau des
        points de contrôle ANSSI rattachés à une règle NonCompliant ; il porte la mention
        « estimation ADSF » et n'est pas une note ADS de l'ANSSI.
    .PARAMETER Finding
        Constats (ADSF.Finding), en paramètre ou par le pipeline.
    .EXAMPLE
        Invoke-ADSFRuleEvaluation -SnapshotPath $chemin | Measure-ADSFScore
    .OUTPUTS
        ADSF.Score
    #>
    [CmdletBinding()]
    [OutputType('ADSF.Score')]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [object[]]$Finding
    )

    begin {
        $all = [System.Collections.Generic.List[object]]::new()
    }
    process {
        foreach ($item in $Finding) {
            $all.Add($item)
        }
    }
    end {
        $rules = @{}
        foreach ($rule in Get-ADSFRule -IncludeDeprecated -ErrorAction SilentlyContinue) {
            $rules[$rule.Id] = $rule
        }
        $categories = [ordered]@{}
        $counts = [ordered]@{ Compliant = 0; NonCompliant = 0; Exception = 0; NotApplicable = 0; NotEvaluated = 0 }
        $failingLevels = [System.Collections.Generic.List[int]]::new()
        $anssiChecked = 0
        foreach ($item in $all) {
            $category = [string]$item.Category
            if (-not $categories.Contains($category)) {
                $categories[$category] = [ordered]@{ Score = 0; NonCompliant = 0; Evaluated = 0; Rules = 0 }
            }
            $entry = $categories[$category]
            $entry.Rules++
            $status = [string]$item.Status
            $counts[$status]++
            if (@('Compliant', 'NonCompliant', 'Exception') -contains $status) {
                $entry.Evaluated++
            }
            if ($status -eq 'NonCompliant') {
                $entry.NonCompliant++
                $entry.Score = [math]::Min(100, $entry.Score + [int]$item.Points)
            }
            if ($rules.ContainsKey([string]$item.RuleId)) {
                $levels = @($rules[[string]$item.RuleId].References | Where-Object -FilterScript { $_.Nature -eq 'PointDeControle' -and $null -ne $_.Level } | ForEach-Object -Process { [int]$_.Level })
                if ($levels.Count -gt 0 -and @('Compliant', 'NonCompliant', 'Exception') -contains $status) {
                    $anssiChecked++
                    if ($status -eq 'NonCompliant') {
                        $failingLevels.Add(($levels | Measure-Object -Minimum).Minimum)
                    }
                }
            }
        }
        $global = 0
        foreach ($category in $categories.Keys) {
            $global = [math]::Max($global, $categories[$category].Score)
        }
        $evaluated = $counts.Compliant + $counts.NonCompliant + $counts.Exception
        $compliance = $null
        if ($evaluated -gt 0) {
            $compliance = [math]::Round(100.0 * ($counts.Compliant + $counts.Exception) / $evaluated, 1)
        }
        $coverage = $null
        if ($all.Count -gt 0) {
            $coverage = [math]::Round(100.0 * ($evaluated + $counts.NotApplicable) / $all.Count, 1)
        }
        $anssiLevel = $null
        if ($failingLevels.Count -gt 0) {
            $anssiLevel = [int]($failingLevels.ToArray() | Measure-Object -Minimum).Minimum
        }
        return [pscustomobject]@{
            PSTypeName      = 'ADSF.Score'
            Global          = $global
            Categories      = [pscustomobject]$categories
            Counts          = [pscustomobject]$counts
            RuleCount       = $all.Count
            ComplianceIndex = $compliance
            Coverage        = $coverage
            AnssiLevel      = $anssiLevel
            AnssiChecked    = $anssiChecked
        }
    }
}
