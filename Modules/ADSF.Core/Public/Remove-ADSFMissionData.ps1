function Remove-ADSFMissionData {
    <#
    .SYNOPSIS
        Purge les données d'une session, d'une mission, ou des missions arrivées à échéance.
    .DESCRIPTION
        Trois usages :
          -RunId   : dossier d'une session (avec -KeepArchive, l'archive .zip est conservée) ;
          -MissionReference seul : tout le dossier d'une mission ;
          -Expired : toutes les missions dont la date de fin plus la durée de conservation
                     (lues dans mission.json) est dépassée.
        Garde-fous : un chemin hors du dossier de sortie d'ADSF, le dossier de sortie lui-même
        ou le dossier des profils sont refusés (ADSF.CORE.050) ; le dossier d'une session
        ouverte est refusé (ADSF.CORE.052). Chaque purge est confirmée (ConfirmImpact High) et
        consignée dans <OutputRoot>\purges.jsonl avec l'empreinte de l'inventaire supprimé.
        Limite : sur un SSD, supprimer un fichier ne garantit pas sa destruction physique.
    .PARAMETER Client
        Nom du client.
    .PARAMETER MissionReference
        Référence de la mission.
    .PARAMETER RunId
        Identifiant de la session à purger.
    .PARAMETER KeepArchive
        Conserve <RunId>.zip et son empreinte.
    .PARAMETER Expired
        Purge toutes les missions arrivées à échéance.
    .PARAMETER SettingsPath
        Fichier de paramètres à utiliser.
    .PARAMETER Force
        Supprime sans demander de confirmation.
    .EXAMPLE
        Remove-ADSFMissionData -Client 'ClientA' -MissionReference 'M-2026-014' -RunId 'RUN-20261121-105312-7f3a' -KeepArchive
    .EXAMPLE
        Remove-ADSFMissionData -Expired -WhatIf
    .OUTPUTS
        ADSF.PurgeResult
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Data désigne ici un ensemble de données de mission, terme du dossier d''architecture.')]
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High', DefaultParameterSetName = 'Mission')]
    [OutputType('ADSF.PurgeResult')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Run')]
        [Parameter(Mandatory, ParameterSetName = 'Mission')]
        [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$')]
        [string]$Client,

        [Parameter(Mandatory, ParameterSetName = 'Run')]
        [Parameter(Mandatory, ParameterSetName = 'Mission')]
        [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$')]
        [string]$MissionReference,

        [Parameter(Mandatory, ParameterSetName = 'Run')]
        [ValidatePattern('^RUN-\d{8}-\d{6}-[0-9a-f]{4}$')]
        [string]$RunId,

        [Parameter(ParameterSetName = 'Run')]
        [switch]$KeepArchive,

        [Parameter(Mandatory, ParameterSetName = 'Expired')]
        [switch]$Expired,

        [string]$SettingsPath,

        [switch]$Force
    )

    if ($Force -and -not $PSBoundParameters.ContainsKey('Confirm')) {
        $ConfirmPreference = 'None'
    }

    $settingParameters = @{}
    if (-not [string]::IsNullOrEmpty($SettingsPath)) {
        $settingParameters['Path'] = $SettingsPath
    }
    $settings = Get-ADSFSetting @settingParameters
    $outputRoot = $settings.OutputRoot
    $culture = [System.Globalization.CultureInfo]::InvariantCulture

    # Cibles : liste de chemins (dossiers ou fichiers) à supprimer ensemble.
    $targets = [System.Collections.Generic.List[object]]::new()
    switch ($PSCmdlet.ParameterSetName) {
        'Run' {
            $missionPath = Join-Path -Path (Join-Path -Path $outputRoot -ChildPath $Client) -ChildPath $MissionReference
            $items = @(Join-Path -Path $missionPath -ChildPath $RunId)
            if (-not $KeepArchive) {
                $items += Join-Path -Path $missionPath -ChildPath ('{0}.zip' -f $RunId)
                $items += Join-Path -Path $missionPath -ChildPath ('{0}.zip.sha256' -f $RunId)
            }
            $targets.Add([pscustomobject]@{ Label = $RunId; Client = $Client; Mission = $MissionReference; Items = $items })
        }
        'Mission' {
            $missionPath = Join-Path -Path (Join-Path -Path $outputRoot -ChildPath $Client) -ChildPath $MissionReference
            $targets.Add([pscustomobject]@{ Label = $MissionReference; Client = $Client; Mission = $MissionReference; Items = @($missionPath) })
        }
        'Expired' {
            # -Expired:$false : aucune mission n'est sélectionnée.
            if (-not $Expired.IsPresent) {
                break
            }
            $today = (Get-Date).Date
            # Parcours littéral <OutputRoot>\<Client>\<Mission>\mission.json : aucun caractère
            # générique, pour qu'un nom de dossier contenant [ ou * ne change pas la sélection.
            $missionFiles = [System.Collections.Generic.List[System.IO.FileInfo]]::new()
            if (Test-Path -LiteralPath $outputRoot -PathType Container) {
                foreach ($clientFolder in @(Get-ChildItem -LiteralPath $outputRoot -Directory -ErrorAction SilentlyContinue)) {
                    foreach ($missionFolder in @(Get-ChildItem -LiteralPath $clientFolder.FullName -Directory -ErrorAction SilentlyContinue)) {
                        $candidate = Join-Path -Path $missionFolder.FullName -ChildPath 'mission.json'
                        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                            $missionFiles.Add((Get-Item -LiteralPath $candidate))
                        }
                    }
                }
            }
            foreach ($missionFile in $missionFiles) {
                try {
                    $info = [System.IO.File]::ReadAllText($missionFile.FullName, $script:Utf8NoBom) | ConvertFrom-Json -ErrorAction Stop
                    $endDate = [datetime]::ParseExact([string]$info.EndDate, 'yyyy-MM-dd', $culture)
                    $retention = [int]$info.RetentionDays
                }
                catch {
                    Write-Warning -Message ($script:Strings.PurgeMissionJsonUnreadable -f $missionFile.FullName)
                    continue
                }
                if ($endDate.AddDays($retention) -lt $today) {
                    $targets.Add([pscustomobject]@{ Label = [string]$info.Reference; Client = [string]$info.Client; Mission = [string]$info.Reference; Items = @($missionFile.DirectoryName) })
                }
            }
            if ($targets.Count -eq 0) {
                Write-Verbose -Message $script:Strings.PurgeNothingExpired
                return
            }
        }
    }

    foreach ($target in $targets) {
        $existing = @($target.Items | Where-Object -FilterScript { Test-Path -LiteralPath $_ })
        if ($existing.Count -eq 0) {
            $record = New-ADSFErrorRecord -Code 'ADSF.CORE.051' -MessageData @($target.Items[0]) -TargetObject $target.Items[0]
            $PSCmdlet.WriteError($record)
            continue
        }

        # Garde-fous sur chaque chemin.
        $refused = $false
        foreach ($item in $existing) {
            $protected = (-not (Test-ADSFPathWithin -Path $item -Root $outputRoot)) -or
                (Test-ADSFPathWithin -Path $settings.ProfilesPath -Root $item) -or
                ([System.IO.Path]::GetFullPath($item).TrimEnd('\', '/') -eq [System.IO.Path]::GetFullPath($settings.ProfilesPath).TrimEnd('\', '/'))
            if ($protected) {
                $record = New-ADSFErrorRecord -Code 'ADSF.CORE.050' -MessageData @($item) -TargetObject $item
                $PSCmdlet.WriteError($record)
                $refused = $true
                break
            }
            if ($null -ne $script:ADSFContext -and -not [string]::IsNullOrEmpty([string]$script:ADSFContext.OutputPath)) {
                $active = [string]$script:ADSFContext.OutputPath
                if ((Test-ADSFPathWithin -Path $active -Root $item) -or ([System.IO.Path]::GetFullPath($active).TrimEnd('\', '/') -eq [System.IO.Path]::GetFullPath($item).TrimEnd('\', '/'))) {
                    $record = New-ADSFErrorRecord -Code 'ADSF.CORE.052' -MessageData @($item) -TargetObject $item
                    $PSCmdlet.WriteError($record)
                    $refused = $true
                    break
                }
            }
        }
        if ($refused) {
            continue
        }

        if (-not $PSCmdlet.ShouldProcess(($existing -join ', '), $script:Strings.ShouldProcessPurge)) {
            continue
        }

        # Inventaire avant suppression : chemin relatif, taille, date de modification.
        $inventory = [System.Collections.Generic.List[string]]::new()
        $fileCount = 0
        $byteCount = [long]0
        foreach ($item in $existing) {
            $files = @()
            if (Test-Path -LiteralPath $item -PathType Container) {
                $files = @(Get-ChildItem -LiteralPath $item -Recurse -File -Force -ErrorAction SilentlyContinue)
            }
            else {
                $files = @(Get-Item -LiteralPath $item -Force)
            }
            foreach ($file in $files) {
                $fileCount++
                $byteCount += $file.Length
                $inventory.Add(('{0}|{1}|{2}' -f $file.FullName.Substring($outputRoot.Length), $file.Length, $file.LastWriteTimeUtc.ToString('o', $culture)))
            }
        }
        $sorted = [string[]]$inventory.ToArray()
        [System.Array]::Sort($sorted, [System.StringComparer]::Ordinal)
        $inventoryHash = Get-ADSFSha256Hex -Text ($sorted -join "`n")

        foreach ($item in $existing) {
            Remove-Item -LiteralPath $item -Recurse -Force -ErrorAction Stop
        }

        $purgedAt = Get-ADSFUtcTimestamp
        $record = [ordered]@{
            Ts            = $purgedAt
            Client        = $target.Client
            Mission       = $target.Mission
            Label         = $target.Label
            Paths         = $existing
            Files         = $fileCount
            Bytes         = $byteCount
            InventoryHash = $inventoryHash
            User          = '{0}\{1}' -f [System.Environment]::UserDomainName, [System.Environment]::UserName
            Host          = [System.Environment]::MachineName
        }
        $line = ConvertTo-Json -InputObject $record -Compress -Depth 4
        if (-not (Test-Path -LiteralPath $outputRoot)) {
            $null = New-Item -Path $outputRoot -ItemType Directory -Force
        }
        [System.IO.File]::AppendAllText((Join-Path -Path $outputRoot -ChildPath 'purges.jsonl'), $line + "`n", $script:Utf8NoBom)
        Write-ADSFLog -Level 'Warning' -Module 'ADSF.Core' -Action 'Mission.Purge' -Message ($script:Strings.PurgeDone -f ($existing -join ', '), $fileCount, $byteCount) -Data $record
        Write-Verbose -Message ($script:Strings.PurgeDone -f ($existing -join ', '), $fileCount, $byteCount)

        [pscustomobject]@{
            PSTypeName    = 'ADSF.PurgeResult'
            Client        = $target.Client
            Mission       = $target.Mission
            Paths         = $existing
            Files         = $fileCount
            Bytes         = $byteCount
            InventoryHash = $inventoryHash
            PurgedAt      = $purgedAt
        }
    }
}
