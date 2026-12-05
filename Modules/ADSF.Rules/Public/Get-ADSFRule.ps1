function Get-ADSFRule {
    <#
    .SYNOPSIS
        Liste les règles du catalogue d'audit.
    .DESCRIPTION
        Lit les fiches de Rules/Catalog, chacune validée contre le schéma Rule. Une fiche non
        conforme produit l'erreur non bloquante ADSF.RULE.002 et n'est pas renvoyée. Les
        règles retirées (Deprecated) ne sont renvoyées qu'avec -IncludeDeprecated.
    .PARAMETER Id
        Ne renvoie que ces règles (caractères génériques acceptés, par exemple ADSF-KRB-*).
    .PARAMETER Category
        Ne renvoie que ces catégories (PRIV, ACC, KRB, DC, GPO...).
    .PARAMETER Severity
        Ne renvoie que ces gravités.
    .PARAMETER IncludeDeprecated
        Renvoie aussi les règles retirées.
    .EXAMPLE
        Get-ADSFRule -Category KRB | Format-Table Id, Severity, Name
    .EXAMPLE
        Get-ADSFRule -Id 'ADSF-GPO-001' | Select-Object -ExpandProperty References
    .OUTPUTS
        ADSF.Rule
    #>
    [CmdletBinding()]
    [OutputType('ADSF.Rule')]
    param(
        [string[]]$Id = @('*'),

        [string[]]$Category,

        [ValidateSet('Critical', 'High', 'Medium', 'Low', 'Info')]
        [string[]]$Severity,

        [switch]$IncludeDeprecated
    )

    foreach ($file in Read-ADSFRuleFile -CatalogPath $script:CatalogPath) {
        if ($null -eq $file.Data) {
            $details = @($file.Validation.Errors | ForEach-Object -Process { '{0} : {1}' -f $_.Path, $_.Message }) -join ' ; '
            $record = New-ADSFErrorRecord -Code 'ADSF.RULE.002' -MessageData @($file.Path, $details) -TargetObject $file.Validation
            $PSCmdlet.WriteError($record)
            continue
        }
        $rule = ConvertTo-ADSFRuleObject -Data $file.Data -Path $file.Path
        if ($rule.Deprecated -and -not $IncludeDeprecated) {
            continue
        }
        $match = $false
        foreach ($pattern in $Id) {
            if ($rule.Id -like $pattern) {
                $match = $true
            }
        }
        if (-not $match) {
            continue
        }
        if ($null -ne $Category -and @($Category) -notcontains $rule.Category) {
            continue
        }
        if ($null -ne $Severity -and @($Severity) -notcontains $rule.Severity) {
            continue
        }
        $rule
    }
}
