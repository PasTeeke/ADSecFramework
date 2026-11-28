function Export-ADSFPlan {
    <#
    .SYNOPSIS
        Écrit un plan dans un fichier JSON.
    .DESCRIPTION
        Vérifie la structure du plan, puis l'écrit en JSON indenté (UTF-8 sans BOM).
        L'empreinte du plan est journalisée. Un fichier existant n'est remplacé qu'avec -Force.
    .PARAMETER Plan
        Plan à écrire.
    .PARAMETER Path
        Chemin du fichier ; par défaut <dossier de session>\<PlanId>.json.
    .PARAMETER Force
        Remplace un fichier existant.
    .EXAMPLE
        $plan | Export-ADSFPlan -Path .\PLN-20261121-110000-1a2b.json
    .OUTPUTS
        System.IO.FileInfo
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType([System.IO.FileInfo])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [psobject]$Plan,

        [string]$Path,

        [switch]$Force
    )

    process {
        $issues = @(Test-ADSFPlanStructure -Plan $Plan)
        if ($issues.Count -gt 0) {
            $details = ($issues | ForEach-Object -Process { '{0} : {1}' -f $_.Path, $_.Message }) -join $script:Strings.IssueSeparator
            $record = New-ADSFErrorRecord -Code 'ADSF.CORE.040' -MessageData @(($script:Strings.PlanIssues -f $issues.Count, $details)) -TargetObject $issues
            $PSCmdlet.ThrowTerminatingError($record)
        }

        if ([string]::IsNullOrEmpty($Path)) {
            $context = $script:ADSFContext
            $folder = $null
            if ($null -ne $context) {
                $folder = [string]$context.OutputPath
            }
            if ([string]::IsNullOrEmpty($folder)) {
                $folder = $ExecutionContext.SessionState.Path.CurrentFileSystemLocation.ProviderPath
            }
            $Path = Join-Path -Path $folder -ChildPath ('{0}.json' -f $Plan.PlanId)
        }
        $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)

        if ((Test-Path -LiteralPath $fullPath) -and -not $Force) {
            $record = New-ADSFErrorRecord -Code 'ADSF.CORE.042' -MessageData @($fullPath) -TargetObject $fullPath
            $PSCmdlet.ThrowTerminatingError($record)
        }
        if (-not $PSCmdlet.ShouldProcess($fullPath, $script:Strings.ShouldProcessExportPlan)) {
            return
        }

        $directory = [System.IO.Path]::GetDirectoryName($fullPath)
        if (-not [string]::IsNullOrEmpty($directory) -and -not (Test-Path -LiteralPath $directory)) {
            $null = New-Item -Path $directory -ItemType Directory -Force -ErrorAction Stop
        }
        Write-ADSFJsonFile -Path $fullPath -InputObject $Plan -Depth 32

        $hash = Get-ADSFPlanHash -Plan $Plan
        Write-ADSFLog -Module 'ADSF.Core' -Action 'Plan.Export' -PlanId $Plan.PlanId -Target $fullPath -Message ($script:Strings.PlanExported -f $Plan.PlanId, $fullPath, $hash) -Data ([ordered]@{ PlanSha256 = $hash })
        return (Get-Item -LiteralPath $fullPath)
    }
}
