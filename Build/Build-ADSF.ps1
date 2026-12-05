#Requires -Version 5.1
<#
.SYNOPSIS
    Construit ADSecFramework : contrôles, tests et paquet vérifiable.
.DESCRIPTION
    Tâches, dans l'ordre d'exécution :
      Analyze : encodage des sources (UTF-8 avec BOM), puis PSScriptAnalyzer avec
                Build\PSScriptAnalyzerSettings.psd1. Échoue sur tout résultat Error ou Warning.
      Test    : tests Pester 5 statiques (Tests\Static) et unitaires (Tests\Unit).
                Résultats au format NUnit dans out\TestResults.xml.
      Package : contrôle des manifestes, copie dans out\staging\ADSecFramework, signature
                Authenticode facultative, catalogue Windows ADSecFramework.cat, manifeste
                ADSecFramework.sha256, vérification par Test-ADSFIntegrity, archive
                out\ADSecFramework-<version>.zip et son empreinte SHA-256.
      All     : Analyze, Test puis Package.
    La signature précède le catalogue et le manifeste : signer un fichier modifie son
    contenu, donc son empreinte.
.PARAMETER Task
    Tâches à exécuter.
.PARAMETER OutputPath
    Dossier de sortie ; par défaut <racine du dépôt>\out.
.PARAMETER CertificateThumbprint
    Empreinte du certificat de signature de code (magasin CurrentUser\My puis LocalMachine\My).
    Sans ce paramètre, le paquet n'est pas signé : son intégrité reste vérifiable par le
    catalogue et le manifeste, mais pas son origine.
.PARAMETER TimestampServer
    Serveur d'horodatage RFC 3161 utilisé avec la signature.
.PARAMETER AllowMissingAnalyzer
    Poursuit sans PSScriptAnalyzer s'il n'est pas installé (le fait est consigné dans
    out\build-info.json). À réserver aux machines sans accès à la PowerShell Gallery.
.EXAMPLE
    .\Build\Build-ADSF.ps1
.EXAMPLE
    .\Build\Build-ADSF.ps1 -Task Test
