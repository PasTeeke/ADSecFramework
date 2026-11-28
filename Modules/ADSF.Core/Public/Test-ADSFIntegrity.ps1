function Test-ADSFIntegrity {
    <#
    .SYNOPSIS
        Vérifie que les fichiers du framework n'ont pas été modifiés depuis leur empaquetage.
    .DESCRIPTION
        Sous Windows, si le catalogue ADSecFramework.cat est présent, il est vérifié avec
        Test-FileCatalog (et l'état de sa signature est rapporté). Sinon, le manifeste
        ADSecFramework.sha256 produit par le build est vérifié fichier par fichier : chaque
        fichier listé doit exister avec la même empreinte, et aucun fichier non listé ne doit
        être présent. Sans catalogue ni manifeste (copie de développement), le résultat est
        Warn avec le code ADSF.CORE.021.
    .PARAMETER Path
        Racine du framework à vérifier ; par défaut, celle du module chargé.
    .EXAMPLE
        Test-ADSFIntegrity
    .OUTPUTS
        ADSF.ValidationResult. Data contient Method (Catalog, Sha256Manifest ou None) et Root.
    #>
    [CmdletBinding()]
    [OutputType('ADSF.ValidationResult')]
    param(
        [string]$Path = $script:FrameworkRoot
    )

    $root = [System.IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path))
    $separators = [char[]]@([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $rootWithSeparator = $root.TrimEnd($separators) + [System.IO.Path]::DirectorySeparatorChar
    $catalogPath = Join-Path -Path $root -ChildPath $script:IntegrityFiles[0]
    $manifestPath = Join-Path -Path $root -ChildPath $script:IntegrityFiles[1]
    $data = [ordered]@{ Method = 'None'; Root = $root }

    $canUseCatalog = (Test-ADSFWindowsPlatform) -and (Test-Path -LiteralPath $catalogPath -PathType Leaf) -and
        ($null -ne (Get-Command -Name 'Test-FileCatalog' -ErrorAction SilentlyContinue))
    if ($canUseCatalog) {
        $data['Method'] = 'Catalog'
        try {
            $catalogResult = Test-FileCatalog -CatalogFilePath $catalogPath -Path $root -Detailed -FilesToSkip $script:IntegrityFiles -ErrorAction Stop
        }
        catch {
            $message = $script:Strings.IntegrityCatalogInvalid -f $catalogPath, 1
            $issue = New-ADSFValidationIssue -Path $catalogPath -Message $_.Exception.Message -Code 'ADSF.CORE.020'
            return (New-ADSFValidationResult -Name 'FrameworkIntegrity' -Status 'Fail' -Message $message -Target $root -Errors @($issue) -Code 'ADSF.CORE.020' -Data $data)
        }
        $signatureStatus = 'NotSigned'
        if ($null -ne $catalogResult.Signature) {
            $signatureStatus = [string]$catalogResult.Signature.Status
        }
        $data['SignatureStatus'] = $signatureStatus
        if ([string]$catalogResult.Status -eq 'Valid') {
            return (New-ADSFValidationResult -Name 'FrameworkIntegrity' -Status 'Pass' -Message ($script:Strings.IntegrityCatalogValid -f $catalogPath, $signatureStatus) -Target $root -Data $data)
        }
        $issues = [System.Collections.Generic.List[object]]::new()
        foreach ($key in @($catalogResult.CatalogItems.Keys)) {
            if (-not $catalogResult.PathItems.ContainsKey($key)) {
                $issues.Add((New-ADSFValidationIssue -Path $key -Message $script:Strings.IntegrityMissingFile -Code 'ADSF.CORE.020'))
            }
            elseif ($catalogResult.PathItems[$key] -ne $catalogResult.CatalogItems[$key]) {
                $issues.Add((New-ADSFValidationIssue -Path $key -Message $script:Strings.IntegrityMismatch -Code 'ADSF.CORE.020'))
            }
        }
        foreach ($key in @($catalogResult.PathItems.Keys)) {
            if (-not $catalogResult.CatalogItems.ContainsKey($key)) {
                $issues.Add((New-ADSFValidationIssue -Path $key -Message $script:Strings.IntegrityExtraFile -Code 'ADSF.CORE.020'))
            }
        }
        $message = $script:Strings.IntegrityCatalogInvalid -f $catalogPath, [math]::Max(1, $issues.Count)
        return (New-ADSFValidationResult -Name 'FrameworkIntegrity' -Status 'Fail' -Message $message -Target $root -Errors $issues.ToArray() -Code 'ADSF.CORE.020' -Data $data)
    }

    if (Test-Path -LiteralPath $manifestPath -PathType Leaf) {
        $data['Method'] = 'Sha256Manifest'
        $issues = [System.Collections.Generic.List[object]]::new()
        $listed = @{}
        $lineNumber = 0
        foreach ($line in [System.IO.File]::ReadAllLines($manifestPath, $script:Utf8NoBom)) {
            $lineNumber++
            if ([string]::IsNullOrWhiteSpace($line)) {
                continue
            }
            if ($line -notmatch '^(?<hash>[0-9a-fA-F]{64})\s{2}(?<path>.+)$') {
                $issues.Add((New-ADSFValidationIssue -Path ('{0}:{1}' -f $script:IntegrityFiles[1], $lineNumber) -Message $script:Strings.IntegrityBadLine -Code 'ADSF.CORE.020'))
                continue
            }
            $relative = $Matches['path'].Trim().Replace('\', '/')
            $listed[$relative.ToLowerInvariant()] = $true
            $filePath = Join-Path -Path $root -ChildPath ($relative.Replace('/', [string][System.IO.Path]::DirectorySeparatorChar))
            if (-not (Test-Path -LiteralPath $filePath -PathType Leaf)) {
                $issues.Add((New-ADSFValidationIssue -Path $relative -Message $script:Strings.IntegrityMissingFile -Code 'ADSF.CORE.020'))
                continue
            }
            if ((Get-ADSFSha256Hex -Path $filePath) -ne $Matches['hash'].ToLowerInvariant()) {
                $issues.Add((New-ADSFValidationIssue -Path $relative -Message $script:Strings.IntegrityMismatch -Code 'ADSF.CORE.020'))
            }
        }
        foreach ($file in @(Get-ChildItem -LiteralPath $root -Recurse -File -Force -ErrorAction SilentlyContinue)) {
            if ($script:IntegrityFiles -contains $file.Name -and [System.IO.Path]::GetDirectoryName($file.FullName).TrimEnd($separators) -eq $root.TrimEnd($separators)) {
                continue
            }
            $relative = $file.FullName.Substring($rootWithSeparator.Length).Replace('\', '/')
            if (-not $listed.ContainsKey($relative.ToLowerInvariant())) {
                $issues.Add((New-ADSFValidationIssue -Path $relative -Message $script:Strings.IntegrityExtraFile -Code 'ADSF.CORE.020'))
            }
        }
        $data['Files'] = $listed.Count
        if ($issues.Count -gt 0) {
            $message = $script:Strings.IntegrityManifestInvalid -f $manifestPath, $issues.Count
            return (New-ADSFValidationResult -Name 'FrameworkIntegrity' -Status 'Fail' -Message $message -Target $root -Errors $issues.ToArray() -Code 'ADSF.CORE.020' -Data $data)
        }
        return (New-ADSFValidationResult -Name 'FrameworkIntegrity' -Status 'Pass' -Message ($script:Strings.IntegrityManifestValid -f $manifestPath, $listed.Count) -Target $root -Data $data)
    }

    $message = $script:Strings.IntegrityNone -f $root
    $warning = New-ADSFValidationIssue -Path $root -Message $message -Code 'ADSF.CORE.021'
    return (New-ADSFValidationResult -Name 'FrameworkIntegrity' -Status 'Warn' -Message $message -Target $root -Warnings @($warning) -Code 'ADSF.CORE.021' -Data $data)
}
