function Get-ADSFCollection {
    <#
    .SYNOPSIS
        Liste les collections du snapshot : nom, fichier, types d'enregistrements, profil requis.
    .DESCRIPTION
        Renvoie, dans leur ordre d'exécution, les collections que New-ADSFSnapshot sait lire.
        Toutes lisent l'annuaire ou le SYSVOL sans rien y écrire, et toutes fonctionnent avec le
        profil Standard (compte du domaine sans privilège). Un compte sans délégation ne voit
        pas tout : les PSO et certains attributs restent invisibles, ce que le nombre
        d'enregistrements du manifeste permet de repérer.
    .PARAMETER Name
        Ne renvoie que ces collections (caractères génériques acceptés).
    .EXAMPLE
        Get-ADSFCollection | Format-Table Order, Name, File, RecordTypes
    .EXAMPLE
        Get-ADSFCollection -Name 'gpo*'
    .OUTPUTS
        ADSF.Collection
    #>
    [CmdletBinding()]
    [OutputType('ADSF.Collection')]
    param(
        [string[]]$Name = @('*')
    )

    $order = 0
    foreach ($collection in $script:Collections) {
        $order++
        $selected = $false
        foreach ($pattern in $Name) {
            if ($collection.Name -like $pattern) {
                $selected = $true
            }
        }
        if (-not $selected) {
            continue
        }
        [pscustomobject]@{
            PSTypeName  = 'ADSF.Collection'
            Order       = $order
            Name        = $collection.Name
            File        = '{0}.ndjson' -f $collection.Name
            RecordTypes = @($collection.RecordTypes)
            Profile     = 'Standard'
            Description = $script:Strings[('Collection_{0}' -f $collection.Name)]
        }
    }
}
