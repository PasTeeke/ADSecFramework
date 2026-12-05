#Requires -Version 5.1
<#
.SYNOPSIS
    Installe ADSecFramework sur le poste d'audit : une seule fois, après décompression du paquet.
.DESCRIPTION
    Copie le paquet, tel quel, dans un dossier de modules PowerShell, pour que les commandes
    (Invoke-ADSFAudit...) soient disponibles dans toute nouvelle console sans Import-Module.
    Débloque les fichiers copiés (marque « téléchargé depuis Internet ») et crée le dossier
    des profils clients %ProgramData%\ADSecFramework\Profiles s'il n'existe pas. Le fichier
    de paramètres %ProgramData%\ADSecFramework\ADSF.Settings.psd1 est facultatif : sans lui,
    les valeurs par défaut s'appliquent. Aucune autre modification du poste.
.PARAMETER Scope
    AllUsers (défaut, console élevée) : %ProgramFiles%\WindowsPowerShell\Modules.
    CurrentUser : Documents\WindowsPowerShell\Modules de l'utilisateur.
.PARAMETER Force
    Remplace une installation existante de la même version.
.EXAMPLE
    .\Install-ADSecFramework.ps1
.EXAMPLE
    .\Install-ADSecFramework.ps1 -Scope CurrentUser
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
param(
    [ValidateSet('AllUsers', 'CurrentUser')]
    [string]$Scope = 'AllUsers',

    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$manifestPath = Join-Path -Path $PSScriptRoot -ChildPath 'ADSecFramework.psd1'
if (-not (Test-Path -LiteralPath $manifestPath)) {
    throw ('Paquet incomplet : {0} introuvable. Lancez le script depuis le dossier décompressé du paquet.' -f $manifestPath)
}
$version = [string](Import-PowerShellDataFile -LiteralPath $manifestPath).ModuleVersion

if ($Scope -eq 'AllUsers') {
    $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object -TypeName System.Security.Principal.WindowsPrincipal -ArgumentList $identity
    # Groupe intégré des administrateurs, repéré par son SID (S-1-5-32-544).
    if (-not $principal.IsInRole((New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList 'S-1-5-32-544'))) {
        throw 'L''installation pour tous les utilisateurs demande une console PowerShell ouverte avec « Exécuter en tant qu''admin ». Sinon, ajoutez -Scope CurrentUser.'
    }
    $modulesRoot = Join-Path -Path $env:ProgramFiles -ChildPath 'WindowsPowerShell\Modules'
}
else {
    $modulesRoot = Join-Path -Path ([Environment]::GetFolderPath('MyDocuments')) -ChildPath 'WindowsPowerShell\Modules'
}
$destination = Join-Path -Path (Join-Path -Path $modulesRoot -ChildPath 'ADSecFramework') -ChildPath $version

if ((Test-Path -LiteralPath $destination) -and -not $Force) {
    throw ('ADSecFramework {0} est déjà installé dans {1}. Ajoutez -Force pour le remplacer.' -f $version, $destination)
}

if ($PSCmdlet.ShouldProcess($destination, ('Installer ADSecFramework {0}' -f $version))) {
    if (Test-Path -LiteralPath $destination) {
        Remove-Item -LiteralPath $destination -Recurse -Force
    }
    $null = New-Item -Path $destination -ItemType Directory -Force
    # Copie du paquet tel quel : le contrôle d'intégrité (catalogue ou ADSecFramework.sha256)
    # refuse un fichier manquant ou ajouté.
    foreach ($item in @(Get-ChildItem -LiteralPath $PSScriptRoot -Force)) {
        Copy-Item -LiteralPath $item.FullName -Destination $destination -Recurse -Force
    }
    Get-ChildItem -LiteralPath $destination -Recurse -File | Unblock-File

    $profiles = Join-Path -Path $env:ProgramData -ChildPath 'ADSecFramework\Profiles'
    if (-not (Test-Path -LiteralPath $profiles)) {
        $null = New-Item -Path $profiles -ItemType Directory -Force
    }

    Write-Output ('ADSecFramework {0} installé dans {1}.' -f $version, $destination)
    Write-Output 'Ouvrez une nouvelle console PowerShell, puis lancez l''audit avec une seule commande :'
    Write-Output '    Invoke-ADSFAudit -Client <NomDuClient>'
    Write-Output ('Le profil du client est lu dans {0} (créé par New-ADSFClientProfile).' -f $profiles)
}
