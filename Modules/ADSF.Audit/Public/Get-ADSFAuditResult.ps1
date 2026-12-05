function Get-ADSFAuditResult {
    <#
    .SYNOPSIS
        Relit le résultat d'un audit (constats et synthèse), après contrôle des empreintes de ses fichiers.
    .DESCRIPTION
        -Path accepte le dossier d'un audit (<RunId>\Audit\<AuditId>) ou un dossier de session :
        dans ce cas, le dernier audit de la session est relu. Un fichier modifié après l'audit
        lève ADSF.AUD.004.
    .PARAMETER Path
        Dossier d'un audit ou d'une session.
    .EXAMPLE
        Get-ADSFAuditResult -Path (Invoke-ADSFAudit -Client Labo).Path
    .EXAMPLE
        (Get-ADSFAuditResult -Path $dossier).Findings | Where-Object Status -eq 'NonCompliant'
    .OUTPUTS
        ADSF.AuditResult
    #>
    [CmdletBinding()]
    [OutputType('ADSF.AuditResult')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [string]$Path
    )

    process {
        $folder = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
        if (-not (Test-Path -LiteralPath (Join-Path -Path $folder -ChildPath 'manifest.json') -PathType Leaf)) {
            $audits = Join-Path -Path $folder -ChildPath $script:AuditFolderName
            $latest = $null
            if (Test-Path -LiteralPath $audits -PathType Container) {
                $latest = @(Get-ChildItem -LiteralPath $audits -Directory | Where-Object -FilterScript { $_.Name -like 'AUD-*' } | Sort-Object -Property Name | Select-Object -Last 1)
            }
            if ($null -eq $latest -or $latest.Count -eq 0) {
                $record = New-ADSFErrorRecord -Code 'ADSF.AUD.003' -MessageData @($folder)
                $PSCmdlet.ThrowTerminatingError($record)
            }
            $folder = $latest[0].FullName
        }
        $manifestPath = Join-Path -Path $folder -ChildPath 'manifest.json'
        $manifest = [System.IO.File]::ReadAllText($manifestPath, $script:Utf8NoBom) | ConvertFrom-Json
        $problems = [System.Collections.Generic.List[string]]::new()
        $expectedFiles = @($script:AuditFiles) + @($script:AuditOptionalFiles | Where-Object -FilterScript { $null -ne $manifest.Files.PSObject.Properties[$_] })
        foreach ($name in $expectedFiles) {
            $file = Join-Path -Path $folder -ChildPath $name
            $expected = $null
            if ($null -ne $manifest.Files.PSObject.Properties[$name]) { $expected = [string]$manifest.Files.$name }
            if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
                $problems.Add(('{0} absent' -f $name))
            }
            elseif ($expected -ne (Get-ADSFAuditFileHash -Path $file)) {
                $problems.Add(('{0} modifié' -f $name))
            }
        }
        if ($problems.Count -gt 0) {
            $record = New-ADSFErrorRecord -Code 'ADSF.AUD.004' -MessageData @($folder, ($problems.ToArray() -join ', '))
            $PSCmdlet.ThrowTerminatingError($record)
        }
        $summary = [System.IO.File]::ReadAllText((Join-Path -Path $folder -ChildPath 'summary.json'), $script:Utf8NoBom) | ConvertFrom-Json
        $findings = @([System.IO.File]::ReadAllText((Join-Path -Path $folder -ChildPath 'findings.json'), $script:Utf8NoBom) | ConvertFrom-Json | ForEach-Object -Process { $_ })
        [pscustomobject]@{
            PSTypeName     = 'ADSF.AuditResult'
            AuditId        = [string]$summary.AuditId
            Domain         = [string]$summary.Domain
            SnapshotId     = [string]$summary.SnapshotId
            Global         = $summary.Score.Global
            NonCompliant   = $summary.Score.Counts.NonCompliant
            RuleCount      = $findings.Count
            ReportPath     = Join-Path -Path $folder -ChildPath 'report.html'
            Path           = $folder
            ManifestSha256 = Get-ADSFAuditFileHash -Path $manifestPath
            Score          = $summary.Score
            Findings       = $findings
        }
    }
}
