function Test-ADSFSnapshotIntegrity {
    <#
    .SYNOPSIS
        Vérifie qu'un instantané d'annuaire n'a pas été modifié depuis sa collecte.
    .DESCRIPTION
        Relit le manifeste snapshot.json et contrôle :
        - la version de format ;
        - l'empreinte SHA-256 du fichier de données ;
        - le nombre de lignes, et que chaque ligne est un objet JSON portant Type et Id ;
        - le nombre d'enregistrements de chaque type.
        Avec -LogPath, contrôle aussi la chaîne du journal de la session et vérifie que la fin
        de collecte de cet instantané y est consignée avec la même empreinte. Le manifeste seul
        ne prouve rien s'il a été réécrit avec les données : le journal chaîné, dont
        l'empreinte finale est remise au client, le prouve.
    .PARAMETER Path
        Dossier de session, manifeste snapshot.json ou fichier snapshot.ndjson. Par défaut,
        dossier de la session ouverte.
    .PARAMETER LogPath
        Journal de la session (adsf.log.jsonl) à confronter au manifeste.
    .EXAMPLE
        Test-ADSFSnapshotIntegrity -Path .\RUN-20261128-101500-1a2b
    .EXAMPLE
        Test-ADSFSnapshotIntegrity -Path .\RUN-20261128-101500-1a2b -LogPath .\RUN-20261128-101500-1a2b\adsf.log.jsonl
    .OUTPUTS
        ADSF.ValidationResult. Data contient SnapshotId, LineCount et Sha256.
    #>
    [CmdletBinding()]
    [OutputType('ADSF.ValidationResult')]
    param(
        [Parameter(Position = 0)]
        [string]$Path,

        [string]$LogPath
    )

    $manifestPath = Resolve-ADSFSnapshotManifestPath -Path $Path
    if ($null -eq $manifestPath) {
        $record = New-ADSFErrorRecord -Code 'ADSF.CORE.003'
        $PSCmdlet.ThrowTerminatingError($record)
    }
    $manifest = Read-ADSFSnapshotManifest -Path $manifestPath
    $errors = [System.Collections.Generic.List[object]]::new()
    $code = 'ADSF.COL.005'

    if ([string]$manifest.FormatVersion -ne $script:SnapshotFormatVersion) {
        $errors.Add((New-ADSFValidationIssue -Path 'FormatVersion' -Message ($script:Strings.ReasonFormat -f $manifest.FormatVersion) -Code $code))
    }

    $dataPath = Join-Path -Path (Split-Path -Path $manifestPath -Parent) -ChildPath ([System.IO.Path]::GetFileName([string]$manifest.DataFile))
    $computedHash = $null
    $lines = 0
    if (-not (Test-Path -LiteralPath $dataPath -PathType Leaf)) {
        $errors.Add((New-ADSFValidationIssue -Path 'DataFile' -Message ($script:Strings.ReasonDataMissing -f $dataPath) -Code $code))
    }
    else {
        $computedHash = Get-ADSFFileSha256 -Path $dataPath
        if ($computedHash -ne [string]$manifest.Sha256) {
            $errors.Add((New-ADSFValidationIssue -Path 'Sha256' -Message ($script:Strings.ReasonHash -f $manifest.Sha256, $computedHash) -Code $code))
        }
        $counts = @{}
        $badLine = $null
        foreach ($line in [System.IO.File]::ReadAllLines($dataPath, $script:Utf8NoBom)) {
            if ([string]::IsNullOrWhiteSpace($line)) {
                continue
            }
            $lines++
            if ($null -ne $badLine) {
                continue
            }
            try {
                $item = $line | ConvertFrom-Json -ErrorAction Stop
                $type = [string](Get-ADSFRawValue -InputObject $item -Name 'Type')
                if ([string]::IsNullOrEmpty($type) -or $null -eq $item.PSObject.Properties['Id']) {
                    throw 'Type'
                }
                if ($counts.ContainsKey($type)) { $counts[$type]++ } else { $counts[$type] = 1 }
            }
            catch {
                $badLine = $lines
            }
        }
        if ($null -ne $badLine) {
            $errors.Add((New-ADSFValidationIssue -Path ('Line[{0}]' -f $badLine) -Message ($script:Strings.ReasonLine -f $badLine) -Code $code))
        }
        if ($lines -ne [int]$manifest.LineCount) {
            $errors.Add((New-ADSFValidationIssue -Path 'LineCount' -Message ($script:Strings.ReasonLineCount -f $manifest.LineCount, $lines) -Code $code))
        }
        $expectedTypes = @{}
        foreach ($property in $manifest.RecordCounts.PSObject.Properties) {
            $expectedTypes[$property.Name] = [int]$property.Value
        }
        foreach ($type in @(@($expectedTypes.Keys) + @($counts.Keys) | Sort-Object -Unique)) {
            $expected = 0
            $read = 0
            if ($expectedTypes.ContainsKey($type)) { $expected = $expectedTypes[$type] }
            if ($counts.ContainsKey($type)) { $read = $counts[$type] }
            if ($expected -ne $read) {
                $errors.Add((New-ADSFValidationIssue -Path ('RecordCounts.{0}' -f $type) -Message ($script:Strings.ReasonTypeCount -f $type, $expected, $read) -Code $code))
            }
        }
    }

    if ($PSBoundParameters.ContainsKey('LogPath')) {
        $logCheck = Test-ADSFLogIntegrity -Path $LogPath
        if ($logCheck.Status -eq 'Fail') {
            $errors.Add((New-ADSFValidationIssue -Path 'Log' -Message ($script:Strings.ReasonLogBroken -f $logCheck.Message) -Code $code))
        }
        else {
            $completions = @(Get-ADSFLog -Path $LogPath -Module 'ADSF.Collect' -Action 'Collect.Complete' -ErrorAction SilentlyContinue | Where-Object -FilterScript {
                    $null -ne $_.Data -and [string](Get-ADSFRawValue -InputObject $_.Data -Name 'SnapshotId') -eq [string]$manifest.SnapshotId
                })
            if ($completions.Count -eq 0) {
                $errors.Add((New-ADSFValidationIssue -Path 'Log' -Message ($script:Strings.ReasonLogMissing -f $manifest.SnapshotId) -Code $code))
            }
            else {
                $loggedHash = [string](Get-ADSFRawValue -InputObject $completions[-1].Data -Name 'Sha256')
                if ($loggedHash -ne [string]$manifest.Sha256) {
                    $errors.Add((New-ADSFValidationIssue -Path 'Log' -Message ($script:Strings.ReasonLogHash -f $loggedHash, $manifest.Sha256) -Code $code))
                }
            }
        }
    }

    $data = [ordered]@{
        SnapshotId = [string]$manifest.SnapshotId
        LineCount  = $lines
        Sha256     = $computedHash
    }
    if ($errors.Count -gt 0) {
        return (New-ADSFValidationResult -Name 'SnapshotIntegrity' -Message ($script:Strings.SnapshotBroken -f $errors.Count) -Target $manifestPath -Errors $errors.ToArray() -Code $code -Data $data)
    }
    return (New-ADSFValidationResult -Name 'SnapshotIntegrity' -Message ($script:Strings.SnapshotIntact -f $manifest.SnapshotId, $lines, $computedHash) -Target $manifestPath -Data $data)
}
