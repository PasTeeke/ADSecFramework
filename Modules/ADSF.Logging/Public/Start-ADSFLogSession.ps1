function Start-ADSFLogSession {
    <#
    .SYNOPSIS
        Ouvre le journal chaîné d'une exécution ADSF.
    .DESCRIPTION
        Crée (ou reprend) un fichier JSONL dont chaque ligne porte l'empreinte SHA-256
        de la précédente. Si le fichier existe déjà, la chaîne reprend à sa dernière ligne.
        Une seule session de journal est active à la fois dans la session PowerShell.
        Avec -EnableEventLog, les événements de niveau Info et plus sont aussi écrits dans le
        journal Application de Windows (source ADSecFramework). Si la source n'existe pas et
        ne peut pas être créée (droits d'administrateur local requis), un avertissement est
        émis et seul le journal fichier est utilisé.
    .PARAMETER RunId
        Identifiant de l'exécution, repris dans chaque ligne.
    .PARAMETER Path
        Chemin du fichier journal (.jsonl). Le dossier est créé si nécessaire.
    .PARAMETER Client
        Nom du client, repris dans chaque ligne.
    .PARAMETER Mission
        Référence de la mission, reprise dans chaque ligne.
    .PARAMETER MinimumLevel
        Niveau minimal enregistré : Debug, Info (défaut), Warning ou Error.
    .PARAMETER EnableEventLog
        Écrit aussi dans le journal d'événements Windows.
    .PARAMETER Force
        Remplace une session de journal déjà ouverte (sans la fermer proprement).
    .EXAMPLE
        Start-ADSFLogSession -RunId 'RUN-20261121-105312-7f3a' -Path 'C:\ProgramData\ADSecFramework\ClientA\M-2026-014\RUN-20261121-105312-7f3a\adsf.log.jsonl' -Client 'ClientA' -Mission 'M-2026-014'
    .OUTPUTS
        ADSF.LogSession
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType('ADSF.LogSession')]
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_.-]{0,99}$')]
        [string]$RunId,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [string]$Client,

        [string]$Mission,

        [ValidateSet('Debug', 'Info', 'Warning', 'Error')]
        [string]$MinimumLevel = 'Info',

        [switch]$EnableEventLog,

        [switch]$Force
    )

    if ($null -ne $script:ADSFLogSession -and -not $Force) {
        $record = New-ADSFErrorRecord -Code 'ADSF.LOG.004' -MessageData @($script:ADSFLogSession.RunId) -TargetObject $script:ADSFLogSession.Path
        $PSCmdlet.ThrowTerminatingError($record)
    }

    $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    if (-not $PSCmdlet.ShouldProcess($fullPath, $script:Strings.ShouldProcessStart)) {
        return
    }

    $directory = [System.IO.Path]::GetDirectoryName($fullPath)
    if (-not [string]::IsNullOrEmpty($directory) -and -not (Test-Path -LiteralPath $directory)) {
        $null = New-Item -Path $directory -ItemType Directory -Force -ErrorAction Stop
    }

    # Reprise d'un journal existant : la chaîne continue après la dernière ligne.
    $sequence = 0
    $lastHash = $script:GenesisHash
    $resumed = $false
    $previousFinalHash = $null
    if (Test-Path -LiteralPath $fullPath) {
        $lines = @([System.IO.File]::ReadAllLines($fullPath, $script:Utf8NoBom) | Where-Object -FilterScript { -not [string]::IsNullOrWhiteSpace($_) })
        if ($lines.Count -gt 0) {
            $lastLine = $lines[$lines.Count - 1]
            $marker = $lastLine.LastIndexOf(',"Hash":"')
            if ($marker -lt 0) {
                $record = New-ADSFErrorRecord -Code 'ADSF.LOG.005' -MessageData @($lines.Count, $fullPath, $script:Strings.ReasonNoHash) -TargetObject $fullPath
                $PSCmdlet.ThrowTerminatingError($record)
            }
            $lastHash = $lastLine.Substring($marker + 9, 64)
            $parsed = $lastLine | ConvertFrom-Json
            $sequence = [int]$parsed.Seq
            $resumed = $true
        }
        # Le journal reprend : son ancien fichier de clôture n'est plus valable.
        $finalPath = $fullPath + '.final.json'
        if (Test-Path -LiteralPath $finalPath -PathType Leaf) {
            $previousFinal = [System.IO.File]::ReadAllText($finalPath, $script:Utf8NoBom) | ConvertFrom-Json
            $previousFinalHash = [string]$previousFinal.FinalHash
            Remove-Item -LiteralPath $finalPath -Force
        }
    }

    $eventLogEnabled = $false
    if ($EnableEventLog) {
        if (-not (Test-ADSFWindowsPlatform)) {
            Write-Warning -Message $script:Strings.EventLogNotWindows
        }
        else {
            try {
                Register-ADSFEventLogSource
                $eventLogEnabled = $true
            }
            catch {
                Write-Warning -Message ($script:Strings.EventLogUnavailable -f $_.Exception.Message)
            }
        }
    }

    $script:ADSFLogSession = [pscustomobject]@{
        PSTypeName      = 'ADSF.LogSession'
        RunId           = $RunId
        Path            = $fullPath
        Client          = $Client
        Mission         = $Mission
        MinimumLevel    = $MinimumLevel
        EventLogEnabled = $eventLogEnabled
        StartedAt       = Get-ADSFUtcTimestamp
        Seq             = $sequence
        LastHash        = $lastHash
        User            = '{0}\{1}' -f [System.Environment]::UserDomainName, [System.Environment]::UserName
        Host            = [System.Environment]::MachineName
        Closed          = $false
        FinalHash       = $null
    }

    $data = [ordered]@{
        PSVersion       = $PSVersionTable.PSVersion.ToString()
        PSEdition       = $PSVersionTable.PSEdition
        OSVersion       = [System.Environment]::OSVersion.VersionString
        ModuleVersion   = $MyInvocation.MyCommand.Module.Version.ToString()
        MinimumLevel    = $MinimumLevel
        EventLogEnabled = $eventLogEnabled
        Resumed         = $resumed
        PreviousFinal   = $previousFinalHash
    }
    $null = Add-ADSFLogLine -Level 'Info' -Message $script:Strings.SessionStartMessage -Module 'ADSF.Logging' -Action 'Session.Start' -Data $data

    if ($resumed) {
        Write-Verbose -Message ($script:Strings.SessionResumed -f $sequence, $fullPath)
    }
    else {
        Write-Verbose -Message ($script:Strings.SessionStarted -f $fullPath)
    }
    return $script:ADSFLogSession
}
