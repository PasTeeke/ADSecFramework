#Requires -Version 5.1
#Requires -Modules ActiveDirectory
<#
.SYNOPSIS
    LABO UNIQUEMENT : crée des écarts contrôlés pour vérifier les règles d'audit d'ADSecFramework.
.DESCRIPTION
    Refuse de s'exécuter si le domaine courant n'est pas celui passé en -Domain, ou si son nom
    DNS ne se termine pas par .test. Tous les objets sont créés dans l'OU ADSF-Labo, à la racine
    du domaine, et retirés par Remove-ADSFLabFault.ps1. Les mots de passe des comptes créés sont
    aléatoires et ne sont ni affichés ni enregistrés. Le cpassword posé dans la GPO de labo est
    une valeur factice, pas un mot de passe.

    Écarts créés, règle attendue entre parenthèses :
      lab-asrep        préauthentification Kerberos désactivée (ADSF-ACC-005)
      lab-noexpire     mot de passe sans expiration (ADSF-ACC-002)
      lab-passnotreq   mot de passe non obligatoire (ADSF-ACC-003)
      lab-reversible   chiffrement réversible (ADSF-ACC-004)
      lab-des          USE_DES_KEY_ONLY (ADSF-KRB-008)
      lab-svc          SPN sans AES (ADSF-KRB-006, ADSF-KRB-004)
      lab-admin        membre de Domain Admins, SPN, délégable, hors Protected Users, sans expiration
                       (ADSF-PRIV-006, ADSF-PRIV-007, ADSF-KRB-007, ADSF-ACC-010)
      LAB-UNCONST      délégation non contrainte (ADSF-KRB-002)
      LAB-KCD          délégation contrainte vers le LDAP d'un DC (ADSF-KRB-003)
      lab-grp-a / b    boucle d'imbrication (ADSF-PRIV-010)
      GPO ADSF-Labo-Vide       GPO vide et non liée (ADSF-GPO-002, ADSF-GPO-003)
      GPO ADSF-Labo-Cpassword  préférence avec cpassword factice (ADSF-GPO-001)
    Chemins de contrôle vers le Tier 0 (ACE posées hors de l'OU, retirées par Remove-ADSFLabFault.ps1) :
      lab-acl-wd       WriteDacl sur la racine du domaine (ADSF-ACL-001)
      lab-dcsync       droits de réplication des secrets sur la racine du domaine (ADSF-ACL-002)
      lab-acl-sdh      contrôle total sur AdminSDHolder (ADSF-ACL-003) ; SDProp le recopie ensuite
                       sur les comptes et groupes protégés
      lab-grp-gpo      droit de modifier la GPO ADSF-Labo-DC, vide et liée à l'OU des contrôleurs
                       de domaine (ADSF-ACL-001)
      lab-grp-helpdesk droit d'ajouter des membres à lab-grp-ops, qui a WriteDacl sur l'OU des
                       contrôleurs de domaine (chemin en 2 étapes, ADSF-ACL-001)
      lab-deploy       réinitialisation du mot de passe de lab-ops-user, membre de lab-grp-ops
                       (chemin en 3 étapes, ADSF-ACL-001)
    Identité hybride factice (aucun service Entra n'est installé) :
      MSOL_adsflab01   compte de synchronisation factice, serveur LAB-SYNC, droits de
                       réplication (ADSF-HYB-002)
      lab-rbcd         écriture de la délégation basée sur les ressources de LAB-SYNC (ADSF-HYB-001)
      AZUREADSSOACC$   compte SSO factice à clé récente (ADSF-HYB-003 conforme)
.PARAMETER Domain
    Nom DNS du domaine de labo, saisi en toutes lettres pour confirmer la cible.
.EXAMPLE
    .\Tests\Lab\Set-ADSFLabFault.ps1 -Domain lab.adsf.test
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)]
    [string]$Domain
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Assert-ADSFLabDomain {
    <#
    .SYNOPSIS
        Refuse tout domaine qui n'est pas un labo : nom DNS en .test (RFC 2606) et nom confirmé par l'opérateur.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory)]
        [string]$Domain
    )

    $current = Get-ADDomain
    if (-not [string]::Equals($current.DNSRoot, $Domain, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw ('Le domaine courant est {0}, pas {1} : arrêt.' -f $current.DNSRoot, $Domain)
    }
    if (-not $current.DNSRoot.EndsWith('.test', [System.StringComparison]::OrdinalIgnoreCase)) {
        throw ('{0} n''est pas un domaine de labo (nom en .test exigé) : ce script ne s''exécute jamais sur un annuaire de production.' -f $current.DNSRoot)
    }
    return $current
}

