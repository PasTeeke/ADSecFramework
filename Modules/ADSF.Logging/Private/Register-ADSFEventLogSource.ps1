function Register-ADSFEventLogSource {
    <#
    .SYNOPSIS
        Crée la source ADSecFramework du journal Application si elle n'existe pas.
    .DESCRIPTION
        La vérification comme la création demandent des droits d'administrateur local sur la
        plupart des machines : toute erreur remonte à l'appelant, qui bascule alors sur le
        journal fichier seul.
    #>
    [CmdletBinding()]
    param()

    if (-not [System.Diagnostics.EventLog]::SourceExists($script:EventLogSource)) {
        [System.Diagnostics.EventLog]::CreateEventSource($script:EventLogSource, 'Application')
    }
}
