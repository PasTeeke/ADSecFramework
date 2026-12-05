#Requires -Version 5.1
#Requires -Modules ActiveDirectory
<#
.SYNOPSIS
    LABO UNIQUEMENT : peuple un domaine de labo pour mesurer la durée de la collecte et du calcul des chemins de contrôle.
.DESCRIPTION
    Mêmes garde-fous que Set-ADSFLabFault.ps1 : le domaine courant doit être celui passé en
    -Domain et son nom DNS doit se terminer par .test. Tout est créé dans l'OU ADSF-Population,
    à la racine du domaine : sous-OU par site, comptes désactivés sans mot de passe connu,
    ordinateurs désactivés, groupes imbriqués au hasard et quelques délégations (ACE) entre
    groupes et sur les sous-OU. Aucune ACE n'est posée hors de l'OU : -Remove supprime tout.
    Le tirage est reproductible (-Seed). Comptez quelques minutes pour 5 000 comptes.
.PARAMETER Domain
    Nom DNS du domaine de labo, saisi en toutes lettres pour confirmer la cible.
.PARAMETER UserCount
    Nombre de comptes utilisateurs (défaut 5 000).
.PARAMETER GroupCount
    Nombre de groupes (défaut 500).
.PARAMETER ComputerCount
    Nombre d'ordinateurs (défaut 1 000).
.PARAMETER Seed
    Graine du tirage au hasard (défaut 42).
.PARAMETER Remove
    Supprime l'OU ADSF-Population et tout son contenu.
.EXAMPLE
    .\New-ADSFLabPopulation.ps1 -Domain lab.adsf.test
.EXAMPLE
    .\New-ADSFLabPopulation.ps1 -Domain lab.adsf.test -Remove
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)]
    [string]$Domain,

    [ValidateRange(1, 100000)]
    [int]$UserCount = 5000,

    [ValidateRange(1, 20000)]
    [int]$GroupCount = 500,

    [ValidateRange(0, 50000)]
    [int]$ComputerCount = 1000,

    [int]$Seed = 42,

    [switch]$Remove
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

$adDomain = Assert-ADSFLabDomain -Domain $Domain
$root = 'OU=ADSF-Population,{0}' -f $adDomain.DistinguishedName
$exists = $null -ne (Get-ADOrganizationalUnit -Filter "DistinguishedName -eq '$root'" -ErrorAction SilentlyContinue)

if ($Remove) {
    if ($exists -and $PSCmdlet.ShouldProcess($root, 'Supprimer l''OU de population et tout son contenu')) {
        Set-ADOrganizationalUnit -Identity $root -ProtectedFromAccidentalDeletion $false
        Remove-ADOrganizationalUnit -Identity $root -Recursive -Confirm:$false
        Write-Output ('{0} supprimée.' -f $root)
    }
    return
}
if ($exists) {
    throw ('{0} existe déjà : lancez d''abord ce script avec -Remove.' -f $root)
}
if (-not $PSCmdlet.ShouldProcess($root, ('Créer {0} comptes, {1} groupes et {2} ordinateurs de labo' -f $UserCount, $GroupCount, $ComputerCount))) {
    return
}

$random = New-Object -TypeName System.Random -ArgumentList $Seed
$watch = [System.Diagnostics.Stopwatch]::StartNew()
New-ADOrganizationalUnit -Name 'ADSF-Population' -Path $adDomain.DistinguishedName -Description 'ADSecFramework - population de labo (New-ADSFLabPopulation.ps1)' -ProtectedFromAccidentalDeletion $false
$sites = @('Paris', 'Lyon', 'Lille', 'Nantes', 'Bordeaux', 'Marseille', 'Rennes', 'Strasbourg')
$ous = @{}
foreach ($site in $sites) {
    New-ADOrganizationalUnit -Name $site -Path $root -ProtectedFromAccidentalDeletion $false
    $siteOu = 'OU={0},{1}' -f $site, $root
    foreach ($kind in @('Utilisateurs', 'Groupes', 'Postes')) {
        New-ADOrganizationalUnit -Name $kind -Path $siteOu -ProtectedFromAccidentalDeletion $false
    }
    $ous[$site] = $siteOu
}

# Comptes désactivés, créés sans mot de passe : ils ne peuvent pas ouvrir de session.
$users = New-Object -TypeName System.Collections.Generic.List[string]
for ($i = 1; $i -le $UserCount; $i++) {
    $site = $sites[$random.Next($sites.Count)]
    $name = 'pop-u{0:00000}' -f $i
    New-ADUser -Name $name -SamAccountName $name -Path ('OU=Utilisateurs,{0}' -f $ous[$site]) -Enabled $false
    $users.Add(('CN={0},OU=Utilisateurs,{1}' -f $name, $ous[$site]))
    if ($i % 500 -eq 0) { Write-Progress -Activity 'ADSF-Population' -Status ('{0} comptes' -f $i) -PercentComplete ([int](40 * $i / $UserCount)) }
}
$computers = New-Object -TypeName System.Collections.Generic.List[string]
for ($i = 1; $i -le $ComputerCount; $i++) {
    $site = $sites[$random.Next($sites.Count)]
    $name = 'POP-PC{0:00000}' -f $i
    New-ADComputer -Name $name -SamAccountName $name -Path ('OU=Postes,{0}' -f $ous[$site]) -Enabled $false
    $computers.Add(('CN={0},OU=Postes,{1}' -f $name, $ous[$site]))
    if ($i % 500 -eq 0) { Write-Progress -Activity 'ADSF-Population' -Status ('{0} ordinateurs' -f $i) -PercentComplete (40 + [int](20 * $i / [Math]::Max(1, $ComputerCount))) }
}
$groups = New-Object -TypeName System.Collections.Generic.List[string]
for ($i = 1; $i -le $GroupCount; $i++) {
    $site = $sites[$random.Next($sites.Count)]
    $name = 'pop-g{0:0000}' -f $i
    New-ADGroup -Name $name -SamAccountName $name -GroupScope Global -GroupCategory Security -Path ('OU=Groupes,{0}' -f $ous[$site])
    $groups.Add(('CN={0},OU=Groupes,{1}' -f $name, $ous[$site]))
}