function New-ADSFLabPassword {
    <#
    .SYNOPSIS
        Mot de passe aléatoire de 32 caractères, jamais affiché.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit une valeur en mémoire.')]
    [CmdletBinding()]
    [OutputType([securestring])]
    param()

    $bytes = New-Object -TypeName byte[] -ArgumentList 24
    $generator = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try { $generator.GetBytes($bytes) } finally { $generator.Dispose() }
    $text = [Convert]::ToBase64String($bytes) + 'aA1!'
    $secure = New-Object -TypeName System.Security.SecureString
    foreach ($character in $text.ToCharArray()) { $secure.AppendChar($character) }
    $secure.MakeReadOnly()
    return $secure
}

$adDomain = Assert-ADSFLabDomain -Domain $Domain
$ou = 'OU=ADSF-Labo,{0}' -f $adDomain.DistinguishedName
if (-not $PSCmdlet.ShouldProcess($ou, 'Créer les écarts de labo (comptes, ordinateurs, groupes, GPO)')) {
    return
}
if (-not (Get-ADOrganizationalUnit -Filter "DistinguishedName -eq '$ou'" -ErrorAction SilentlyContinue)) {
    New-ADOrganizationalUnit -Name 'ADSF-Labo' -Path $adDomain.DistinguishedName -Description 'ADSecFramework - écarts de labo (Set-ADSFLabFault.ps1)' -ProtectedFromAccidentalDeletion $false
}

function New-ADSFLabUser {
    <#
    .SYNOPSIS
        Crée un compte utilisateur activé dans l'OU de labo, s'il n'existe pas.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [hashtable]$Extra = @{}
    )

    $existing = Get-ADUser -Filter "SamAccountName -eq '$Name'" -ErrorAction SilentlyContinue
    if ($null -ne $existing) {
        return $existing
    }
    if ($PSCmdlet.ShouldProcess($Name, 'Créer le compte de labo')) {
        New-ADUser -Name $Name -SamAccountName $Name -Path $ou -AccountPassword (New-ADSFLabPassword) -Enabled $true @Extra
        return (Get-ADUser -Identity $Name)
    }
}

$null = New-ADSFLabUser -Name 'lab-asrep'
Set-ADAccountControl -Identity 'lab-asrep' -DoesNotRequirePreAuth $true
$null = New-ADSFLabUser -Name 'lab-noexpire'
Set-ADUser -Identity 'lab-noexpire' -PasswordNeverExpires $true
$null = New-ADSFLabUser -Name 'lab-passnotreq'
Set-ADUser -Identity 'lab-passnotreq' -PasswordNotRequired $true
$null = New-ADSFLabUser -Name 'lab-reversible'
Set-ADUser -Identity 'lab-reversible' -AllowReversiblePasswordEncryption $true
$null = New-ADSFLabUser -Name 'lab-des'
Set-ADAccountControl -Identity 'lab-des' -UseDESKeyOnly $true
$null = New-ADSFLabUser -Name 'lab-svc'
Set-ADUser -Identity 'lab-svc' -ServicePrincipalNames @{ Add = ('HTTP/lab-svc.{0}' -f $adDomain.DNSRoot) } -Replace @{ 'msDS-SupportedEncryptionTypes' = 4 }
$null = New-ADSFLabUser -Name 'lab-admin'
Set-ADUser -Identity 'lab-admin' -PasswordNeverExpires $true -ServicePrincipalNames @{ Add = ('HTTP/lab-admin.{0}' -f $adDomain.DNSRoot) }
$domainAdmins = Get-ADGroup -Identity ('{0}-512' -f $adDomain.DomainSID.Value)
Add-ADGroupMember -Identity $domainAdmins -Members 'lab-admin'

foreach ($computer in @('LAB-UNCONST', 'LAB-KCD')) {
    if (-not (Get-ADComputer -Filter "SamAccountName -eq '$computer`$'" -ErrorAction SilentlyContinue)) {
        New-ADComputer -Name $computer -SamAccountName $computer -Path $ou -Enabled $true
    }
}
Set-ADComputer -Identity 'LAB-UNCONST' -TrustedForDelegation $true
$dc = Get-ADDomainController -Discover -DomainName $adDomain.DNSRoot
# -Discover renvoie HostName sous forme de collection : en extraire la chaîne, sinon -f écrit le nom du type.
$dcHostName = [string](@($dc.HostName)[0])
Set-ADComputer -Identity 'LAB-KCD' -Replace @{ 'msDS-AllowedToDelegateTo' = @(('ldap/{0}' -f $dcHostName)) }

