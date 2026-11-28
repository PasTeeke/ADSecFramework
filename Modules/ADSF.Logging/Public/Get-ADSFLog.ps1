function Get-ADSFLog {
    <#
    .SYNOPSIS
        Relit un journal ADSF et filtre ses entrées.
    .DESCRIPTION
        Lit le fichier JSONL ligne par ligne et renvoie un objet ADSF.LogEntry par ligne.
        Une ligne illisible produit une erreur non bloquante et la lecture continue.
        Sans -Path, lit le journal de la session courante.
    .PARAMETER Path
        Chemin du fichier journal.
    .PARAMETER Level
        Ne renvoie que ces niveaux.
    .PARAMETER Since
        Ne renvoie que les entrées postérieures ou égales à cette date.
    .PARAMETER Module
        Ne renvoie que les entrées de ce module.
    .PARAMETER Action
        Ne renvoie que les entrées de cette action (caractères génériques acceptés).
    .PARAMETER PlanId
        Ne renvoie que les entrées de ce plan.
    .PARAMETER RuleId
        Ne renvoie que les entrées de cette règle.
    .EXAMPLE
        Get-ADSFLog -Path .\adsf.log.jsonl -Level Warning, Error
    .OUTPUTS
        ADSF.LogEntry
    #>
    [CmdletBinding()]
    [OutputType('ADSF.LogEntry')]
    param(
        [Parameter(Position = 0)]
        [string]$Path,

        [ValidateSet('Debug', 'Info', 'Warning', 'Error')]
        [string[]]$Level,

        [datetime]$Since,

        [string]$Module,

        [string]$Action,

        [string]$PlanId,

        [string]$RuleId
    )

    if ([string]::IsNullOrEmpty($Path)) {
        if ($null -eq $script:ADSFLogSession) {
            $record = New-ADSFErrorRecord -Code 'ADSF.LOG.001'
            $PSCmdlet.ThrowTerminatingError($record)
        }
        $Path = $script:ADSFLogSession.Path
    }
    $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
        $record = New-ADSFErrorRecord -Code 'ADSF.LOG.003' -MessageData @($fullPath) -TargetObject $fullPath
        $PSCmdlet.ThrowTerminatingError($record)
    }

    $sinceUtc = $null
    if ($PSBoundParameters.ContainsKey('Since')) {
        $sinceUtc = $Since.ToUniversalTime()
    }

    $lineNumber = 0
    foreach ($line in [System.IO.File]::ReadAllLines($fullPath, $script:Utf8NoBom)) {
        $lineNumber++
        if ([string]::IsNullOrWhiteSpace($line)) {
            continue
        }
        try {
            $entry = $line | ConvertFrom-Json -ErrorAction Stop
        }
        catch {
            $record = New-ADSFErrorRecord -Code 'ADSF.LOG.005' -MessageData @($lineNumber, $fullPath, $_.Exception.Message) -TargetObject $fullPath
            $PSCmdlet.WriteError($record)
            continue
        }

        if ($Level -and ($Level -notcontains [string]$entry.Level)) { continue }
        if ($Module -and ([string]$entry.Module -ne $Module)) { continue }
        if ($Action -and ([string]$entry.Action -notlike $Action)) { continue }
        if ($PlanId -and ([string]$entry.PlanId -ne $PlanId)) { continue }
        if ($RuleId -and ([string]$entry.RuleId -ne $RuleId)) { continue }
        if ($null -ne $sinceUtc) {
            # PowerShell 7 convertit déjà les dates ISO en DateTime ; PowerShell 5.1 les laisse en chaîne.
            if ($entry.Ts -is [datetime]) {
                $timestamp = $entry.Ts.ToUniversalTime()
            }
            else {
                $timestamp = [datetime]::Parse([string]$entry.Ts, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::AdjustToUniversal)
            }
            if ($timestamp -lt $sinceUtc) { continue }
        }

        $entry.PSObject.TypeNames.Insert(0, 'ADSF.LogEntry')
        $entry
    }
}