# Membres : 5 à 40 comptes par groupe, et un groupe parent tiré parmi les suivants (pas de boucle).
for ($g = 0; $g -lt $groups.Count; $g++) {
    $members = New-Object -TypeName System.Collections.Generic.List[string]
    $count = $random.Next(5, 41)
    for ($m = 0; $m -lt $count; $m++) { $members.Add($users[$random.Next($users.Count)]) }
    if ($computers.Count -gt 0 -and $random.Next(4) -eq 0) { $members.Add($computers[$random.Next($computers.Count)]) }
    Add-ADGroupMember -Identity $groups[$g] -Members @($members | Select-Object -Unique)
    if ($g -lt $groups.Count - 1 -and $random.Next(3) -eq 0) {
        Add-ADGroupMember -Identity $groups[$random.Next($g + 1, $groups.Count)] -Members $groups[$g]
    }
    if ($g % 50 -eq 0) { Write-Progress -Activity 'ADSF-Population' -Status ('{0} groupes remplis' -f $g) -PercentComplete (60 + [int](30 * $g / $groups.Count)) }
}

# Délégations dans l'OU de population : GenericWrite d'un groupe sur un autre, réinitialisation
# des mots de passe sur une OU de comptes, ajout de membres sur une OU de groupes.
Import-Module -Name ActiveDirectory
$forceChangePassword = [guid]'00299570-246d-11d0-a768-00aa006e0529'
$memberAttribute = [guid]'bf9679c0-0de6-11d0-a285-00aa003049e2'
$userClass = [guid]'bf967aba-0de6-11d0-a285-00aa003049e2'
$groupClass = [guid]'bf967a9c-0de6-11d0-a285-00aa003049e2'
$sidOf = {
    param([string]$DistinguishedName)
    (Get-ADObject -Identity $DistinguishedName -Properties objectSid).objectSid
}
for ($i = 0; $i -lt [Math]::Max(1, [int]($groups.Count / 10)); $i++) {
    $from = $groups[$random.Next($groups.Count)]
    $to = $groups[$random.Next($groups.Count)]
    if ($from -eq $to) { continue }
    $acl = Get-Acl -Path ('AD:\' + $to)
    $acl.AddAccessRule((New-Object -TypeName System.DirectoryServices.ActiveDirectoryAccessRule -ArgumentList (& $sidOf $from), ([System.DirectoryServices.ActiveDirectoryRights]::GenericWrite), ([System.Security.AccessControl.AccessControlType]::Allow)))
    Set-Acl -Path ('AD:\' + $to) -AclObject $acl
}
foreach ($site in $sites) {
    $helpdesk = & $sidOf $groups[$random.Next($groups.Count)]
    $target = 'OU=Utilisateurs,{0}' -f $ous[$site]
    $acl = Get-Acl -Path ('AD:\' + $target)
    $acl.AddAccessRule((New-Object -TypeName System.DirectoryServices.ActiveDirectoryAccessRule -ArgumentList $helpdesk, ([System.DirectoryServices.ActiveDirectoryRights]::ExtendedRight), ([System.Security.AccessControl.AccessControlType]::Allow), $forceChangePassword, ([System.DirectoryServices.ActiveDirectorySecurityInheritance]::Descendents), $userClass))
    Set-Acl -Path ('AD:\' + $target) -AclObject $acl
    $managers = & $sidOf $groups[$random.Next($groups.Count)]
    $target = 'OU=Groupes,{0}' -f $ous[$site]
    $acl = Get-Acl -Path ('AD:\' + $target)
    $acl.AddAccessRule((New-Object -TypeName System.DirectoryServices.ActiveDirectoryAccessRule -ArgumentList $managers, ([System.DirectoryServices.ActiveDirectoryRights]::WriteProperty), ([System.Security.AccessControl.AccessControlType]::Allow), $memberAttribute, ([System.DirectoryServices.ActiveDirectorySecurityInheritance]::Descendents), $groupClass))
    Set-Acl -Path ('AD:\' + $target) -AclObject $acl
}
Write-Progress -Activity 'ADSF-Population' -Completed
Write-Output ('Population créée dans {0} en {1:0} s : {2} comptes, {3} groupes, {4} ordinateurs. Lancez maintenant : Measure-Command {{ Invoke-ADSFAudit -Client Labo }}' -f $root, $watch.Elapsed.TotalSeconds, $UserCount, $GroupCount, $ComputerCount)
