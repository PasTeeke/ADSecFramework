function Export-ADSFReport {
    <#
    .SYNOPSIS
        Écrit le rapport d'un audit : page HTML autonome (report.html) et constats au format CSV (findings.csv).
    .DESCRIPTION
        La page HTML ne charge aucune ressource externe et n'exécute aucun script ; toutes les
        valeurs venant de l'annuaire y sont encodées. Le CSV (séparateur point-virgule, UTF-8
        avec BOM pour Excel) compte une ligne par objet en écart, et une ligne par règle sans
        objet ; les valeurs qui commencent par =, +, - ou @ sont préfixées d'une apostrophe
        pour qu'un tableur ne les exécute pas comme des formules.
    .PARAMETER Finding
        Constats (Invoke-ADSFRuleEvaluation).
    .PARAMETER Score
        Scores (Measure-ADSFScore).
    .PARAMETER Metadata
        Informations d'en-tête : Client, Mission, Domain, SnapshotId, CollectedAt, AuditId, Catalog, FrameworkVersion.
    .PARAMETER Rule
        Règles du catalogue (Get-ADSFRule), pour la description, la remédiation et les risques.
    .PARAMETER Path
        Dossier de destination (créé s'il n'existe pas).
    .PARAMETER Format
        Html, Csv ou les deux (défaut).
    .EXAMPLE
        $constats = Invoke-ADSFRuleEvaluation -SnapshotPath $chemin
        Export-ADSFReport -Finding $constats -Score ($constats | Measure-ADSFScore) -Rule (Get-ADSFRule) -Path .\Rapport
    .OUTPUTS
        System.IO.FileInfo
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType([System.IO.FileInfo])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Finding,

        [object]$Score,

        [System.Collections.IDictionary]$Metadata,

        [object[]]$Rule,

        [Parameter(Mandatory)]
        [string]$Path,

        [ValidateSet('Html', 'Csv')]
        [string[]]$Format = @('Html', 'Csv')
    )

    $directory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    if (-not $PSCmdlet.ShouldProcess($directory, $script:Strings.ShouldProcessReport)) {
        return
    }
    try {
        if (-not (Test-Path -LiteralPath $directory -PathType Container)) {
            $null = New-Item -Path $directory -ItemType Directory -Force -WhatIf:$false -Confirm:$false
        }
        $ruleById = @{}
        foreach ($item in @($Rule)) {
            if ($null -ne $item) { $ruleById[[string]$item.Id] = $item }
        }
        if ($Format -contains 'Html') {
            $file = Join-Path -Path $directory -ChildPath 'report.html'
            $html = New-ADSFHtmlReport -Finding $Finding -Score $Score -Metadata $Metadata -RuleById $ruleById
            [System.IO.File]::WriteAllText($file, $html, $script:Utf8Bom)
            Get-Item -LiteralPath $file
        }
        if ($Format -contains 'Csv') {
            $rows = [System.Collections.Generic.List[object]]::new()
            foreach ($item in @(Get-ADSFSortedFinding -Finding $Finding)) {
                $base = [ordered]@{
                    RuleId   = $item.RuleId
                    Name     = $item.Name
                    Category = $item.Category
                    Severity = $item.Severity
                    Status   = $item.Status
                    Points   = $item.Points
                    Cause    = $item.Cause
                }
                $affected = @($item.Affected)
                if ($affected.Count -eq 0) {
                    $affected = @($null)
                }
                foreach ($object in $affected) {
                    $row = [ordered]@{}
                    foreach ($key in $base.Keys) { $row[$key] = ConvertTo-ADSFCsvSafeValue -Value $base[$key] }
                    $columns = [ordered]@{ ObjectName = 'Name'; ObjectDistinguishedName = 'DistinguishedName'; ObjectSid = 'Sid'; ObjectGuid = 'ObjectGuid'; ObjectDetail = 'Detail' }
                    foreach ($column in $columns.Keys) {
                        $row[$column] = ConvertTo-ADSFCsvSafeValue -Value (Get-ADSFReportValue -InputObject $object -Name $columns[$column])
                    }
                    $rows.Add([pscustomobject]$row)
                }
            }
            $file = Join-Path -Path $directory -ChildPath 'findings.csv'
            $lines = @($rows.ToArray() | ConvertTo-Csv -Delimiter ';' -NoTypeInformation)
            [System.IO.File]::WriteAllText($file, (($lines -join "`r`n") + "`r`n"), $script:Utf8Bom)
            Get-Item -LiteralPath $file
        }
    }
    catch {
        $record = New-ADSFErrorRecord -Code 'ADSF.REP.001' -MessageData @($directory, $_.Exception.Message) -Exception $_.Exception
        $PSCmdlet.ThrowTerminatingError($record)
    }
}
