#Requires -Version 5.1
<#
    ADSF.Configuration - paramètres globaux, profils clients et fiches de mission.
    Toute la configuration est en .psd1, lue par Import-PowerShellDataFile qui n'exécute
    aucun code. Les schémas sont eux aussi des .psd1, vérifiés par un validateur interne
    (Test-Json n'existe pas sous PowerShell 5.1).
    Dépend d'ADSF.Logging, qui doit être chargé avant.
#>
Set-StrictMode -Version Latest

if (-not (Get-Command -Name 'New-ADSFErrorRecord' -ErrorAction SilentlyContinue)) {
    throw 'ADSF.Configuration : le module ADSF.Logging doit être chargé avant ce module.'
}

$script:Strings = $null
foreach ($culture in @([System.Globalization.CultureInfo]::CurrentUICulture.Name, 'fr-FR')) {
    if ([string]::IsNullOrEmpty($culture)) { continue }
    $candidate = Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath $culture) -ChildPath 'ADSF.Configuration.Strings.psd1'
    if (Test-Path -LiteralPath $candidate) {
        $script:Strings = Import-PowerShellDataFile -LiteralPath $candidate
        break
    }
}
if ($null -eq $script:Strings) {
    throw 'ADSF.Configuration : fichier de chaînes localisées introuvable.'
}

$script:DataPath = Join-Path -Path $PSScriptRoot -ChildPath 'Data'
$script:SchemaPath = Join-Path -Path $PSScriptRoot -ChildPath 'Schemas'
$script:SchemaCache = @{}
$script:Utf8Bom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $true
$script:ReservedClientNames = @('Profiles')
$script:DefaultThresholds = [ordered]@{
    InactiveDays             = 90
    KrbtgtPasswordMaxAgeDays = 180
    AdminPasswordMaxAgeDays  = 365
    MaxDomainAdmins          = 10
    MinPasswordLength        = 12
}
$script:DefaultRetentionDays = 90

$privateFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Private') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
$publicFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Public') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
foreach ($file in @($privateFiles + $publicFiles)) {
    . $file.FullName
}

Export-ModuleMember -Function @($publicFiles | ForEach-Object -Process { $_.BaseName })
