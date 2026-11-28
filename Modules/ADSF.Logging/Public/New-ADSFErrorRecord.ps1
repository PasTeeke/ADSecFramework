function New-ADSFErrorRecord {
    <#
    .SYNOPSIS
        Construit une erreur typée ADSF à partir du catalogue des codes d'erreur.
    .DESCRIPTION
        Recherche le code (ADSF.<MODULE>.<NNN>) dans le catalogue Data\ErrorCodes.psd1,
        met en forme le message français avec les valeurs fournies et renvoie un ErrorRecord
        dont l'identifiant (FullyQualifiedErrorId) est le code lui-même.
        L'appelant lève ensuite l'erreur avec $PSCmdlet.ThrowTerminatingError() ou
        $PSCmdlet.WriteError(). Un code absent du catalogue produit un message générique.
    .PARAMETER Code
        Code d'erreur, par exemple ADSF.CFG.001.
    .PARAMETER MessageData
        Valeurs insérées dans le message ({0}, {1}...).
    .PARAMETER TargetObject
        Objet concerné par l'erreur (chemin, identité, plan...).
    .PARAMETER Exception
        Exception d'origine, conservée comme InnerException.
    .PARAMETER Category
        Catégorie d'erreur, si elle doit remplacer celle du catalogue.
    .EXAMPLE
        $record = New-ADSFErrorRecord -Code 'ADSF.CFG.001' -MessageData 'C:\ADSF\profil.psd1'
        $PSCmdlet.ThrowTerminatingError($record)
    .OUTPUTS
        System.Management.Automation.ErrorRecord
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit un objet en mémoire sans modifier aucun état.')]
    [CmdletBinding()]
    [OutputType([System.Management.Automation.ErrorRecord])]
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^ADSF\.[A-Z]+\.\d{3}$')]
        [string]$Code,

        [AllowNull()]
        [object[]]$MessageData = @(),

        [AllowNull()]
        [object]$TargetObject,

        [System.Exception]$Exception,

        [System.Management.Automation.ErrorCategory]$Category
    )

    $values = @($MessageData)
    $entry = $script:ErrorCatalog[$Code]
    if ($null -ne $entry) {
        $template = [string]$entry.Message
        $categoryName = [string]$entry.Category
    }
    else {
        $template = $script:Strings.UnknownErrorCode
        $values = @($Code)
        $categoryName = 'NotSpecified'
    }

    try {
        $text = $template -f $values
    }
    catch {
        $text = $template
    }
    $message = '[{0}] {1}' -f $Code, $text

    if (-not $PSBoundParameters.ContainsKey('Category')) {
        try {
            $Category = [System.Enum]::Parse([System.Management.Automation.ErrorCategory], $categoryName)
        }
        catch {
            $Category = [System.Management.Automation.ErrorCategory]::NotSpecified
        }
    }

    if ($null -ne $Exception) {
        $wrapped = New-Object -TypeName System.Exception -ArgumentList $message, $Exception
    }
    else {
        $wrapped = New-Object -TypeName System.Exception -ArgumentList $message
    }

    return (New-Object -TypeName System.Management.Automation.ErrorRecord -ArgumentList $wrapped, $Code, $Category, $TargetObject)
}
