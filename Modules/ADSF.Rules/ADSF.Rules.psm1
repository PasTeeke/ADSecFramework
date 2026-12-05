#Requires -Version 5.1
<#
    ADSF.Rules - catalogue de règles d'audit et évaluation sur un snapshot (lot 2).
    Dépend d'ADSF.Logging, d'ADSF.Configuration, d'ADSF.Core, d'ADSF.Discovery et
    d'ADSF.Inventory, chargés avant. Les règles ne lisent que le snapshot : aucun accès à
    l'annuaire, ce qu'un test statique vérifie.
    Catalogue : <racine>\Rules\Catalog\<CAT>\ADSF-<CAT>-<NNN>.psd1 ; fonctions de détection :
    <racine>\Rules\Detections\<CAT>.ps1, chargées dans la portée de ce module.
#>
Set-StrictMode -Version Latest

foreach ($requiredCommand in @('New-ADSFErrorRecord', 'Test-ADSFConfiguration', 'Import-ADSFSnapshot')) {
    if (-not (Get-Command -Name $requiredCommand -ErrorAction SilentlyContinue)) {
        throw 'ADSF.Rules : les modules ADSF.Logging, ADSF.Configuration, ADSF.Core, ADSF.Discovery et ADSF.Inventory doivent être chargés avant ce module.'
    }
}

$script:Strings = $null
foreach ($culture in @([System.Globalization.CultureInfo]::CurrentUICulture.Name, 'fr-FR')) {
    if ([string]::IsNullOrEmpty($culture)) { continue }
    $candidate = Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath $culture) -ChildPath 'ADSF.Rules.Strings.psd1'
    if (Test-Path -LiteralPath $candidate) {
        $script:Strings = Import-PowerShellDataFile -LiteralPath $candidate
        break
    }
}
if ($null -eq $script:Strings) {
    throw 'ADSF.Rules : fichier de chaînes localisées introuvable.'
}

$script:Utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
$script:Utf8Bom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $true
$script:FrameworkRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$script:RulesRoot = Join-Path -Path $script:FrameworkRoot -ChildPath 'Rules'
$script:CatalogPath = Join-Path -Path $script:RulesRoot -ChildPath 'Catalog'

# Conversions partagées avec ADSF.Discovery (tri ordinal, valeurs du snapshot).
. (Join-Path -Path (Join-Path -Path (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'ADSF.Discovery') -ChildPath 'Private') -ChildPath 'ValueConversion.ps1')
. (Join-Path -Path (Join-Path -Path (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'ADSF.Discovery') -ChildPath 'Private') -ChildPath 'SddlConversion.ps1')

$privateFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Private') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
$detectionFiles = @(Get-ChildItem -Path (Join-Path -Path $script:RulesRoot -ChildPath 'Detections') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
$publicFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Public') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
foreach ($file in @($privateFiles + $detectionFiles + $publicFiles)) {
    . $file.FullName
}

Export-ModuleMember -Function @($publicFiles | ForEach-Object -Process { $_.BaseName })
