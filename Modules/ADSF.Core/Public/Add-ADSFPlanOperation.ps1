function Add-ADSFPlanOperation {
    <#
    .SYNOPSIS
        Ajoute une opération atomique à un plan au statut Draft.
    .DESCRIPTION
        Une opération décrit une modification unique (OU.Create, Group.AddMember, Gpo.Link...)
        avec sa cible, la précondition à vérifier juste avant exécution, l'état attendu après,
        l'opération inverse pour le retour arrière, son niveau de risque et les règles qui la
        justifient. Les valeurs sont normalisées : dates au format canonique UTC ; secrets,
        objets non pris en charge et dates au format non canonique sont refusés
        (ADSF.CORE.044), afin que l'empreinte du plan reste stable.
        Un plan qui n'est plus au statut Draft est refusé (ADSF.CORE.043).
    .PARAMETER Plan
        Plan à compléter.
    .PARAMETER Type
        Type d'opération <Objet>.<Action>, par exemple OU.Create.
    .PARAMETER Target
        Cible de l'opération (table).
    .PARAMETER Precondition
        État à vérifier juste avant exécution.
    .PARAMETER Expected
        État attendu après exécution.
    .PARAMETER Inverse
        Opération inverse pour le retour arrière.
    .PARAMETER Risk
        Low, Medium (défaut), High ou Critical.
    .PARAMETER RuleId
        Règles ADSF qui justifient l'opération (ADSF-<CAT>-<NNN>).
    .PARAMETER Description
        Description en français.
    .PARAMETER BatchId
        Lot de l'opération ; par défaut le dernier lot, ou 1.
    .PARAMETER NewBatch
        Place l'opération dans un nouveau lot, après le dernier.
    .PARAMETER PassThru
        Renvoie le plan au lieu de l'opération.
    .EXAMPLE
        $plan | Add-ADSFPlanOperation -Type 'OU.Create' -Target @{ ParentDN = 'DC=corp,DC=exemple,DC=fr'; Name = 'Tier0' } -Precondition @{ Exists = $false } -Inverse @{ Type = 'OU.Remove'; OnlyIfCreatedByPlan = $true; OnlyIfEmpty = $true } -Risk Low -RuleId 'ADSF-TIER-001'
    .OUTPUTS
        L'opération ajoutée, ou ADSF.Plan avec -PassThru.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [psobject]$Plan,

        [Parameter(Mandatory)]
        [ValidatePattern('^[A-Z][A-Za-z0-9]*\.[A-Z][A-Za-z0-9]*$')]
        [string]$Type,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Target,

        [System.Collections.IDictionary]$Precondition,

        [System.Collections.IDictionary]$Expected,

        [System.Collections.IDictionary]$Inverse,

        [ValidateSet('Low', 'Medium', 'High', 'Critical')]
        [string]$Risk = 'Medium',

        [ValidatePattern('^ADSF-[A-Z]+-\d{3}$')]
        [string[]]$RuleId = @(),

        [ValidateLength(0, 2000)]
        [string]$Description,

        [ValidateRange(1, 10000)]
        [int]$BatchId,

        [switch]$NewBatch,

        [switch]$PassThru
    )

    process {
        if ([string]$Plan.Status -ne 'Draft') {
            $record = New-ADSFErrorRecord -Code 'ADSF.CORE.043' -MessageData @($Plan.PlanId, $Plan.Status) -TargetObject $Plan
            $PSCmdlet.ThrowTerminatingError($record)
        }

        try {
            $normalizedTarget = ConvertTo-ADSFPlanValue -InputObject $Target -Path 'Target'
            $normalizedPrecondition = ConvertTo-ADSFPlanValue -InputObject $Precondition -Path 'Precondition'
            $normalizedExpected = ConvertTo-ADSFPlanValue -InputObject $Expected -Path 'Expected'
            $normalizedInverse = ConvertTo-ADSFPlanValue -InputObject $Inverse -Path 'Inverse'
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }

        $batches = $Plan.Batches
        $lastBatchId = 0
        foreach ($existingBatch in $batches) {
            if ([int]$existingBatch.BatchId -gt $lastBatchId) {
                $lastBatchId = [int]$existingBatch.BatchId
            }
        }
        if ($NewBatch) {
            $targetBatchId = $lastBatchId + 1
        }
        elseif ($PSBoundParameters.ContainsKey('BatchId')) {
            $targetBatchId = $BatchId
        }
        elseif ($lastBatchId -gt 0) {
            $targetBatchId = $lastBatchId
        }
        else {
            $targetBatchId = 1
        }

        $batch = $null
        foreach ($existingBatch in $batches) {
            if ([int]$existingBatch.BatchId -eq $targetBatchId) {
                $batch = $existingBatch
            }
        }
        if ($null -eq $batch) {
            $batch = [pscustomobject][ordered]@{
                BatchId    = $targetBatchId
                Operations = [System.Collections.Generic.List[object]]::new()
            }
            $batches.Add($batch)
        }

        $count = 0
        foreach ($existingBatch in $batches) {
            $count += $existingBatch.Operations.Count
        }

        $operation = [pscustomobject][ordered]@{
            OpId         = 'OP-{0:D4}' -f ($count + 1)
            Type         = $Type
            Description  = $Description
            Target       = $normalizedTarget
            Precondition = $normalizedPrecondition
            Expected     = $normalizedExpected
            Inverse      = $normalizedInverse
            Risk         = $Risk
            RuleIds      = @($RuleId)
        }
        $batch.Operations.Add($operation)

        Write-ADSFLog -Level 'Debug' -Module 'ADSF.Core' -Action 'Plan.AddOperation' -PlanId $Plan.PlanId -OpId $operation.OpId -Message ($script:Strings.PlanOperationAdded -f $operation.OpId, $Type, $targetBatchId, $Plan.PlanId)

        if ($PassThru) {
            return $Plan
        }
        return $operation
    }
}
