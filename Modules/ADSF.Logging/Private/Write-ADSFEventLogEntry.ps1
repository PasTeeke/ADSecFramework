function Write-ADSFEventLogEntry {
    <#
    .SYNOPSIS
        Écrit un événement dans le journal Application de Windows, sous la source ADSecFramework.
    .DESCRIPTION
        Identifiant = base du module (1000 Core, 2000 Logging, 3000 Configuration, 4000 Discovery, 5000 Inventory, 6000 Rules, 7000 Audit, 8000 Reporting, 9000 autres)
        + 1 pour Information, 2 pour Avertissement, 3 pour Erreur.
        Une erreur d'écriture désactive le journal Windows pour la session, sans interrompre le traitement.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Debug', 'Info', 'Warning', 'Error')]
        [string]$Level,

        [string]$Module,
        [string]$Action,

        [AllowEmptyString()]
        [string]$Message
    )

    $base = 9000
    if ($Module -and $script:EventIdBase.ContainsKey($Module)) {
        $base = $script:EventIdBase[$Module]
    }
    switch ($Level) {
        'Error' {
            $entryType = [System.Diagnostics.EventLogEntryType]::Error
            $offset = 3
        }
        'Warning' {
            $entryType = [System.Diagnostics.EventLogEntryType]::Warning
            $offset = 2
        }
        default {
            $entryType = [System.Diagnostics.EventLogEntryType]::Information
            $offset = 1
        }
    }

    $text = '{0} | {1} | {2} | RunId {3}' -f $Module, $Action, $Message, $script:ADSFLogSession.RunId
    try {
        [System.Diagnostics.EventLog]::WriteEntry($script:EventLogSource, $text, $entryType, ($base + $offset))
    }
    catch {
        $script:ADSFLogSession.EventLogEnabled = $false
        Write-Warning -Message ($script:Strings.EventLogUnavailable -f $_.Exception.Message)
    }
}
