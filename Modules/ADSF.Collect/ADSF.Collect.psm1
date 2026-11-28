#Requires -Version 5.1
<#
    ADSF.Collect - collecte en lecture seule de l'annuaire (lot 1).
    Dépend d'ADSF.Logging, d'ADSF.Configuration et d'ADSF.Core, qui doivent être chargés avant.
    Produit l'instantané d'une session de mission : snapshot.ndjson (un objet par ligne) et
    son manifeste snapshot.json (empreinte SHA-256, comptes par type, état des collecteurs).
    N'écrit jamais dans l'annuaire : un test statique le vérifie.
#>
Set-StrictMode -Version Latest

foreach ($requiredCommand in @('New-ADSFErrorRecord', 'Get-ADSFSetting', 'Get-ADSFContext')) {
    if (-not (Get-Command -Name $requiredCommand -ErrorAction SilentlyContinue)) {
        throw 'ADSF.Collect : les modules ADSF.Logging, ADSF.Configuration et ADSF.Core doivent être chargés avant ce module.'
    }
}

$script:Strings = $null
foreach ($culture in @([System.Globalization.CultureInfo]::CurrentUICulture.Name, 'fr-FR')) {
    if ([string]::IsNullOrEmpty($culture)) { continue }
    $candidate = Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath $culture) -ChildPath 'ADSF.Collect.Strings.psd1'
    if (Test-Path -LiteralPath $candidate) {
        $script:Strings = Import-PowerShellDataFile -LiteralPath $candidate
        break
    }
}
if ($null -eq $script:Strings) {
    throw 'ADSF.Collect : fichier de chaînes localisées introuvable.'
}

$script:Utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
$script:SnapshotFormatVersion = '1.0'
$script:SnapshotFileName = 'snapshot.ndjson'
$script:ManifestFileName = 'snapshot.json'

# Collecteurs, dans l'ordre d'exécution. Les descriptions sont dans le fichier de chaînes.
$script:Collectors = @(
    @{ Name = 'Forest'; Function = 'Get-ADSFForestRecord'; RecordTypes = @('Forest') }
    @{ Name = 'Domain'; Function = 'Get-ADSFDomainRecord'; RecordTypes = @('Domain', 'GpoLink') }
    @{ Name = 'DomainControllers'; Function = 'Get-ADSFDomainControllerRecord'; RecordTypes = @('DomainController') }
    @{ Name = 'Trusts'; Function = 'Get-ADSFTrustRecord'; RecordTypes = @('Trust') }
    @{ Name = 'PasswordPolicies'; Function = 'Get-ADSFPasswordPolicyRecord'; RecordTypes = @('PasswordPolicy') }
    @{ Name = 'OrganizationalUnits'; Function = 'Get-ADSFOrganizationalUnitRecord'; RecordTypes = @('OrganizationalUnit', 'GpoLink') }
    @{ Name = 'Users'; Function = 'Get-ADSFUserRecord'; RecordTypes = @('User') }
    @{ Name = 'Computers'; Function = 'Get-ADSFComputerRecord'; RecordTypes = @('Computer') }
    @{ Name = 'Groups'; Function = 'Get-ADSFGroupRecord'; RecordTypes = @('Group') }
    @{ Name = 'ServiceAccounts'; Function = 'Get-ADSFServiceAccountRecord'; RecordTypes = @('ServiceAccount') }
    @{ Name = 'GroupPolicies'; Function = 'Get-ADSFGroupPolicyRecord'; RecordTypes = @('GroupPolicy') }
    @{ Name = 'Sites'; Function = 'Get-ADSFSiteRecord'; RecordTypes = @('Site', 'GpoLink') }
    @{ Name = 'Acl'; Function = 'Get-ADSFAclRecord'; RecordTypes = @('Acl') }
)

