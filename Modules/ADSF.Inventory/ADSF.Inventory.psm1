#Requires -Version 5.1
<#
    ADSF.Inventory - collecte en lecture seule et snapshot de l'annuaire (lot 1).
    Dépend d'ADSF.Logging, d'ADSF.Configuration, d'ADSF.Core et d'ADSF.Discovery, chargés avant.
    Écrit le snapshot d'une session : un dossier de fichiers NDJSON (un par collection) et son
    manifest.json (empreinte SHA-256 de chaque fichier). Le relit après contrôle d'intégrité et
    de schéma. N'écrit jamais dans l'annuaire ni dans le SYSVOL : un test statique le vérifie.
#>
Set-StrictMode -Version Latest

foreach ($requiredCommand in @('New-ADSFErrorRecord', 'Test-ADSFConfiguration', 'Get-ADSFContext', 'Get-ADSFTopology')) {
    if (-not (Get-Command -Name $requiredCommand -ErrorAction SilentlyContinue)) {
        throw 'ADSF.Inventory : les modules ADSF.Logging, ADSF.Configuration, ADSF.Core et ADSF.Discovery doivent être chargés avant ce module.'
    }
}

$script:Strings = $null
foreach ($culture in @([System.Globalization.CultureInfo]::CurrentUICulture.Name, 'fr-FR')) {
    if ([string]::IsNullOrEmpty($culture)) { continue }
    $candidate = Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath $culture) -ChildPath 'ADSF.Inventory.Strings.psd1'
    if (Test-Path -LiteralPath $candidate) {
        $script:Strings = Import-PowerShellDataFile -LiteralPath $candidate
        break
    }
}
if ($null -eq $script:Strings) {
    throw 'ADSF.Inventory : fichier de chaînes localisées introuvable.'
}

$script:Utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
$script:SnapshotSchemaVersion = '1.0'
$script:SnapshotFolderName = 'Snapshot'
$script:ManifestFileName = 'manifest.json'
$script:MaxReportedLineIssues = 20
# Snapshots déjà contrôlés en entier dans cette session PowerShell : chemin du manifeste ->
# empreinte du manifeste, empreintes des fichiers et nombre d'enregistrements. Un nouveau
# contrôle ne refait que les empreintes, pas la relecture ligne à ligne.
$script:VerifiedSnapshots = @{}
# Nombre de valeurs de member au-delà duquel ADWS peut tronquer la liste : relecture par memberOf.
$script:MemberValueLimit = 5000
# Sections de GptTmpl.inf gardées dans le snapshot.
$script:SecurityTemplateSections = @('System Access', 'Event Audit', 'Privilege Rights', 'Group Membership', 'Registry Values')

# Collections, dans l'ordre d'exécution. Les descriptions sont dans le fichier de chaînes.
$script:Collections = @(
    @{ Name = 'topology'; Function = 'Get-ADSFTopologyCollectionRecord'; RecordTypes = @('Forest', 'Domain', 'DomainController', 'Site') }
    @{ Name = 'trusts'; Function = 'Get-ADSFTrustCollectionRecord'; RecordTypes = @('Trust') }
    @{ Name = 'passwordpolicies'; Function = 'Get-ADSFPasswordPolicyCollectionRecord'; RecordTypes = @('PasswordPolicy') }
    @{ Name = 'ous'; Function = 'Get-ADSFOrganizationalUnitCollectionRecord'; RecordTypes = @('OrganizationalUnit') }
    @{ Name = 'users'; Function = 'Get-ADSFUserCollectionRecord'; RecordTypes = @('User') }
    @{ Name = 'computers'; Function = 'Get-ADSFComputerCollectionRecord'; RecordTypes = @('Computer') }
    @{ Name = 'groups'; Function = 'Get-ADSFGroupCollectionRecord'; RecordTypes = @('Group') }
    @{ Name = 'serviceaccounts'; Function = 'Get-ADSFServiceAccountCollectionRecord'; RecordTypes = @('ServiceAccount') }
    @{ Name = 'gpos'; Function = 'Get-ADSFGroupPolicyCollectionRecord'; RecordTypes = @('GroupPolicy') }
    @{ Name = 'gpolinks'; Function = 'Get-ADSFGpoLinkCollectionRecord'; RecordTypes = @('GpoLink') }
    @{ Name = 'sysvol'; Function = 'Get-ADSFSysvolCollectionRecord'; RecordTypes = @('SysvolPolicy') }
    @{ Name = 'acls'; Function = 'Get-ADSFAclCollectionRecord'; RecordTypes = @('Acl') }
    @{ Name = 'permissions'; Function = 'Get-ADSFPermissionCollectionRecord'; RecordTypes = @('PermissionFilter', 'ClassDefault', 'Permission') }
    @{ Name = 'tier0hints'; Function = 'Get-ADSFTier0HintCollectionRecord'; RecordTypes = @('Tier0Hint') }
)

# Conversions partagées avec ADSF.Discovery (même fichier, chargé dans la portée de ce module).
. (Join-Path -Path (Join-Path -Path (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'ADSF.Discovery') -ChildPath 'Private') -ChildPath 'ValueConversion.ps1')
. (Join-Path -Path (Join-Path -Path (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'ADSF.Discovery') -ChildPath 'Private') -ChildPath 'SddlConversion.ps1')

$privateFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Private') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
$publicFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Public') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
foreach ($file in @($privateFiles + $publicFiles)) {
    . $file.FullName
}

Export-ModuleMember -Function @($publicFiles | ForEach-Object -Process { $_.BaseName })