.EXAMPLE
    .\Build\Build-ADSF.ps1 -Task All -CertificateThumbprint 0123456789ABCDEF0123456789ABCDEF01234567
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'Script de build interactif : affichage de la progression à l''écran.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '', Justification = 'Paramètres lus par les fonctions internes du script (portée du script), que l''analyse ne suit pas.')]
[CmdletBinding()]
param(
    [ValidateSet('All', 'Analyze', 'Test', 'Package')]
    [string[]]$Task = @('All'),

    [string]$OutputPath,

    [ValidatePattern('^[0-9A-Fa-f]{40}$')]
    [string]$CertificateThumbprint,

    [string]$TimestampServer = 'http://timestamp.digicert.com',

    [switch]$AllowMissingAnalyzer
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:Root = Split-Path -Path $PSScriptRoot -Parent
if ([string]::IsNullOrEmpty($OutputPath)) {
    $OutputPath = Join-Path -Path $script:Root -ChildPath 'out'
}
$script:Out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
$script:Version = (Import-PowerShellDataFile -LiteralPath (Join-Path -Path $script:Root -ChildPath 'ADSecFramework.psd1')).ModuleVersion
$script:Utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
$script:OnWindows = ([System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT)
$script:IntegrityFiles = @('ADSecFramework.cat', 'ADSecFramework.sha256')
# Contenu livré : le reste du dépôt (Build, Tests, out) n'entre pas dans le paquet.
$script:PackageItems = @('ADSecFramework.psd1', 'ADSecFramework.psm1', 'Install-ADSecFramework.ps1', 'Modules', 'Rules', 'Config', 'README.md', 'CHANGELOG.md')
$script:BuildInfo = [ordered]@{
    Version     = $script:Version
    BuiltAt     = [System.DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ss.fffZ', [System.Globalization.CultureInfo]::InvariantCulture)
    BuiltBy     = '{0}\{1}' -f [System.Environment]::UserDomainName, [System.Environment]::UserName
    BuildHost   = [System.Environment]::MachineName
    PSVersion   = $PSVersionTable.PSVersion.ToString()
    PSEdition   = [string]$PSVersionTable.PSEdition
    Tasks       = @()
    Analyzer    = 'NotRun'
    Tests       = 'NotRun'
    Signed      = $false
    Catalog     = $false
    Files       = 0
    Archive     = $null
    ArchiveHash = $null
}

function Write-BuildStep {
    <#
    .SYNOPSIS
        Affiche une étape du build.
    #>
    param(
        [Parameter(Mandatory)]
        [string]$Message,

        [ValidateSet('Step', 'Ok', 'Info', 'Warn', 'Fail')]
        [string]$Kind = 'Step'
    )
    $colors = @{ Step = 'Cyan'; Ok = 'Green'; Info = 'Gray'; Warn = 'Yellow'; Fail = 'Red' }
    $prefix = @{ Step = '==>'; Ok = ' OK'; Info = ' ..'; Warn = ' !!'; Fail = ' KO' }
    Write-Host -Object ('{0} {1}' -f $prefix[$Kind], $Message) -ForegroundColor $colors[$Kind]
}

function Get-BuildSourceFile {
    <#
    .SYNOPSIS
        Fichiers PowerShell du dépôt, hors dossier de sortie.
    #>
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )
    # Filtre par extension avec Where-Object : sous Windows PowerShell 5.1, -Include est ignoré
    # avec -LiteralPath et Get-ChildItem renverrait tous les fichiers.
    # Les dossiers de sortie (out, et out-* renommés entre deux builds) sont exclus.
    $root = $Path.TrimEnd([char[]]@('\', '/'))
    Get-ChildItem -LiteralPath $Path -Recurse -File |
        Where-Object -FilterScript {
            @('.ps1', '.psm1', '.psd1') -contains $_.Extension.ToLowerInvariant() -and
            $_.FullName.Substring($root.Length) -notmatch '^[\\/](out|out-[^\\/]*|\.git)[\\/]'
        }
}

function Invoke-BuildEncodingCheck {
    <#
    .SYNOPSIS
        Vérifie que chaque source PowerShell est en UTF-8 avec BOM.
    #>
    $missing = @(Get-BuildSourceFile -Path $script:Root | Where-Object -FilterScript {
            $bytes = [System.IO.File]::ReadAllBytes($_.FullName)
            -not ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
        })
    if ($missing.Count -gt 0) {
        foreach ($file in $missing) {
            Write-BuildStep -Kind 'Fail' -Message ('BOM UTF-8 absent : {0}' -f $file.FullName)
        }
        throw ('{0} fichier(s) sans BOM UTF-8 : Windows PowerShell 5.1 les lirait en ANSI.' -f $missing.Count)
    }
    Write-BuildStep -Kind 'Ok' -Message 'Encodage UTF-8 avec BOM vérifié.'
}

function Invoke-BuildAnalyze {
    <#
    .SYNOPSIS
        Analyse statique par PSScriptAnalyzer.
    #>
    Write-BuildStep -Message 'Analyse : encodage et PSScriptAnalyzer'
    Invoke-BuildEncodingCheck

    $analyzer = Get-Module -ListAvailable -Name 'PSScriptAnalyzer' | Sort-Object -Property 'Version' -Descending | Select-Object -First 1
    if ($null -eq $analyzer) {
        if ($AllowMissingAnalyzer) {
            Write-BuildStep -Kind 'Warn' -Message 'PSScriptAnalyzer absent : analyse ignorée (-AllowMissingAnalyzer).'
            $script:BuildInfo['Analyzer'] = 'Skipped'
            return
        }
        throw 'PSScriptAnalyzer est introuvable. Installez-le (Install-Module -Name PSScriptAnalyzer -Scope CurrentUser) ou relancez avec -AllowMissingAnalyzer.'
    }
    Import-Module -Name $analyzer.Path -Force
    $settingsPath = Join-Path -Path $PSScriptRoot -ChildPath 'PSScriptAnalyzerSettings.psd1'
    $targets = @(
        (Join-Path -Path $script:Root -ChildPath 'ADSecFramework.psm1')
        (Join-Path -Path $script:Root -ChildPath 'ADSecFramework.psd1')
        (Join-Path -Path $script:Root -ChildPath 'Install-ADSecFramework.ps1')
        (Join-Path -Path $script:Root -ChildPath 'Modules')
        (Join-Path -Path $script:Root -ChildPath 'Rules')
        (Join-Path -Path $script:Root -ChildPath 'Build')
        (Join-Path -Path (Join-Path -Path $script:Root -ChildPath 'Tests') -ChildPath 'Lab')
    )
    $results = [System.Collections.Generic.List[object]]::new()
    foreach ($target in $targets) {
        foreach ($record in @(Invoke-ScriptAnalyzer -Path $target -Recurse -Settings $settingsPath)) {
            $results.Add($record)
        }
    }

    if (-not (Test-Path -LiteralPath $script:Out)) {
        $null = New-Item -Path $script:Out -ItemType Directory -Force
    }
    $report = Join-Path -Path $script:Out -ChildPath 'Analyzer.csv'
    $rows = @($results | ForEach-Object -Process {
            [pscustomobject]@{
                Severity = [string]$_.Severity
                Rule     = $_.RuleName
                File     = $_.ScriptPath
                Line     = $_.Line
                Message  = $_.Message
            }
        })
    $csv = @($rows | ConvertTo-Csv -NoTypeInformation)
    [System.IO.File]::WriteAllLines($report, [string[]]$csv, (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $true))

    $blocking = @($rows | Where-Object -FilterScript { $_.Severity -eq 'Error' -or $_.Severity -eq 'Warning' })
    $information = @($rows | Where-Object -FilterScript { $_.Severity -eq 'Information' })
    foreach ($row in $blocking) {
        Write-BuildStep -Kind 'Fail' -Message ('{0} {1} {2}:{3} {4}' -f $row.Severity, $row.Rule, $row.File, $row.Line, $row.Message)
    }
    $script:BuildInfo['Analyzer'] = 'PSScriptAnalyzer {0} : {1} bloquant(s), {2} information(s)' -f $analyzer.Version, $blocking.Count, $information.Count
    if ($blocking.Count -gt 0) {
        throw ('PSScriptAnalyzer : {0} résultat(s) Error ou Warning. Détail : {1}' -f $blocking.Count, $report)
    }
    Write-BuildStep -Kind 'Ok' -Message ('PSScriptAnalyzer {0} : aucun résultat bloquant ({1} information(s), voir {2}).' -f $analyzer.Version, $information.Count, $report)
}

function Invoke-BuildTest {
    <#
    .SYNOPSIS
        Tests Pester 5 statiques et unitaires.
    #>
    Write-BuildStep -Message 'Tests : Pester'
    $pester = Get-Module -ListAvailable -Name 'Pester' | Where-Object -FilterScript { $_.Version -ge [version]'5.3.0' } |
        Sort-Object -Property 'Version' -Descending | Select-Object -First 1
    if ($null -eq $pester) {
        throw 'Pester 5.3 ou ultérieur est introuvable (Windows fournit Pester 3.4). Installez-le : Install-Module -Name Pester -MinimumVersion 5.3 -Scope CurrentUser -SkipPublisherCheck -Force'
    }
    Import-Module -Name $pester.Path -Force

    if (-not (Test-Path -LiteralPath $script:Out)) {
        $null = New-Item -Path $script:Out -ItemType Directory -Force
    }
    $configuration = New-PesterConfiguration
    $configuration.Run.Path = @(
        (Join-Path -Path (Join-Path -Path $script:Root -ChildPath 'Tests') -ChildPath 'Static')
        (Join-Path -Path (Join-Path -Path $script:Root -ChildPath 'Tests') -ChildPath 'Unit')
    )
    $configuration.Run.PassThru = $true
    $configuration.Run.Exit = $false
    $configuration.TestResult.Enabled = $true
    $configuration.TestResult.OutputFormat = 'NUnitXml'
    $configuration.TestResult.OutputPath = Join-Path -Path $script:Out -ChildPath 'TestResults.xml'
    $configuration.Output.Verbosity = 'Normal'
    Write-BuildStep -Kind 'Info' -Message 'Les lignes « WhatIf » affichées pendant les tests sont attendues : elles prouvent qu''une simulation ne crée ni ne supprime rien.'
    $result = Invoke-Pester -Configuration $configuration

    $script:BuildInfo['Tests'] = 'Pester {0} : {1} réussi(s), {2} échoué(s), {3} ignoré(s)' -f $pester.Version, $result.PassedCount, $result.FailedCount, $result.SkippedCount
    if ($result.FailedCount -gt 0 -or [string]$result.Result -ne 'Passed') {
        throw ('Tests en échec : {0} échoué(s), {1} bloc(s) en erreur. Détail : {2}' -f $result.FailedCount, $result.FailedBlocksCount, $configuration.TestResult.OutputPath.Value)
    }
    Write-BuildStep -Kind 'Ok' -Message $script:BuildInfo['Tests']
}

function Test-BuildManifest {
    <#
    .SYNOPSIS
        Vérifie les manifestes du méta-module et des modules : validité et version unique.
    #>
    $manifests = @(Join-Path -Path $script:Root -ChildPath 'ADSecFramework.psd1')
    foreach ($folder in Get-ChildItem -LiteralPath (Join-Path -Path $script:Root -ChildPath 'Modules') -Directory) {
        $manifests += Join-Path -Path $folder.FullName -ChildPath ('{0}.psd1' -f $folder.Name)
    }
    foreach ($manifest in $manifests) {
        $module = Test-ModuleManifest -Path $manifest -ErrorAction Stop
        if ($module.Version.ToString() -ne $script:Version) {
            throw ('{0} : version {1}, attendue {2}.' -f $manifest, $module.Version, $script:Version)
        }
    }
    Write-BuildStep -Kind 'Ok' -Message ('{0} manifeste(s) valides, version {1}.' -f $manifests.Count, $script:Version)
}

function Copy-BuildContent {
    <#
    .SYNOPSIS
        Copie le contenu livré dans le dossier de préparation.
    #>
    param(
        [Parameter(Mandatory)]
        [string]$Destination
    )
    if (Test-Path -LiteralPath $Destination) {
        Remove-Item -LiteralPath $Destination -Recurse -Force
    }
    $null = New-Item -Path $Destination -ItemType Directory -Force
    foreach ($item in $script:PackageItems) {
        $source = Join-Path -Path $script:Root -ChildPath $item
        if (-not (Test-Path -LiteralPath $source)) {
            if ($item -like '*.md') {
                Write-BuildStep -Kind 'Warn' -Message ('{0} absent du dépôt.' -f $item)
                continue
            }
            throw ('Élément du paquet introuvable : {0}' -f $source)
        }
        Copy-Item -LiteralPath $source -Destination $Destination -Recurse -Force
    }
    # Fichiers parasites des éditeurs et des systèmes de fichiers.
    Get-ChildItem -LiteralPath $Destination -Recurse -File -Force |
        Where-Object -FilterScript { $_.Name -match '^(Thumbs\.db|desktop\.ini|\.DS_Store)$' -or $_.Name -match '(\.bak|~|\.swp)$' } |
        Remove-Item -Force
}

function Get-BuildCodeSigningCertificate {
    <#
    .SYNOPSIS
        Certificat de signature de code désigné par son empreinte.
    #>
    param(
        [Parameter(Mandatory)]
        [string]$Thumbprint
    )
    if (-not $script:OnWindows) {
        throw 'La signature Authenticode nécessite Windows.'
    }
    foreach ($store in @('Cert:\CurrentUser\My', 'Cert:\LocalMachine\My')) {
        $path = Join-Path -Path $store -ChildPath $Thumbprint.ToUpperInvariant()
        if (Test-Path -LiteralPath $path) {
            $certificate = Get-Item -LiteralPath $path
            if (-not $certificate.HasPrivateKey) {
                throw ('Le certificat {0} n''a pas de clé privée accessible.' -f $Thumbprint)
            }
            $codeSigning = @($certificate.EnhancedKeyUsageList | Where-Object -FilterScript { $_.ObjectId -eq '1.3.6.1.5.5.7.3.3' })
            if ($codeSigning.Count -eq 0) {
                throw ('Le certificat {0} n''autorise pas la signature de code (EKU 1.3.6.1.5.5.7.3.3).' -f $Thumbprint)
            }
            if ($certificate.NotAfter -lt (Get-Date)) {
                throw ('Le certificat {0} a expiré le {1:yyyy-MM-dd}.' -f $Thumbprint, $certificate.NotAfter)
            }
            return $certificate
        }
    }
    throw ('Certificat {0} introuvable dans CurrentUser\My et LocalMachine\My.' -f $Thumbprint)
}

function Add-BuildSignature {
    <#
    .SYNOPSIS
        Signe des fichiers (Authenticode SHA-256, horodaté) et vérifie chaque signature.
    #>
    param(
        [Parameter(Mandatory)]
        [System.IO.FileInfo[]]$File,

        [Parameter(Mandatory)]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$Certificate
    )
    foreach ($item in $File) {
        $signature = Set-AuthenticodeSignature -LiteralPath $item.FullName -Certificate $Certificate -HashAlgorithm 'SHA256' -TimestampServer $TimestampServer -IncludeChain 'NotRoot'
        if ([string]$signature.Status -ne 'Valid') {
            throw ('Signature de {0} : {1} ({2}).' -f $item.FullName, $signature.Status, $signature.StatusMessage)
        }
    }
}

function Write-BuildIntegrityManifest {
    <#
    .SYNOPSIS
        Écrit le manifeste ADSecFramework.sha256 : « <empreinte>  <chemin relatif> » par ligne.
    #>
    param(
        [Parameter(Mandatory)]
        [string]$StagePath
    )
    $prefix = $StagePath.TrimEnd([char[]]@('\', '/')) + [System.IO.Path]::DirectorySeparatorChar
    $relativePaths = [System.Collections.Generic.List[string]]::new()
    foreach ($file in Get-ChildItem -LiteralPath $StagePath -Recurse -File -Force) {
        $relative = $file.FullName.Substring($prefix.Length).Replace('\', '/')
        if ($script:IntegrityFiles -notcontains $relative) {
            $relativePaths.Add($relative)
        }
    }
    # Tri ordinal : le manifeste est identique quelle que soit la culture de la machine.
    $sorted = $relativePaths.ToArray()
    [System.Array]::Sort($sorted, [System.StringComparer]::Ordinal)
    $lines = foreach ($relative in $sorted) {
        $full = Join-Path -Path $StagePath -ChildPath $relative.Replace('/', [string][System.IO.Path]::DirectorySeparatorChar)
        '{0}  {1}' -f (Get-FileHash -LiteralPath $full -Algorithm 'SHA256').Hash.ToLowerInvariant(), $relative
    }
    $manifestPath = Join-Path -Path $StagePath -ChildPath $script:IntegrityFiles[1]
    [System.IO.File]::WriteAllText($manifestPath, ((@($lines) -join "`n") + "`n"), $script:Utf8NoBom)
    return $sorted.Length
}

function Compress-BuildPackage {
    <#
    .SYNOPSIS
        Archive le dossier de préparation et écrit l'empreinte SHA-256 de l'archive.
    #>
    param(
        [Parameter(Mandatory)]
        [string]$StagePath,

        [Parameter(Mandatory)]
        [string]$ArchivePath
    )
    if (Test-Path -LiteralPath $ArchivePath) {
        Remove-Item -LiteralPath $ArchivePath -Force
    }
    Add-Type -AssemblyName 'System.IO.Compression.FileSystem'
    [System.IO.Compression.ZipFile]::CreateFromDirectory($StagePath, $ArchivePath, [System.IO.Compression.CompressionLevel]::Optimal, $true)
    $hash = (Get-FileHash -LiteralPath $ArchivePath -Algorithm 'SHA256').Hash.ToLowerInvariant()
    [System.IO.File]::WriteAllText($ArchivePath + '.sha256', ('{0}  {1}' -f $hash, [System.IO.Path]::GetFileName($ArchivePath)) + "`n", $script:Utf8NoBom)
    return $hash
}

function Invoke-BuildPackage {
    <#
    .SYNOPSIS
        Prépare, signe, scelle et archive le paquet.
    #>
    Write-BuildStep -Message 'Paquet : manifestes, copie, signature, intégrité, archive'
    Test-BuildManifest

    $stageRoot = Join-Path -Path $script:Out -ChildPath 'staging'
    $stage = Join-Path -Path $stageRoot -ChildPath 'ADSecFramework'
    Copy-BuildContent -Destination $stage
    Write-BuildStep -Kind 'Ok' -Message ('Contenu copié dans {0}.' -f $stage)

    # 1. Signature : avant le catalogue et le manifeste.
    $certificate = $null
    if (-not [string]::IsNullOrEmpty($CertificateThumbprint)) {
        $certificate = Get-BuildCodeSigningCertificate -Thumbprint $CertificateThumbprint
        $scripts = @(Get-ChildItem -LiteralPath $stage -Recurse -File | Where-Object -FilterScript { @('.ps1', '.psm1', '.psd1') -contains $_.Extension.ToLowerInvariant() })
        Add-BuildSignature -File $scripts -Certificate $certificate
        $script:BuildInfo['Signed'] = $true
        Write-BuildStep -Kind 'Ok' -Message ('{0} fichier(s) signé(s) par {1}.' -f $scripts.Count, $certificate.Subject)
    }
    else {
        Write-BuildStep -Kind 'Warn' -Message 'Paquet non signé (pas de -CertificateThumbprint) : intégrité vérifiable, origine non prouvée.'
    }

    # 2. Catalogue Windows, créé hors du dossier puis déplacé pour ne pas s'inclure lui-même.
    if ($script:OnWindows -and $null -ne (Get-Command -Name 'New-FileCatalog' -ErrorAction SilentlyContinue)) {
        $temporaryCatalog = Join-Path -Path $stageRoot -ChildPath $script:IntegrityFiles[0]
        if (Test-Path -LiteralPath $temporaryCatalog) {
            Remove-Item -LiteralPath $temporaryCatalog -Force
        }
        $null = New-FileCatalog -Path $stage -CatalogFilePath $temporaryCatalog -CatalogVersion 2.0
        Move-Item -LiteralPath $temporaryCatalog -Destination (Join-Path -Path $stage -ChildPath $script:IntegrityFiles[0]) -Force
        if ($null -ne $certificate) {
            Add-BuildSignature -File @(Get-Item -LiteralPath (Join-Path -Path $stage -ChildPath $script:IntegrityFiles[0])) -Certificate $certificate
        }
        $script:BuildInfo['Catalog'] = $true
        Write-BuildStep -Kind 'Ok' -Message 'Catalogue ADSecFramework.cat créé.'
    }
    else {
        Write-BuildStep -Kind 'Warn' -Message 'Catalogue Windows non créé (New-FileCatalog indisponible) : le manifeste SHA-256 sert de contrôle.'
    }

    # 3. Manifeste SHA-256, valable sur toutes les plateformes.
    $count = Write-BuildIntegrityManifest -StagePath $stage
    $script:BuildInfo['Files'] = $count
    Write-BuildStep -Kind 'Ok' -Message ('Manifeste ADSecFramework.sha256 : {0} fichier(s).' -f $count)

    # 4. Vérification du paquet par le framework lui-même.
    Import-Module -Name (Join-Path -Path $stage -ChildPath 'ADSecFramework.psd1') -Force
    try {
        $integrity = Test-ADSFIntegrity -Path $stage
    }
    finally {
        Remove-Module -Name 'ADSecFramework' -Force -ErrorAction SilentlyContinue
    }
    if ($integrity.Status -ne 'Pass') {
        throw ('Le paquet ne passe pas son propre contrôle d''intégrité : {0}' -f $integrity.Message)
    }
    Write-BuildStep -Kind 'Ok' -Message $integrity.Message

    # 5. Archive.
    $archive = Join-Path -Path $script:Out -ChildPath ('ADSecFramework-{0}.zip' -f $script:Version)
    $archiveHash = Compress-BuildPackage -StagePath $stage -ArchivePath $archive
    $script:BuildInfo['Archive'] = [System.IO.Path]::GetFileName($archive)
    $script:BuildInfo['ArchiveHash'] = $archiveHash
    Write-BuildStep -Kind 'Ok' -Message ('Archive {0} (SHA-256 {1}).' -f $archive, $archiveHash)
}

# Exécution des tâches.
$selected = [System.Collections.Generic.List[string]]::new()
foreach ($name in @('Analyze', 'Test', 'Package')) {
    if ($Task -contains 'All' -or $Task -contains $name) {
        $selected.Add($name)
    }
}
$script:BuildInfo['Tasks'] = $selected.ToArray()
Write-BuildStep -Message ('ADSecFramework {0} - tâches : {1}' -f $script:Version, ($selected -join ', '))

$failure = $null
try {
    foreach ($name in $selected) {
        switch ($name) {
            'Analyze' { Invoke-BuildAnalyze }
            'Test' { Invoke-BuildTest }
            'Package' { Invoke-BuildPackage }
        }
    }
}
catch {
    $failure = $_
}
finally {
    if (-not (Test-Path -LiteralPath $script:Out)) {
        $null = New-Item -Path $script:Out -ItemType Directory -Force
    }
    $script:BuildInfo['Result'] = 'Succeeded'
    if ($null -ne $failure) {
        $script:BuildInfo['Result'] = 'Failed'
        $script:BuildInfo['Error'] = $failure.Exception.Message
    }
    [System.IO.File]::WriteAllText((Join-Path -Path $script:Out -ChildPath 'build-info.json'), (ConvertTo-Json -InputObject $script:BuildInfo -Depth 4), $script:Utf8NoBom)
}

if ($null -ne $failure) {
    Write-BuildStep -Kind 'Fail' -Message $failure.Exception.Message
    throw $failure
}
Write-BuildStep -Kind 'Ok' -Message ('Build terminé. Rapport : {0}' -f (Join-Path -Path $script:Out -ChildPath 'build-info.json'))