foreach ($group in @('lab-grp-a', 'lab-grp-b')) {
    if (-not (Get-ADGroup -Filter "SamAccountName -eq '$group'" -ErrorAction SilentlyContinue)) {
        New-ADGroup -Name $group -SamAccountName $group -GroupScope Global -GroupCategory Security -Path $ou
    }
}
Add-ADGroupMember -Identity 'lab-grp-a' -Members 'lab-grp-b'
Add-ADGroupMember -Identity 'lab-grp-b' -Members 'lab-grp-a'

if (Get-Module -ListAvailable -Name 'GroupPolicy') {
    Import-Module -Name 'GroupPolicy'
    if (-not (Get-GPO -Name 'ADSF-Labo-Vide' -ErrorAction SilentlyContinue)) {
        $null = New-GPO -Name 'ADSF-Labo-Vide' -Comment 'ADSecFramework - labo'
    }
    $gpo = Get-GPO -Name 'ADSF-Labo-Cpassword' -ErrorAction SilentlyContinue
    if ($null -eq $gpo) {
        $gpo = New-GPO -Name 'ADSF-Labo-Cpassword' -Comment 'ADSecFramework - labo'
    }
    $folder = '\\{0}\SYSVOL\{0}\Policies\{{{1}}}\Machine\Preferences\Groups' -f $adDomain.DNSRoot, $gpo.Id
    $null = New-Item -Path $folder -ItemType Directory -Force
    # Valeur factice : la règle ADSF-GPO-001 détecte la présence de l'attribut, pas sa valeur.
    $xml = '<?xml version="1.0" encoding="utf-8"?><Groups clsid="{3125E937-EB16-4b4c-9934-544FC6D24D26}"><User clsid="{DF5F1855-51E5-4d24-8B1A-D9BDE98BA1D1}" name="lab-local" changed="2026-01-01 00:00:00" uid="{8C9F3D2E-1A4B-4C6D-9E8F-0A1B2C3D4E5F}"><Properties action="U" userName="lab-local" cpassword="ADSF-LABO-VALEUR-FACTICE"/></User></Groups>'
    [System.IO.File]::WriteAllText((Join-Path -Path $folder -ChildPath 'Groups.xml'), $xml, (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false))
}
else {
    Write-Warning -Message 'Module GroupPolicy absent : les écarts de GPO (ADSF-GPO-001 à 003) ne sont pas créés.'
}

# Chemins de contrôle : ACE explicites, non héritables, sur des actifs Tier 0.
$rightGuid = @{
    ReplicationChanges    = [guid]'1131f6aa-9c07-11d1-f79f-00c04fc2dcd2'
    ReplicationChangesAll = [guid]'1131f6ad-9c07-11d1-f79f-00c04fc2dcd2'
    ForceChangePassword   = [guid]'00299570-246d-11d0-a768-00aa006e0529'
    Member                = [guid]'bf9679c0-0de6-11d0-a285-00aa003049e2'
    AllowedToAct          = [guid]'3f78c3e5-f79a-46bd-a0b8-9d18116ddc79'
}

function Add-ADSFLabAce {
    <#
    .SYNOPSIS
        Ajoute une ACE Allow non héritable pour un compte ou un groupe de l'OU de labo.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Target,

        [Parameter(Mandatory)]
        [string]$Principal,

        [Parameter(Mandatory)]
        [System.DirectoryServices.ActiveDirectoryRights]$Rights,

        [guid]$ObjectType = [guid]::Empty
    )

    $sid = (Get-ADObject -Filter "SamAccountName -eq '$Principal'" -SearchBase $ou -Properties objectSid).objectSid
    if ($null -eq $sid) {
        throw ('{0} introuvable dans {1}.' -f $Principal, $ou)
    }
    if ($PSCmdlet.ShouldProcess($Target, ('Accorder {0} à {1}' -f $Rights, $Principal))) {
        $path = 'AD:\' + $Target
        $acl = Get-Acl -Path $path
        $rule = New-Object -TypeName System.DirectoryServices.ActiveDirectoryAccessRule -ArgumentList $sid, $Rights, ([System.Security.AccessControl.AccessControlType]::Allow), $ObjectType, ([System.DirectoryServices.ActiveDirectorySecurityInheritance]::None)
        $acl.AddAccessRule($rule)
        Set-Acl -Path $path -AclObject $acl
    }
}

function New-ADSFLabGroup {
    <#
    .SYNOPSIS
        Crée un groupe global de sécurité dans l'OU de labo, s'il n'existe pas.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    if (-not (Get-ADGroup -Filter "SamAccountName -eq '$Name'" -ErrorAction SilentlyContinue) -and $PSCmdlet.ShouldProcess($Name, 'Créer le groupe de labo')) {
        New-ADGroup -Name $Name -SamAccountName $Name -GroupScope Global -GroupCategory Security -Path $ou
    }
}

