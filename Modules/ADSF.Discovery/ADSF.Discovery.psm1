#Requires -Version 5.1
<#
    ADSF.Discovery - topologie de la forêt en lecture seule (lot 1).
    Dépend d'ADSF.Logging, d'ADSF.Configuration et d'ADSF.Core, qui doivent être chargés avant.
    Décrit la forêt, le domaine, les DC, les niveaux fonctionnels, les FSMO, les sites, les
    approbations et le schéma. N'écrit jamais dans l'annuaire : un test statique le vérifie.
    Private/ValueConversion.ps1 est aussi chargé par ADSF.Inventory.
#>
Set-StrictMode -Version Latest

foreach ($requiredCommand in @('New-ADSFErrorRecord', 'Get-ADSFSetting', 'Get-ADSFContext')) {
    if (-not (Get-Command -Name $requiredCommand -ErrorAction SilentlyContinue)) {
        throw 'ADSF.Discovery : les modules ADSF.Logging, ADSF.Configuration et ADSF.Core doivent être chargés avant ce module.'
    }
}

$script:Strings = $null
foreach ($culture in @([System.Globalization.CultureInfo]::CurrentUICulture.Name, 'fr-FR')) {
    if ([string]::IsNullOrEmpty($culture)) { continue }
    $candidate = Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath $culture) -ChildPath 'ADSF.Discovery.Strings.psd1'
    if (Test-Path -LiteralPath $candidate) {
        $script:Strings = Import-PowerShellDataFile -LiteralPath $candidate
        break
    }
}
if ($null -eq $script:Strings) {
    throw 'ADSF.Discovery : fichier de chaînes localisées introuvable.'
}

# Attributs facultatifs : demandés seulement si le schéma de la forêt les connaît.
$script:OptionalSchemaAttributes = @(
    'msDS-KeyCredentialLink'
    'msDS-AllowedToActOnBehalfOfOtherIdentity'
    'msDS-GroupMSAMembership'
    'ms-Mcs-AdmPwdExpirationTime'
    'msLAPS-PasswordExpirationTime'
)

$privateFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Private') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
$publicFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Public') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
foreach ($file in @($privateFiles + $publicFiles)) {
    . $file.FullName
}

Export-ModuleMember -Function @($publicFiles | ForEach-Object -Process { $_.BaseName })
