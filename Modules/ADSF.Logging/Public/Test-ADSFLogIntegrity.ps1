function Test-ADSFLogIntegrity {
    <#
    .SYNOPSIS
        Vérifie la chaîne d'empreintes d'un journal ADSF.
    .DESCRIPTION
        Recalcule, ligne par ligne, Hash = SHA-256(PrevHash + ligne sans son champ Hash)
        sur le texte brut du fichier, et vérifie que :
        - chaque ligne porte un champ Hash bien formé, en dernière position ;
        - PrevHash est égal à l'empreinte de la ligne précédente ;
        - les numéros de séquence se suivent à partir de 1 ;
        - l'empreinte recalculée est égale à l'empreinte écrite.
        Si un fichier de clôture <journal>.final.json existe, le nombre de lignes et
        l'empreinte finale doivent aussi correspondre : un journal tronqué ou prolongé
        après fermeture est détecté.
        La chaîne prouve qu'aucune ligne n'a été retouchée ; elle ne prouve pas qu'un journal
        n'a pas été entièrement réécrit, d'où l'empreinte finale à remettre au client.
    .PARAMETER Path
        Chemin du fichier journal.
    .EXAMPLE
        Test-ADSFLogIntegrity -Path .\adsf.log.jsonl
    .OUTPUTS
        ADSF.ValidationResult. Data contient Lines, FinalHash et FirstInvalidLine.
    #>
    [CmdletBinding()]
    [OutputType('ADSF.ValidationResult')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Path
    )

    $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
        $record = New-ADSFErrorRecord -Code 'ADSF.LOG.003' -MessageData @($fullPath) -TargetObject $fullPath
        $PSCmdlet.ThrowTerminatingError($record)
    }

    $previous = $script:GenesisHash
    $expectedSequence = 1
    $lineNumber = 0
    $checked = 0
    $failure = $null

    foreach ($line in [System.IO.File]::ReadAllLines($fullPath, $script:Utf8NoBom)) {
        $lineNumber++
        if ([string]::IsNullOrWhiteSpace($line)) {
            continue
        }

        $marker = $line.LastIndexOf(',"Hash":"')
        if ($marker -lt 0 -or ($line.Length - $marker) -ne 75 -or -not $line.EndsWith('"}')) {
            $failure = @($lineNumber, $script:Strings.ReasonNoHash)
            break
        }
        $writtenHash = $line.Substring($marker + 9, 64)
        if ($writtenHash -notmatch '^[0-9a-f]{64}$') {
            $failure = @($lineNumber, $script:Strings.ReasonNoHash)
            break
        }
        $body = $line.Substring(0, $marker) + '}'

        try {
            $parsed = $body | ConvertFrom-Json -ErrorAction Stop
        }
        catch {
            $failure = @($lineNumber, $script:Strings.ReasonUnreadable)
            break
        }

        if ([string]$parsed.PrevHash -ne $previous) {
            $failure = @($lineNumber, $script:Strings.ReasonPrevMismatch)
            break
        }
        $sequence = 0
        if (-not [int]::TryParse([string]$parsed.Seq, [ref]$sequence) -or $sequence -ne $expectedSequence) {
            $failure = @($lineNumber, ($script:Strings.ReasonSeqMismatch -f $expectedSequence, $parsed.Seq))
            break
        }
        $computed = Get-ADSFSha256Hex -Text ($previous + $body)
        if ($computed -ne $writtenHash) {
            $failure = @($lineNumber, $script:Strings.ReasonHashMismatch)
            break
        }

        $previous = $writtenHash
        $expectedSequence++
        $checked++
    }

    $data = [ordered]@{
        Path             = $fullPath
        Lines            = $checked
        FinalHash        = $previous
        FirstInvalidLine = $null
    }

    if ($null -ne $failure) {
        $data['FirstInvalidLine'] = $failure[0]
        $message = $script:Strings.IntegrityBroken -f $failure[0], $failure[1]
        $issue = New-ADSFValidationIssue -Path ('ligne {0}' -f $failure[0]) -Message $failure[1]
        return (New-ADSFValidationResult -Name 'LogIntegrity' -Status 'Fail' -Message $message -Target $fullPath -Errors @($issue) -Data $data)
    }

    if ($checked -eq 0) {
        return (New-ADSFValidationResult -Name 'LogIntegrity' -Status 'Warn' -Message $script:Strings.EmptyLog -Target $fullPath -Data $data)
    }

    $finalPath = $fullPath + '.final.json'
    if (Test-Path -LiteralPath $finalPath -PathType Leaf) {
        $final = [System.IO.File]::ReadAllText($finalPath, $script:Utf8NoBom) | ConvertFrom-Json
        $finalIssues = @()
        if ([int]$final.Lines -ne $checked) {
            $finalIssues += New-ADSFValidationIssue -Path '.final.json' -Message ($script:Strings.ReasonFinalLines -f $final.Lines, $checked)
        }
        if ([string]$final.FinalHash -ne $previous) {
            $finalIssues += New-ADSFValidationIssue -Path '.final.json' -Message ($script:Strings.ReasonFinalHash -f $final.FinalHash, $previous)
        }
        if ($finalIssues.Count -gt 0) {
            $message = $script:Strings.IntegrityFinalMismatch -f (($finalIssues | ForEach-Object -Process { $_.Message }) -join ' ; ')
            return (New-ADSFValidationResult -Name 'LogIntegrity' -Status 'Fail' -Message $message -Target $fullPath -Errors $finalIssues -Data $data)
        }
    }

    $message = $script:Strings.IntegrityValid -f $checked, $previous
    return (New-ADSFValidationResult -Name 'LogIntegrity' -Status 'Pass' -Message $message -Target $fullPath -Data $data)
}
