# Fonctions internes d'ADSF.Audit : identifiant, écriture et contrôle des fichiers de résultat.

function New-ADSFAuditId {
    <#
    .SYNOPSIS
        Identifiant d'audit : AUD-aaaaMMjj-HHmmss-xxxx (UTC, 4 caractères hexadécimaux aléatoires).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit une chaîne en mémoire.')]
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $stamp = [datetime]::UtcNow.ToString('yyyyMMdd-HHmmss', [System.Globalization.CultureInfo]::InvariantCulture)
    return 'AUD-{0}-{1}' -f $stamp, [guid]::NewGuid().ToString('N').Substring(0, 4)
}

function Write-ADSFAuditJson {
    <#
    .SYNOPSIS
        Écrit un objet en JSON (UTF-8 sans BOM).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Utilisée uniquement par Invoke-ADSFAudit, qui porte ShouldProcess.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$InputObject
    )

    $json = ConvertTo-Json -InputObject $InputObject -Depth 12
    [System.IO.File]::WriteAllText($Path, $json, $script:Utf8NoBom)
}

function Get-ADSFAuditFileHash {
    <#
    .SYNOPSIS
        Empreinte SHA-256 (hexadécimal minuscule) d'un fichier.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Invoke-ADSFAuditCore {
    <#
    .SYNOPSIS
        Évalue un snapshot, calcule les scores et écrit les fichiers de l'audit dans le dossier indiqué.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Utilisée uniquement par Invoke-ADSFAudit, qui porte ShouldProcess.')]
    [CmdletBinding()]
    [OutputType('ADSF.AuditResult')]
    param(
        [Parameter(Mandatory)]
        [string]$SnapshotPath,

        [Parameter(Mandatory)]
        [string]$OutputPath,

        [AllowNull()]
        [string]$ExceptionsPath,

        [AllowNull()]
        [System.Collections.IDictionary]$Thresholds,

        [AllowNull()]
        [string]$Tier0AssetsPath,

        [AllowNull()]
        [string[]]$Rule,

        [AllowNull()]
        [System.Collections.IDictionary]$Context
    )

    $auditId = New-ADSFAuditId
    $auditPath = Join-Path -Path (Join-Path -Path $OutputPath -ChildPath $script:AuditFolderName) -ChildPath $auditId
    $manifest = Import-ADSFSnapshot -Path $SnapshotPath -Manifest
    if ([string]$manifest.Status -ne 'Complete') {
        $missing = @($manifest.Collections | Where-Object -FilterScript { [string]$_.Status -ne 'Collected' } | ForEach-Object -Process { '{0} {1}' -f $_.Name, $_.Status })
        Write-Warning -Message ($script:Strings.AuditPartial -f $manifest.SnapshotId, ($missing -join ', '))
    }

    Write-Progress -Activity 'ADSecFramework' -Status $script:Strings.StepEvaluation -PercentComplete 60
    $evaluation = @{ SnapshotPath = $SnapshotPath }
    if (-not [string]::IsNullOrEmpty($ExceptionsPath)) { $evaluation['ExceptionsPath'] = $ExceptionsPath }
    if ($null -ne $Thresholds) { $evaluation['Thresholds'] = $Thresholds }
    if (-not [string]::IsNullOrEmpty($Tier0AssetsPath)) { $evaluation['Tier0AssetsPath'] = $Tier0AssetsPath }
    if ($null -ne $Rule -and $Rule.Count -gt 0) { $evaluation['Rule'] = $Rule }
    $graphPath = Join-Path -Path $auditPath -ChildPath 'graph.json'
    $evaluation['GraphPath'] = $graphPath
    $findings = @(Invoke-ADSFRuleEvaluation @evaluation)
    $score = $findings | Measure-ADSFScore
    $catalog = Test-ADSFRuleCatalog

    Write-Progress -Activity 'ADSecFramework' -Status $script:Strings.StepReport -PercentComplete 85
    $null = New-Item -Path $auditPath -ItemType Directory -Force -WhatIf:$false -Confirm:$false
    $version = [string]$MyInvocation.MyCommand.Module.Version
    $metadata = [ordered]@{
        AuditId          = $auditId
        Client           = [string]$manifest.Client
        Mission          = [string]$manifest.Mission
        Domain           = [string]$manifest.Domain
        Forest           = [string]$manifest.Forest
        SnapshotId       = [string]$manifest.SnapshotId
        SnapshotStatus   = [string]$manifest.Status
        CollectedAt      = [string]$manifest.CompletedAt
        Catalog          = ('{0} règles, SHA-256 {1}' -f $catalog.Data.RuleCount, $catalog.Data.CatalogSha256)
        FrameworkVersion = $version
    }
    if ($null -ne $Context) {
        foreach ($key in @('Client', 'Mission')) {
            if ($Context.Contains($key) -and -not [string]::IsNullOrEmpty([string]$Context[$key])) { $metadata[$key] = [string]$Context[$key] }
        }
    }
    $summary = [ordered]@{
        AuditId          = $auditId
        Client           = $metadata.Client
        Mission          = $metadata.Mission
        Domain           = $metadata.Domain
        SnapshotId       = $metadata.SnapshotId
        SnapshotStatus   = $metadata.SnapshotStatus
        CollectedAt      = $metadata.CollectedAt
        EvaluatedAt      = [datetime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ss.fffZ', [System.Globalization.CultureInfo]::InvariantCulture)
        CatalogSha256    = $catalog.Data.CatalogSha256
        RuleCount        = $catalog.Data.RuleCount
        FrameworkVersion = $version
        ExceptionsPath   = $ExceptionsPath
        Tier0AssetsPath  = $Tier0AssetsPath
        Score            = $score
    }
    Write-ADSFAuditJson -Path (Join-Path -Path $auditPath -ChildPath 'findings.json') -InputObject $findings
    Write-ADSFAuditJson -Path (Join-Path -Path $auditPath -ChildPath 'summary.json') -InputObject $summary
    $report = @{ Finding = $findings; Score = $score; Metadata = $metadata; Rule = @(Get-ADSFRule); Path = $auditPath }
    if (Test-Path -LiteralPath $graphPath -PathType Leaf) {
        $report['ControlGraph'] = [System.IO.File]::ReadAllText($graphPath, $script:Utf8NoBom) | ConvertFrom-Json
    }
    $null = Export-ADSFReport @report -Confirm:$false
    $files = [ordered]@{}
    foreach ($name in $script:AuditFiles) {
        $files[$name] = Get-ADSFAuditFileHash -Path (Join-Path -Path $auditPath -ChildPath $name)
    }
    foreach ($name in $script:AuditOptionalFiles) {
        $file = Join-Path -Path $auditPath -ChildPath $name
        if (Test-Path -LiteralPath $file -PathType Leaf) {
            $files[$name] = Get-ADSFAuditFileHash -Path $file
        }
    }
    $snapshotManifest = Join-Path -Path $SnapshotPath -ChildPath 'manifest.json'
    if (Test-Path -LiteralPath $SnapshotPath -PathType Leaf) { $snapshotManifest = $SnapshotPath }
    Write-ADSFAuditJson -Path (Join-Path -Path $auditPath -ChildPath 'manifest.json') -InputObject ([ordered]@{
            SchemaVersion          = '1.0'
            AuditId                = $auditId
            SnapshotId             = $metadata.SnapshotId
            SnapshotManifestSha256 = Get-ADSFAuditFileHash -Path $snapshotManifest
            CatalogSha256          = $catalog.Data.CatalogSha256
            Files                  = $files
        })
    $manifestSha256 = Get-ADSFAuditFileHash -Path (Join-Path -Path $auditPath -ChildPath 'manifest.json')
    $reportPath = Join-Path -Path $auditPath -ChildPath 'report.html'
    Write-ADSFLog -Module 'ADSF.Audit' -Action 'Audit.Complete' -Message ($script:Strings.AuditComplete -f $auditId, $findings.Count, $score.Counts.NonCompliant, $score.Global, $reportPath) -Target $auditPath -Data ([ordered]@{
            AuditId        = $auditId
            SnapshotId     = $metadata.SnapshotId
            Global         = $score.Global
            NonCompliant   = $score.Counts.NonCompliant
            ManifestSha256 = $manifestSha256
        }) | Out-Null
    Write-Progress -Activity 'ADSecFramework' -Completed

    return [pscustomobject]@{
        PSTypeName     = 'ADSF.AuditResult'
        AuditId        = $auditId
        Domain         = $metadata.Domain
        SnapshotId     = $metadata.SnapshotId
        Global         = $score.Global
        NonCompliant   = $score.Counts.NonCompliant
        RuleCount      = $findings.Count
        ReportPath     = $reportPath
        Path           = $auditPath
        ManifestSha256 = $manifestSha256
        Score          = $score
        Findings       = $findings
    }
}
