function Add-ADSFLogLine {
    <#
    .SYNOPSIS
        Ajoute une ligne chaînée au journal de la session courante.
    .DESCRIPTION
        Sérialise l'entrée sans son champ Hash, calcule Hash = SHA-256(PrevHash + ligne),
        puis écrit la ligne complète. Le champ Hash est toujours le dernier de la ligne,
        ce qui permet de vérifier la chaîne sur le texte brut, sans dépendre de la façon
        dont une version de PowerShell resérialise le JSON.
    .OUTPUTS
        L'entrée écrite, avec son empreinte (ADSF.LogEntry).
    #>
    [CmdletBinding()]
    [OutputType('ADSF.LogEntry')]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Debug', 'Info', 'Warning', 'Error')]
        [string]$Level,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Message,

        [string]$Module = 'ADSF',
        [string]$Action,
        [object]$Target,
        [System.Collections.IDictionary]$Data,
        [string]$PlanId,
        [string]$OpId,
        [string]$RuleId
    )

    $session = $script:ADSFLogSession
    $sequence = $session.Seq + 1

    $normalizedData = [ordered]@{}
    if ($null -ne $Data) {
        $normalizedData = ConvertTo-ADSFLogValue -InputObject $Data -Name 'Data'
        if ($normalizedData -isnot [System.Collections.IDictionary]) {
            $normalizedData = [ordered]@{ Value = $normalizedData }
        }
    }

    $entry = [ordered]@{
        Seq      = $sequence
        Ts       = Get-ADSFUtcTimestamp
        Level    = $Level
        RunId    = $session.RunId
        Client   = $session.Client
        Mission  = $session.Mission
        Module   = $Module
        Action   = $Action
        Target   = ConvertTo-ADSFLogValue -InputObject $Target -Name 'Target'
        PlanId   = $PlanId
        OpId     = $OpId
        RuleId   = $RuleId
        Message  = $Message
        Data     = $normalizedData
        User     = $session.User
        Host     = $session.Host
        PrevHash = $session.LastHash
    }

    $json = ConvertTo-Json -InputObject $entry -Compress -Depth 12
    $hash = Get-ADSFSha256Hex -Text ($session.LastHash + $json)
    $line = $json.Substring(0, $json.Length - 1) + ',"Hash":"' + $hash + '"}'

    try {
        [System.IO.File]::AppendAllText($session.Path, $line + "`n", $script:Utf8NoBom)
    }
    catch {
        $record = New-ADSFErrorRecord -Code 'ADSF.LOG.002' -MessageData @($session.Path, $_.Exception.Message) -Exception $_.Exception -TargetObject $session.Path
        $PSCmdlet.ThrowTerminatingError($record)
    }

    $session.Seq = $sequence
    $session.LastHash = $hash

    if ($session.EventLogEnabled -and $script:LevelRank[$Level] -ge $script:LevelRank['Info']) {
        Write-ADSFEventLogEntry -Level $Level -Module $Module -Action $Action -Message $Message
    }

    $entry['Hash'] = $hash
    $output = [pscustomobject]$entry
    $output.PSObject.TypeNames.Insert(0, 'ADSF.LogEntry')
    return $output
}
