function Get-ADSFPlanHash {
    <#
    .SYNOPSIS
        Calcule l'empreinte SHA-256 d'un plan.
    .DESCRIPTION
        L'empreinte porte sur la sérialisation JSON canonique du plan (clés triées, dates UTC,
        nombres en culture invariante), sans les propriétés Status et Approval qui évoluent
        lors de l'approbation et de l'exécution. Un plan en mémoire et le même plan relu depuis
        son fichier, sous PowerShell 5.1 comme sous PowerShell 7, ont la même empreinte.
        L'approbation (lot 4) fige cette empreinte : toute modification ultérieure du plan la
        rend différente et le plan est refusé.
    .PARAMETER Plan
        Plan dont calculer l'empreinte.
    .EXAMPLE
        Get-ADSFPlanHash -Plan $plan
    .OUTPUTS
        System.String
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [psobject]$Plan
    )

    process {
        $canonical = ConvertTo-ADSFCanonicalJson -InputObject $Plan -ExcludeProperty @('Status', 'Approval')
        return (Get-ADSFSha256Hex -Text $canonical)
    }
}
