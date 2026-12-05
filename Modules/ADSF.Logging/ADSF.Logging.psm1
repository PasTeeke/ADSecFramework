#Requires -Version 5.1
<#
    ADSF.Logging - module de fondation d'ADSecFramework.
    Aucune dépendance. Fournit le journal chaîné (JSONL), les erreurs typées
    et les objets de résultat de validation partagés par tous les modules.
#>
Set-StrictMode -Version Latest

# Chaînes localisées : culture courante, puis fr-FR par défaut.
$script:Strings = $null
foreach ($culture in @([System.Globalization.CultureInfo]::CurrentUICulture.Name, 'fr-FR')) {
    if ([string]::IsNullOrEmpty($culture)) { continue }
    $candidate = Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath $culture) -ChildPath 'ADSF.Logging.Strings.psd1'
    if (Test-Path -LiteralPath $candidate) {
        $script:Strings = Import-PowerShellDataFile -LiteralPath $candidate
        break
    }
}
if ($null -eq $script:Strings) {
    throw 'ADSF.Logging : fichier de chaînes localisées introuvable.'
}

# Catalogue des codes d'erreur de tout le framework.
$script:ErrorCatalog = Import-PowerShellDataFile -LiteralPath (Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Data') -ChildPath 'ErrorCodes.psd1')

# État de la session de journal courante.
$script:ADSFLogSession = $null
$script:LevelRank = @{ Debug = 0; Info = 1; Warning = 2; Error = 3 }
$script:Utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
$script:GenesisHash = '0' * 64
$script:EventLogSource = 'ADSecFramework'
$script:EventIdBase = @{
    'ADSF.Core'          = 1000
    'ADSF.Logging'       = 2000
    'ADSF.Configuration' = 3000
    'ADSF.Discovery'     = 4000
    'ADSF.Inventory'     = 5000
    'ADSF.Rules'         = 6000
    'ADSF.Audit'         = 7000
    'ADSF.Reporting'     = 8000
}
$script:SensitiveNamePattern = '(?i)(password|passwd|pwd|secret|credential|token|key)'
$script:SensitiveNameAllowList = @('tokenGroups', 'tokenGroupsGlobalAndUniversal', 'msDS-KeyVersionNumber', 'KeyVersionNumber', 'RegistryKey', 'KeyName')

$privateFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Private') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
$publicFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Public') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
foreach ($file in @($privateFiles + $publicFiles)) {
    . $file.FullName
}

Export-ModuleMember -Function @($publicFiles | ForEach-Object -Process { $_.BaseName })
