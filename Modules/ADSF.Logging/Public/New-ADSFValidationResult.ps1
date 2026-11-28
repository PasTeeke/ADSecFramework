function New-ADSFValidationResult {
    <#
    .SYNOPSIS
        Construit un résultat de validation ADSF, partagé par tous les modules.
    .DESCRIPTION
        Un résultat porte un nom de contrôle, un statut (Pass, Warn ou Fail), un message,
        la cible contrôlée et les listes d'erreurs et d'avertissements détaillés.
        Si -Status n'est pas précisé, il est déduit : Fail s'il y a des erreurs,
        Warn s'il n'y a que des avertissements, Pass sinon.
        La propriété Valid vaut $true sauf si le statut est Fail.
    .PARAMETER Name
        Nom du contrôle, par exemple MissionDates ou FrameworkIntegrity.
    .PARAMETER Status
        Pass, Warn ou Fail.
    .PARAMETER Message
        Message de synthèse en français.
    .PARAMETER Target
        Élément contrôlé (chemin, domaine, compte...).
    .PARAMETER Errors
        Constats bloquants (ADSF.ValidationIssue).
    .PARAMETER Warnings
        Constats non bloquants (ADSF.ValidationIssue).
    .PARAMETER Code
        Code d'erreur ADSF associé à un échec.
    .PARAMETER Data
        Données complémentaires.
    .EXAMPLE
        New-ADSFValidationResult -Name 'MissionDates' -Status Warn -Message 'Hors période de mission.'
    .OUTPUTS
        ADSF.ValidationResult
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit un objet en mémoire sans modifier aucun état.')]
    [CmdletBinding()]
    [OutputType('ADSF.ValidationResult')]
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [ValidateSet('Pass', 'Warn', 'Fail')]
        [string]$Status,

        [AllowEmptyString()]
        [string]$Message,

        [AllowNull()]
        [object]$Target,

        [AllowNull()]
        [object[]]$Errors = @(),

        [AllowNull()]
        [object[]]$Warnings = @(),

        [string]$Code,

        [System.Collections.IDictionary]$Data
    )

    $errorList = @($Errors | Where-Object -FilterScript { $null -ne $_ })
    $warningList = @($Warnings | Where-Object -FilterScript { $null -ne $_ })

    if (-not $PSBoundParameters.ContainsKey('Status')) {
        if ($errorList.Count -gt 0) {
            $Status = 'Fail'
        }
        elseif ($warningList.Count -gt 0) {
            $Status = 'Warn'
        }
        else {
            $Status = 'Pass'
        }
    }

    $dataTable = @{}
    if ($null -ne $Data) {
        $dataTable = $Data
    }

    return [pscustomobject]@{
        PSTypeName = 'ADSF.ValidationResult'
        Name       = $Name
        Status     = $Status
        Valid      = ($Status -ne 'Fail')
        Message    = $Message
        Code       = $Code
        Target     = $Target
        Errors     = $errorList
        Warnings   = $warningList
        Data       = $dataTable
    }
}
