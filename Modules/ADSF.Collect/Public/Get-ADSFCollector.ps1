function Get-ADSFCollector {
    <#
    .SYNOPSIS
        Liste les collecteurs de l'instantané d'annuaire.
    .DESCRIPTION
        Renvoie, dans leur ordre d'exécution, les collecteurs qu'Invoke-ADSFCollection sait
        lancer : nom, types d'enregistrements produits et description. Tous lisent
        l'annuaire sans rien y écrire.
    .PARAMETER Name
        Ne renvoie que ces collecteurs (caractères génériques acceptés).
    .EXAMPLE
        Get-ADSFCollector | Format-Table Name, RecordTypes
    .EXAMPLE
        Get-ADSFCollector -Name 'Users', 'Groups'
    .OUTPUTS
        ADSF.Collector
    #>
    [CmdletBinding()]
    [OutputType('ADSF.Collector')]
    param(
        [string[]]$Name = @('*')
    )

    $order = 0
    foreach ($collector in $script:Collectors) {
        $order++
        $selected = $false
        foreach ($pattern in $Name) {
            if ($collector.Name -like $pattern) {
                $selected = $true
            }
        }
        if (-not $selected) {
            continue
        }
        [pscustomobject]@{
            PSTypeName  = 'ADSF.Collector'
            Order       = $order
            Name        = $collector.Name
            RecordTypes = @($collector.RecordTypes)
            Description = $script:Strings[('Collector{0}' -f $collector.Name)]
        }
    }
}
