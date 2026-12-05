#Requires -Version 5.1
#Requires -Modules ActiveDirectory
<#
.SYNOPSIS
    LABO UNIQUEMENT : retire les écarts créés par Set-ADSFLabFault.ps1.
.DESCRIPTION
    Mêmes garde-fous que Set-ADSFLabFault.ps1 (domaine confirmé, nom en .test). Supprime l'OU
    ADSF-Labo et tout son contenu, et les GPO ADSF-Labo-Vide et ADSF-Labo-Cpassword. Le compte
    lab-admin disparaît avec l'OU, donc de Domain Admins.
.PARAMETER Domain
    Nom DNS du domaine de labo, saisi en toutes lettres pour confirmer la cible.
.EXAMPLE
    .\Tests\Lab\Remove-ADSFLabFault.ps1 -Domain lab.adsf.test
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

$adDomain = Assert-ADSFLabDomain -Domain $Domain
$ou = 'OU=ADSF-Labo,{0}' -f $adDomain.DistinguishedName
if (-not $PSCmdlet.ShouldProcess($ou, 'Supprimer l''OU de labo, son contenu et les GPO de labo')) {
    return
}
if (Get-ADOrganizationalUnit -Filter "DistinguishedName -eq '$ou'" -ErrorAction SilentlyContinue) {
    Set-ADOrganizationalUnit -Identity $ou -ProtectedFromAccidentalDeletion $false
    Remove-ADOrganizationalUnit -Identity $ou -Recursive -Confirm:$false
}
if (Get-Module -ListAvailable -Name 'GroupPolicy') {
    Import-Module -Name 'GroupPolicy'
    foreach ($name in @('ADSF-Labo-Vide', 'ADSF-Labo-Cpassword')) {
        if (Get-GPO -Name $name -ErrorAction SilentlyContinue) {
            Remove-GPO -Name $name -Confirm:$false
        }
    }
}
Write-Output 'Écarts de labo retirés.'