$dcOu = [string]$adDomain.DomainControllersContainer
$adminSdHolder = 'CN=AdminSDHolder,CN=System,{0}' -f $adDomain.DistinguishedName
foreach ($name in @('lab-acl-wd', 'lab-dcsync', 'lab-acl-sdh', 'lab-deploy', 'lab-ops-user', 'lab-rbcd')) {
    $null = New-ADSFLabUser -Name $name
}
foreach ($name in @('lab-grp-gpo', 'lab-grp-helpdesk', 'lab-grp-ops')) {
    New-ADSFLabGroup -Name $name
}
Add-ADGroupMember -Identity 'lab-grp-ops' -Members 'lab-ops-user'
Add-ADSFLabAce -Target $adDomain.DistinguishedName -Principal 'lab-acl-wd' -Rights WriteDacl
Add-ADSFLabAce -Target $adDomain.DistinguishedName -Principal 'lab-dcsync' -Rights ExtendedRight -ObjectType $rightGuid.ReplicationChanges
Add-ADSFLabAce -Target $adDomain.DistinguishedName -Principal 'lab-dcsync' -Rights ExtendedRight -ObjectType $rightGuid.ReplicationChangesAll
Add-ADSFLabAce -Target $adminSdHolder -Principal 'lab-acl-sdh' -Rights GenericAll
Add-ADSFLabAce -Target $dcOu -Principal 'lab-grp-ops' -Rights WriteDacl
Add-ADSFLabAce -Target ((Get-ADGroup -Identity 'lab-grp-ops').DistinguishedName) -Principal 'lab-grp-helpdesk' -Rights WriteProperty -ObjectType $rightGuid.Member
Add-ADSFLabAce -Target ((Get-ADUser -Identity 'lab-ops-user').DistinguishedName) -Principal 'lab-deploy' -Rights ExtendedRight -ObjectType $rightGuid.ForceChangePassword
if (Get-Module -Name 'GroupPolicy') {
    $gpoDc = Get-GPO -Name 'ADSF-Labo-DC' -ErrorAction SilentlyContinue
    if ($null -eq $gpoDc) {
        $gpoDc = New-GPO -Name 'ADSF-Labo-DC' -Comment 'ADSecFramework - labo (GPO vide)'
        $null = New-GPLink -Guid $gpoDc.Id -Target $dcOu -LinkEnabled Yes
    }
    $null = Set-GPPermission -Guid $gpoDc.Id -TargetName 'lab-grp-gpo' -TargetType Group -PermissionLevel GpoEdit
}

# Identité hybride factice : comptes et serveur reconnus par la collecte tier0hints.
if (-not (Get-ADComputer -Filter "SamAccountName -eq 'LAB-SYNC`$'" -ErrorAction SilentlyContinue)) {
    New-ADComputer -Name 'LAB-SYNC' -SamAccountName 'LAB-SYNC' -Path $ou -Enabled $true -DNSHostName ('lab-sync.{0}' -f $adDomain.DNSRoot)
}
if (-not (Get-ADComputer -Filter "SamAccountName -eq 'AZUREADSSOACC`$'" -ErrorAction SilentlyContinue)) {
    New-ADComputer -Name 'AZUREADSSOACC' -SamAccountName 'AZUREADSSOACC' -Path $ou -Enabled $true -Description 'ADSecFramework - compte SSO factice (labo)'
}
$null = New-ADSFLabUser -Name 'MSOL_adsflab01' -Extra @{ Description = 'Account created by Microsoft Azure Active Directory Connect with installation identifier adsflab01 running on computer LAB-SYNC configured to synchronize to tenant adsflab.test. (ADSecFramework - labo, factice)' }
Add-ADSFLabAce -Target $adDomain.DistinguishedName -Principal 'MSOL_adsflab01' -Rights ExtendedRight -ObjectType $rightGuid.ReplicationChanges
Add-ADSFLabAce -Target $adDomain.DistinguishedName -Principal 'MSOL_adsflab01' -Rights ExtendedRight -ObjectType $rightGuid.ReplicationChangesAll
Add-ADSFLabAce -Target ((Get-ADComputer -Identity 'LAB-SYNC').DistinguishedName) -Principal 'lab-rbcd' -Rights WriteProperty -ObjectType $rightGuid.AllowedToAct
Write-Output ('Écarts de labo créés dans {0}. Lancez maintenant : Invoke-ADSFAudit -Client Labo' -f $ou)
