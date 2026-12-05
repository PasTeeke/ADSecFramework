#Requires -Version 5.1
<#
    ADSF.Reporting - rapports d'audit (lot 2) : page HTML autonome, sans script ni ressource
    externe, et export CSV des constats. Toutes les valeurs venant de l'annuaire sont encodées
    avant d'être placées dans la page. Dépend d'ADSF.Logging, chargé avant.
#>
Set-StrictMode -Version Latest

if (-not (Get-Command -Name 'New-ADSFErrorRecord' -ErrorAction SilentlyContinue)) {
    throw 'ADSF.Reporting : le module ADSF.Logging doit être chargé avant ce module.'
}

$script:Strings = $null
foreach ($culture in @([System.Globalization.CultureInfo]::CurrentUICulture.Name, 'fr-FR')) {
    if ([string]::IsNullOrEmpty($culture)) { continue }
    $candidate = Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath $culture) -ChildPath 'ADSF.Reporting.Strings.psd1'
    if (Test-Path -LiteralPath $candidate) {
        $script:Strings = Import-PowerShellDataFile -LiteralPath $candidate
        break
    }
}
if ($null -eq $script:Strings) {
    throw 'ADSF.Reporting : fichier de chaînes localisées introuvable.'
}

$script:Utf8Bom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $true
$script:StatusOrder = @{ NonCompliant = 0; Exception = 1; NotEvaluated = 2; Compliant = 3; NotApplicable = 4 }
$script:SeverityOrder = @{ Critical = 0; High = 1; Medium = 2; Low = 3; Info = 4 }
$script:CategoryOrder = @('PRIV', 'ACL', 'ACC', 'KRB', 'DC', 'GPO', 'TIER', 'HYB')

$privateFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Private') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
$publicFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Public') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
foreach ($file in @($privateFiles + $publicFiles)) {
    . $file.FullName
}

Export-ModuleMember -Function @($publicFiles | ForEach-Object -Process { $_.BaseName })