# Attributs facultatifs : demandés seulement si le schéma de la forêt les connaît.
$script:OptionalSchemaAttributes = @(
    'msDS-KeyCredentialLink'
    'msDS-AllowedToActOnBehalfOfOtherIdentity'
    'msDS-GroupMSAMembership'
    'ms-Mcs-AdmPwdExpirationTime'
    'msLAPS-PasswordExpirationTime'
)

# userAccountControl ([MS-ADTS] 2.2.16). Noms techniques, non traduits.
$script:UacFlags = [ordered]@{
    SCRIPT                         = 0x1
    ACCOUNTDISABLE                 = 0x2
    HOMEDIR_REQUIRED               = 0x8
    LOCKOUT                        = 0x10
    PASSWD_NOTREQD                 = 0x20
    PASSWD_CANT_CHANGE             = 0x40
    ENCRYPTED_TEXT_PWD_ALLOWED     = 0x80
    TEMP_DUPLICATE_ACCOUNT         = 0x100
    NORMAL_ACCOUNT                 = 0x200
    INTERDOMAIN_TRUST_ACCOUNT      = 0x800
    WORKSTATION_TRUST_ACCOUNT      = 0x1000
    SERVER_TRUST_ACCOUNT           = 0x2000
    DONT_EXPIRE_PASSWORD           = 0x10000
    MNS_LOGON_ACCOUNT              = 0x20000
    SMARTCARD_REQUIRED             = 0x40000
    TRUSTED_FOR_DELEGATION         = 0x80000
    NOT_DELEGATED                  = 0x100000
    USE_DES_KEY_ONLY               = 0x200000
    DONT_REQ_PREAUTH               = 0x400000
    PASSWORD_EXPIRED               = 0x800000
    TRUSTED_TO_AUTH_FOR_DELEGATION = 0x1000000
    PARTIAL_SECRETS_ACCOUNT        = 0x4000000
}

# msDS-SupportedEncryptionTypes ([MS-KILE] 2.2.7).
$script:EncryptionTypeFlags = [ordered]@{
    'DES-CBC-CRC'             = 0x1
    'DES-CBC-MD5'             = 0x2
    'RC4-HMAC'                = 0x4
    'AES128-CTS-HMAC-SHA1-96' = 0x8
    'AES256-CTS-HMAC-SHA1-96' = 0x10
    'AES256-CTS-HMAC-SHA1-96-SK' = 0x20
}

# trustAttributes ([MS-ADTS] 6.1.6.7.9).
$script:TrustAttributeFlags = [ordered]@{
    NON_TRANSITIVE                     = 0x1
    UPLEVEL_ONLY                       = 0x2
    QUARANTINED_DOMAIN                 = 0x4
    FOREST_TRANSITIVE                  = 0x8
    CROSS_ORGANIZATION                 = 0x10
    WITHIN_FOREST                      = 0x20
    TREAT_AS_EXTERNAL                  = 0x40
    USES_RC4_ENCRYPTION                = 0x80
    CROSS_ORGANIZATION_NO_TGT_DELEGATION = 0x200
    PIM_TRUST                          = 0x400
    CROSS_ORGANIZATION_ENABLE_TGT_DELEGATION = 0x800
}
$script:TrustDirections = @{ 0 = 'Disabled'; 1 = 'Inbound'; 2 = 'Outbound'; 3 = 'Bidirectional' }
$script:TrustTypes = @{ 1 = 'Downlevel'; 2 = 'Uplevel'; 3 = 'Mit'; 4 = 'Dce' }
$script:GpoStatuses = @{ 0 = 'AllSettingsEnabled'; 1 = 'UserSettingsDisabled'; 2 = 'ComputerSettingsDisabled'; 3 = 'AllSettingsDisabled' }

$privateFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Private') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
$publicFiles = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Public') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
foreach ($file in @($privateFiles + $publicFiles)) {
    . $file.FullName
}

Export-ModuleMember -Function @($publicFiles | ForEach-Object -Process { $_.BaseName })
