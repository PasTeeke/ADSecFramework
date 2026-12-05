function Test-ADSFSnapshot {
    <#
    .SYNOPSIS
        Vérifie qu'un snapshot est conforme à son schéma et n'a pas été modifié depuis sa collecte.
    .DESCRIPTION
        Contrôle, dans l'ordre :
        - le manifeste contre le schéma SnapshotManifest ;
        - pour chaque collection collectée : présence du fichier, empreinte SHA-256, nombre de
          lignes et nombre d'enregistrements par type ;
        - chaque ligne contre le schéma SnapshotRecord (enveloppe et champs du type) ;
        - l'absence de fichier .ndjson que le manifeste ne déclare pas.
        Un snapshot déjà contrôlé sans erreur dans la même session PowerShell n'est contrôlé
        ensuite que par ses empreintes (manifeste et fichiers) : le schéma ne peut pas avoir
        changé si aucune empreinte n'a changé.
        Avec -LogPath, contrôle aussi la chaîne du journal de la session et vérifie que la fin
        de ce snapshot y est consignée avec l'empreinte du manifeste : un snapshot réécrit avec
        son manifeste est alors détecté.
    .PARAMETER Path
        Dossier du snapshot ou son manifest.json. Par défaut, le dernier snapshot de la
        session ouverte.
    .PARAMETER LogPath
        Journal de la session (adsf.log.jsonl) à confronter au manifeste.
    .EXAMPLE
        Test-ADSFSnapshot
    .EXAMPLE
        Test-ADSFSnapshot -Path .\RUN-20261128-101500-1a2b\Snapshot\SNP-20261128-101530-9f3c -LogPath .\RUN-20261128-101500-1a2b\adsf.log.jsonl
    .OUTPUTS
        ADSF.ValidationResult. Data contient SnapshotId, RecordCount et ManifestSha256.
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
        $record = New-ADSFErrorRecord -Code 'ADSF.INV.002' -MessageData @($script:Strings.NoSessionSnapshot)
        $PSCmdlet.ThrowTerminatingError($record)
    }
    # Sans try, une erreur levée par une autre fonction ne terminerait que l'instruction.
    try {
        $manifest = Read-ADSFSnapshotManifest -Path $manifestPath
    }
    catch {
        $PSCmdlet.ThrowTerminatingError($_)
    }
    $folder = Split-Path -Path $manifestPath -Parent
    $code = 'ADSF.INV.003'
    $errors = [System.Collections.Generic.List[object]]::new()

    $memoKey = $manifestPath.ToLowerInvariant()
    if (-not $PSBoundParameters.ContainsKey('LogPath') -and $script:VerifiedSnapshots.ContainsKey($memoKey)) {
        $memo = $script:VerifiedSnapshots[$memoKey]
        $same = ($memo.ManifestSha256 -eq (Get-ADSFFileSha256 -Path $manifestPath))
        if ($same) {
            foreach ($file in @($memo.Files.Keys)) {
                $dataPath = Join-Path -Path $folder -ChildPath $file
                if (-not (Test-Path -LiteralPath $dataPath -PathType Leaf) -or (Get-ADSFFileSha256 -Path $dataPath) -ne $memo.Files[$file]) {
                    $same = $false
                    break
                }
            }
        }
        if ($same -and @(Get-ChildItem -LiteralPath $folder -File -Filter '*.ndjson').Count -eq $memo.Files.Count) {
            $data = [ordered]@{
                SnapshotId     = [string]$manifest.SnapshotId
                RecordCount    = $memo.RecordCount
                ManifestSha256 = $memo.ManifestSha256
            }
            return (New-ADSFValidationResult -Name 'Snapshot' -Message ($script:Strings.SnapshotIntact -f $manifest.SnapshotId, $memo.RecordCount) -Target $manifestPath -Data $data)
        }
        $script:VerifiedSnapshots.Remove($memoKey)
    }
    $fileHashes = @{}

    $schemaCheck = Test-ADSFConfiguration -Data (ConvertTo-ADSFHashtable -InputObject $manifest) -Kind 'SnapshotManifest'
    foreach ($issue in @($schemaCheck.Errors)) {
        $errors.Add((New-ADSFValidationIssue -Path ('manifest.{0}' -f $issue.Path) -Message $issue.Message -Code $code))
    }

    $declared = @{}
    $total = 0
    foreach ($collection in @($manifest.Collections)) {
        $status = [string]$collection.Status
        if ($status -ne 'Collected' -and $status -ne 'Partial') {
            continue
        }
        $name = [string]$collection.Name
        $file = [System.IO.Path]::GetFileName([string]$collection.File)
        $declared[$file.ToLowerInvariant()] = $true
        $dataPath = Join-Path -Path $folder -ChildPath $file
        if (-not (Test-Path -LiteralPath $dataPath -PathType Leaf)) {
            $errors.Add((New-ADSFValidationIssue -Path $name -Message ($script:Strings.ReasonDataMissing -f $file) -Code $code))
            continue
        }
        $hash = Get-ADSFFileSha256 -Path $dataPath
        $fileHashes[$file] = $hash
        if ($hash -ne [string]$collection.Sha256) {
            $errors.Add((New-ADSFValidationIssue -Path ('{0}.Sha256' -f $name) -Message ($script:Strings.ReasonHash -f $file, $collection.Sha256, $hash) -Code $code))
        }
        $lines = 0
        $counts = @{}
        $reported = 0
        foreach ($line in [System.IO.File]::ReadAllLines($dataPath, $script:Utf8NoBom)) {
            if ([string]::IsNullOrWhiteSpace($line)) {
                continue
            }
            $lines++
            try {
                $item = ConvertTo-ADSFHashtable -InputObject (Restore-ADSFSnapshotText -InputObject ($line | ConvertFrom-Json -ErrorAction Stop))
            }
            catch {
                if ($reported -lt $script:MaxReportedLineIssues) {
                    $errors.Add((New-ADSFValidationIssue -Path ('{0}[{1}]' -f $name, $lines) -Message ($script:Strings.ReasonLine -f $file, $lines) -Code $code))
                }
                $reported++
                continue
            }
            $type = [string]$item['Type']
            if ($counts.ContainsKey($type)) { $counts[$type]++ } else { $counts[$type] = 1 }
            $lineCheck = Test-ADSFConfiguration -Data $item -Kind 'SnapshotRecord'
            if ($lineCheck.Status -eq 'Fail') {
                if ($reported -lt $script:MaxReportedLineIssues) {
                    $details = @($lineCheck.Errors | ForEach-Object -Process { '{0} : {1}' -f $_.Path, $_.Message }) -join ' ; '
                    $errors.Add((New-ADSFValidationIssue -Path ('{0}[{1}]' -f $name, $lines) -Message ($script:Strings.ReasonSchema -f $file, $lines, $details) -Code $code))
                }
                $reported++
            }
        }
        if ($reported -gt $script:MaxReportedLineIssues) {
            $errors.Add((New-ADSFValidationIssue -Path $name -Message ($script:Strings.ReasonMoreLines -f $file, ($reported - $script:MaxReportedLineIssues)) -Code $code))
        }
        $total += $lines
        if ($lines -ne [int]$collection.RecordCount) {
            $errors.Add((New-ADSFValidationIssue -Path ('{0}.RecordCount' -f $name) -Message ($script:Strings.ReasonLineCount -f $file, $collection.RecordCount, $lines) -Code $code))
        }
        $expected = @{}
        if ($null -ne $collection.RecordTypes) {
            foreach ($property in $collection.RecordTypes.PSObject.Properties) {
                $expected[$property.Name] = [int]$property.Value
            }
        }
        foreach ($type in @(Get-ADSFSortedList -InputObject (@($expected.Keys) + @($counts.Keys) | Select-Object -Unique))) {
            $wanted = 0
            $read = 0
            if ($expected.ContainsKey($type)) { $wanted = $expected[$type] }
            if ($counts.ContainsKey($type)) { $read = $counts[$type] }
            if ($wanted -ne $read) {
                $errors.Add((New-ADSFValidationIssue -Path ('{0}.RecordTypes.{1}' -f $name, $type) -Message ($script:Strings.ReasonTypeCount -f $file, $type, $wanted, $read) -Code $code))
            }
        }
    }

    foreach ($extra in @(Get-ChildItem -LiteralPath $folder -File -Filter '*.ndjson' | Where-Object -FilterScript { -not $declared.ContainsKey($_.Name.ToLowerInvariant()) })) {
        $errors.Add((New-ADSFValidationIssue -Path $extra.Name -Message ($script:Strings.ReasonUndeclared -f $extra.Name) -Code $code))
    }

    $manifestSha256 = Get-ADSFFileSha256 -Path $manifestPath
    if ($PSBoundParameters.ContainsKey('LogPath')) {
        try {
            $logCheck = Test-ADSFLogIntegrity -Path $LogPath
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        if ($logCheck.Status -eq 'Fail') {
            $errors.Add((New-ADSFValidationIssue -Path 'Log' -Message ($script:Strings.ReasonLogBroken -f $logCheck.Message) -Code $code))
        }
        else {
            $completions = @(Get-ADSFLog -Path $LogPath -Module 'ADSF.Inventory' -Action 'Inventory.Complete' -ErrorAction SilentlyContinue | Where-Object -FilterScript {
                    $null -ne $_.Data -and [string](Get-ADSFRawValue -InputObject $_.Data -Name 'SnapshotId') -eq [string]$manifest.SnapshotId
                })
            if ($completions.Count -eq 0) {
                $errors.Add((New-ADSFValidationIssue -Path 'Log' -Message ($script:Strings.ReasonLogMissing -f $manifest.SnapshotId) -Code $code))
            }
            else {
                $logged = [string](Get-ADSFRawValue -InputObject $completions[-1].Data -Name 'ManifestSha256')
                if ($logged -ne $manifestSha256) {
                    $errors.Add((New-ADSFValidationIssue -Path 'Log' -Message ($script:Strings.ReasonLogHash -f $logged, $manifestSha256) -Code $code))
                }
            }
        }
    }

    $data = [ordered]@{
        SnapshotId     = [string]$manifest.SnapshotId
        RecordCount    = $total
        ManifestSha256 = $manifestSha256
    }
    if ($errors.Count -eq 0) {
        $script:VerifiedSnapshots[$memoKey] = @{ ManifestSha256 = $manifestSha256; Files = $fileHashes; RecordCount = $total }
    }
    if ($errors.Count -gt 0) {
        return (New-ADSFValidationResult -Name 'Snapshot' -Message ($script:Strings.SnapshotBroken -f $manifest.SnapshotId, $errors.Count) -Target $manifestPath -Errors $errors.ToArray() -Code $code -Data $data)
    }
    return (New-ADSFValidationResult -Name 'Snapshot' -Message ($script:Strings.SnapshotIntact -f $manifest.SnapshotId, $total) -Target $manifestPath -Data $data)
}
