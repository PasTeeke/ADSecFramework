function Exit-ADSFMission {
    <#
    .SYNOPSIS
        Ferme la session de mission ouverte : journal, archive des sorties, purge éventuelle.
    .DESCRIPTION
        1. Écrit la ligne de fermeture et ferme le journal chaîné (empreinte finale).
        2. Marque la session comme fermée dans session.json.
        3. Archive le dossier de session en <Mission>\<RunId>.zip et écrit son empreinte
           SHA-256 dans <RunId>.zip.sha256.
        4. Avec -RemoveOutput, supprime ensuite le dossier en clair (Remove-ADSFMissionData,
           avec confirmation), en conservant l'archive à récupérer.
        Les identifiants de la session sont effacés de la mémoire du module.
        L'empreinte finale du journal est à reprendre dans le rapport remis au client.
    .PARAMETER RemoveOutput
        Supprime le dossier de session en clair après archivage, typiquement sur une machine
        du client une fois l'archive récupérée.
    .EXAMPLE
        Exit-ADSFMission
    .EXAMPLE
        Exit-ADSFMission -RemoveOutput
    .OUTPUTS
        ADSF.SessionSummary
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType('ADSF.SessionSummary')]
    param(
        [switch]$RemoveOutput
    )

    $context = $script:ADSFContext
    if ($null -eq $context) {
        $record = New-ADSFErrorRecord -Code 'ADSF.CORE.003'
        $PSCmdlet.ThrowTerminatingError($record)
    }
    if (-not $PSCmdlet.ShouldProcess($context.OutputPath, $script:Strings.ShouldProcessExit)) {
        return
    }

    Write-ADSFLog -Module 'ADSF.Core' -Action 'Mission.Exit' -Message ($script:Strings.MissionExit -f $context.RunId, $context.LogPath, '-')
    $logSession = Stop-ADSFLogSession -Confirm:$false
    $finalHash = $null
    if ($null -ne $logSession) {
        $finalHash = $logSession.FinalHash
    }

    $warnings = 0
    $errors = 0
    foreach ($entry in @(Get-ADSFLog -Path $context.LogPath -ErrorAction SilentlyContinue)) {
        if ($entry.Level -eq 'Warning') { $warnings++ }
        if ($entry.Level -eq 'Error') { $errors++ }
    }

    $endedAt = Get-ADSFUtcTimestamp
    $sessionFile = Join-Path -Path $context.OutputPath -ChildPath 'session.json'
    $sessionInfo = [ordered]@{
        RunId            = $context.RunId
        Client           = $context.Client
        Mission          = $context.MissionReference
        Mode             = $context.Mode
        ExecutionProfile = $context.ExecutionProfile
        Domain           = $context.Domain
        Server           = $context.Server
        StartedAt        = $context.StartedAt
        EndedAt          = $endedAt
        Closed           = $true
        FinalHash        = $finalHash
        Warnings         = $warnings
        Errors           = $errors
    }
    Write-ADSFJsonFile -Path $sessionFile -InputObject $sessionInfo

    $archivePath = Join-Path -Path $context.MissionPath -ChildPath ('{0}.zip' -f $context.RunId)
    Compress-Archive -Path (Join-Path -Path $context.OutputPath -ChildPath '*') -DestinationPath $archivePath -CompressionLevel Optimal -Force -ErrorAction Stop
    $archiveHash = Get-ADSFSha256Hex -Path $archivePath
    [System.IO.File]::WriteAllText($archivePath + '.sha256', ('{0}  {1}.zip' -f $archiveHash, $context.RunId) + "`n", $script:Utf8NoBom)
    Write-Verbose -Message ($script:Strings.MissionArchive -f $archivePath, $archiveHash)

    $script:ADSFContext = $null
    $script:ADSFCredential = $null
    $script:PrincipalCache = @{}

    $removed = $false
    if ($RemoveOutput) {
        $purge = Remove-ADSFMissionData -Client $context.Client -MissionReference $context.MissionReference -RunId $context.RunId -KeepArchive -SettingsPath $context.Settings.SourcePath
        $removed = ($null -ne $purge)
    }

    $started = [datetime]::Parse($context.StartedAt, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::AdjustToUniversal)
    $ended = [datetime]::Parse($endedAt, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::AdjustToUniversal)

    return [pscustomobject]@{
        PSTypeName       = 'ADSF.SessionSummary'
        RunId            = $context.RunId
        Client           = $context.Client
        MissionReference = $context.MissionReference
        StartedAt        = $context.StartedAt
        EndedAt          = $endedAt
        Duration         = ($ended - $started).ToString('hh\:mm\:ss')
        LogPath          = $context.LogPath
        FinalHash        = $finalHash
        ArchivePath      = $archivePath
        ArchiveSha256    = $archiveHash
        Warnings         = $warnings
        Errors           = $errors
        OutputRemoved    = $removed
    }
}
