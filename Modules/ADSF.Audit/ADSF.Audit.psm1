#Requires -Version 5.1
<#
    ADSF.Audit - étape 1 du flux : audit en une commande (lot 2). Ouvre la session si besoin,
    prend le snapshot, évalue les règles, calcule les scores et écrit le rapport dans
    <dossier de session>\Audit\<AuditId>\. Lecture seule : aucune écriture dans l'annuaire.
    Dépend de tous les modules des lots 0 à 2, chargés avant.
#>
Set-StrictMode -Version Latest

foreach ($requiredCommand in @('New-ADSFErrorRecord', 'Enter-ADSFMission', 'New-ADSFSnapshot', 'Invoke-ADSFRuleEvaluation', 'Export-ADSFReport')) {
    if (-not (Get-Command -Name $requiredCommand -ErrorAction SilentlyContinue)) {
        throw 'ADSF.Audit : les modules ADSF.Logging, ADSF.Configuration, ADSF.Core, ADSF.Discovery, ADSF.Inventory, ADSF.Rules et ADSF.Reporting doivent être chargés avant ce module.'
    }
}

$script:Strings = $null
foreach ($culture in @([System.Globalization.CultureInfo]::CurrentUICulture.Name, 'fr-FR')) {
    if ([string]::IsNullOrEmpty($culture)) { continue }
    $candidate = Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath $culture) -ChildPath 'ADSF.Audit.Strings.psd1'
    if (Test-Path -LiteralPath $candidate) {
        $script:Strings = Import-PowerShellDataFile -LiteralPath $candidate
        break
    }
}
if ($null -eq $script:Strings) {
    throw 'ADSF.Audit : fichier de chaînes localisées introuvable.'
}

$script:Utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
$script:AuditFolderName = 'Audit'
$script:AuditFiles = @('findings.json', 'summary.json', 'report.html', 'findings.csv')
# Écrits seulement si le snapshot porte la collection des permissions.
$script:AuditOptionalFiles = @('graph.json', 'paths.csv')

# Affichage par défaut d'un résultat d'audit : l'essentiel, le détail reste dans les propriétés.
Update-TypeData -TypeName 'ADSF.AuditResult' -DefaultDisplayPropertySet @('Domain', 'Global', 'NonCompliant', 'RuleCount', 'ReportPath') -Force

$privateFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Private') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
$publicFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Public') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
foreach ($file in @($privateFiles + $publicFiles)) {
    . $file.FullName
}

Export-ModuleMember -Function @($publicFiles | ForEach-Object -Process { $_.BaseName })
