function New-ADSFValidationIssue {
    <#
    .SYNOPSIS
        Construit un constat élémentaire de validation (erreur ou avertissement).
    .DESCRIPTION
        Un constat porte le chemin de l'élément concerné (clé de configuration, ligne de CSV,
        opération de plan...), un message lisible et, si besoin, le code d'erreur ADSF associé.
        Il s'insère dans les listes Errors ou Warnings d'un ADSF.ValidationResult.
    .PARAMETER Path
        Chemin de l'élément concerné, par exemple Mission.EndDate ou Batches[0].Operations[2].
    .PARAMETER Message
        Message en français.
    .PARAMETER Code
        Code d'erreur ADSF facultatif.
    .EXAMPLE
        New-ADSFValidationIssue -Path 'Mission.EndDate' -Message 'La date de fin précède la date de début.'
    .OUTPUTS
        ADSF.ValidationIssue
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit un objet en mémoire sans modifier aucun état.')]
    [CmdletBinding()]
    [OutputType('ADSF.ValidationIssue')]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Message,

        [string]$Code
    )

    return [pscustomobject]@{
        PSTypeName = 'ADSF.ValidationIssue'
        Path       = $Path
        Message    = $Message
        Code       = $Code
    }
}
