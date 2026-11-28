function Import-ADSFPlan {
    <#
    .SYNOPSIS
        Relit un plan depuis son fichier JSON et vérifie sa structure et son empreinte.
    .DESCRIPTION
        Le plan relu est contrôlé : propriétés obligatoires, identifiants, types d'opération,
        niveaux de risque, unicité des lots et des opérations (ADSF.CORE.040).
        Si le plan n'est plus au statut Draft et porte une empreinte d'approbation, l'empreinte
        recalculée doit lui être égale : sinon le fichier a été modifié après approbation et
        le plan est refusé (ADSF.CORE.041).
    .PARAMETER Path
        Chemin du fichier du plan.
    .EXAMPLE
        $plan = Import-ADSFPlan -Path .\PLN-20261121-110000-1a2b.json
    .OUTPUTS
        ADSF.Plan
    #>
    [CmdletBinding()]
    [OutputType('ADSF.Plan')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Path
    )

    $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
        $record = New-ADSFErrorRecord -Code 'ADSF.CFG.001' -MessageData @($fullPath) -TargetObject $fullPath
        $PSCmdlet.ThrowTerminatingError($record)
    }

    try {
        $source = [System.IO.File]::ReadAllText($fullPath, $script:Utf8NoBom) | ConvertFrom-Json -ErrorAction Stop
    }
    catch {
        $record = New-ADSFErrorRecord -Code 'ADSF.CORE.040' -MessageData @($_.Exception.Message) -TargetObject $fullPath -Exception $_.Exception
        $PSCmdlet.ThrowTerminatingError($record)
    }

    $issues = @(Test-ADSFPlanStructure -Plan $source)
    if ($issues.Count -gt 0) {
        $details = ($issues | ForEach-Object -Process { '{0} : {1}' -f $_.Path, $_.Message }) -join $script:Strings.IssueSeparator
        $record = New-ADSFErrorRecord -Code 'ADSF.CORE.040' -MessageData @(($script:Strings.PlanIssues -f $issues.Count, $details)) -TargetObject $issues
        $PSCmdlet.ThrowTerminatingError($record)
    }

    $plan = ConvertTo-ADSFPlanObject -Source $source
    $hash = Get-ADSFPlanHash -Plan $plan

    $approvedHash = [string](Get-ADSFOptionalProperty -InputObject $plan.Approval -Name 'PlanSha256')
    if ($plan.Status -ne 'Draft' -and -not [string]::IsNullOrEmpty($approvedHash) -and $approvedHash -ne $hash) {
        $record = New-ADSFErrorRecord -Code 'ADSF.CORE.041' -MessageData @($plan.PlanId, $approvedHash, $hash) -TargetObject $fullPath
        Write-ADSFLog -Level 'Error' -Module 'ADSF.Core' -Action 'Plan.Import' -PlanId $plan.PlanId -Target $fullPath -Message $record.Exception.Message
        $PSCmdlet.ThrowTerminatingError($record)
    }

    Write-ADSFLog -Module 'ADSF.Core' -Action 'Plan.Import' -PlanId $plan.PlanId -Target $fullPath -Message ($script:Strings.PlanImported -f $plan.PlanId, $fullPath, $hash) -Data ([ordered]@{ PlanSha256 = $hash; Status = $plan.Status })
    return $plan
}
