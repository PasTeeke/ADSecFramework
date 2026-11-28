#Requires -Version 5.1
<#
    ADSF.Core - sessions de mission et services communs d'ADSecFramework.
    Dépend d'ADSF.Logging et d'ADSF.Configuration, qui doivent être chargés avant.
    N'écrit jamais dans l'annuaire : les accès AD de ce module sont tous en lecture.
#>
Set-StrictMode -Version Latest

foreach ($requiredCommand in @('New-ADSFErrorRecord', 'Get-ADSFSetting')) {
    if (-not (Get-Command -Name $requiredCommand -ErrorAction SilentlyContinue)) {
        throw 'ADSF.Core : les modules ADSF.Logging et ADSF.Configuration doivent être chargés avant ce module.'
    }
}

$script:Strings = $null
foreach ($culture in @([System.Globalization.CultureInfo]::CurrentUICulture.Name, 'fr-FR')) {
    if ([string]::IsNullOrEmpty($culture)) { continue }
    $candidate = Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath $culture) -ChildPath 'ADSF.Core.Strings.psd1'
    if (Test-Path -LiteralPath $candidate) {
        $script:Strings = Import-PowerShellDataFile -LiteralPath $candidate
        break
    }
}
if ($null -eq $script:Strings) {
    throw 'ADSF.Core : fichier de chaînes localisées introuvable.'
}

# Racine du framework : <racine>\Modules\ADSF.Core
$script:FrameworkRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$script:Utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false

# État de la session de mission.
$script:ADSFContext = $null
$script:ADSFCredential = $null
$script:PrincipalCache = @{}

$script:WriteModes = @('Preparation', 'Apply')
$script:PrivilegedModes = @('Preparation', 'Apply', 'Verify')
$script:DomainModeOrder = @(
    'Windows2000Domain', 'Windows2003InterimDomain', 'Windows2003Domain', 'Windows2008Domain',
    'Windows2008R2Domain', 'Windows2012Domain', 'Windows2012R2Domain', 'Windows2016Domain', 'Windows2025Domain'
)
$script:ForestLevelRids = @(518, 519, 527)
$script:PlanStatuses = @('Draft', 'Approved', 'Applied', 'PartiallyApplied', 'Failed', 'RolledBack', 'Cancelled')
$script:PlanRisks = @('Low', 'Medium', 'High', 'Critical')
$script:CanonicalTimestampPattern = '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$'
$script:IsoDateTimePattern = '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}'
$script:IntegrityFiles = @('ADSecFramework.cat', 'ADSecFramework.sha256')
# Noms de propriétés réservés aux secrets, refusés dans un plan. Correspondance exacte :
# PasswordNeverExpires ou msDS-KeyVersionNumber restent acceptés.
$script:PlanSecretNamePattern = '^(?i)(password|passwd|pwd|newpassword|oldpassword|secret|clientsecret|sharedsecret|credential|credentials|token|accesstoken|refreshtoken|apikey|privatekey|passphrase|pin)$'

$privateFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Private') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
$publicFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Public') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
foreach ($file in @($privateFiles + $publicFiles)) {
    . $file.FullName
}

Export-ModuleMember -Function @($publicFiles | ForEach-Object -Process { $_.BaseName })
