function New-ADSFPlan {
    <#
    .SYNOPSIS
        Crée un plan de modifications vide, au statut Draft.
    .DESCRIPTION
        Un plan regroupe des opérations atomiques, ordonnées par lots, que seul le moteur
        ADSF.Plan (lot 4) pourra exécuter après approbation. Le plan reprend le client, la
        mission, le domaine, le DC et le RunId de la session ouverte, s'il y en a une.
        Cette fonction ne fait que construire l'objet en mémoire : Export-ADSFPlan l'écrit.
    .PARAMETER Kind
        Nature du plan, par exemple TierPreparation, Remediation ou Migration.
    .PARAMETER Description
        Description en français.
    .PARAMETER Context
        Contexte de session ; par défaut, celui de la session ouverte (facultatif).
    .EXAMPLE
        $plan = New-ADSFPlan -Kind 'TierPreparation' -Description 'Création des OU du modèle de tiering'
    .OUTPUTS
        ADSF.Plan
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit un objet en mémoire sans modifier aucun état.')]
    [CmdletBinding()]
    [OutputType('ADSF.Plan')]
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^[A-Za-z][A-Za-z0-9]{2,63}$')]
        [string]$Kind,

        [ValidateLength(0, 2000)]
        [string]$Description,

        [psobject]$Context
    )

    if ($null -eq $Context) {
        $Context = $script:ADSFContext
    }

    $createdBy = '{0}\{1}' -f [System.Environment]::UserDomainName, [System.Environment]::UserName
    $account = Get-ADSFOptionalProperty -InputObject $Context -Name 'Account'
    if ($null -ne $account -and -not [string]::IsNullOrEmpty([string]$account.SamAccountName)) {
        $createdBy = '{0}\{1}' -f $Context.NetBIOSName, $account.SamAccountName
    }

    $plan = [pscustomobject][ordered]@{
        SchemaVersion = '1.0'
        PlanId        = New-ADSFIdentifier -Prefix 'PLN'
        Kind          = $Kind
        Description   = $Description
        Client        = Get-ADSFOptionalProperty -InputObject $Context -Name 'Client'
        Mission       = Get-ADSFOptionalProperty -InputObject $Context -Name 'MissionReference'
        Domain        = Get-ADSFOptionalProperty -InputObject $Context -Name 'Domain'
        TargetDC      = Get-ADSFOptionalProperty -InputObject $Context -Name 'PdcEmulator'
        RunId         = Get-ADSFOptionalProperty -InputObject $Context -Name 'RunId'
        SnapshotId    = $null
        CreatedAt     = Get-ADSFUtcTimestamp
        CreatedBy     = $createdBy
        Status        = 'Draft'
        Approval      = [pscustomobject][ordered]@{ By = $null; At = $null; PlanSha256 = $null }
        Batches       = [System.Collections.Generic.List[object]]::new()
    }
    $plan.PSObject.TypeNames.Insert(0, 'ADSF.Plan')

    Write-ADSFLog -Module 'ADSF.Core' -Action 'Plan.Create' -PlanId $plan.PlanId -Message ($script:Strings.PlanCreated -f $plan.PlanId, $Kind)
    return $plan
}
