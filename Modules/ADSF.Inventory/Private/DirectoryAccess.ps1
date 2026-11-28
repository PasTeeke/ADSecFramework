# Accès à l'annuaire et au SYSVOL d'ADSF.Inventory, tous en lecture.
# Chaque appel au module ActiveDirectory passe par une de ces fonctions : les tests les
# remplacent par des simulations, et l'audit statique vérifie qu'aucune n'écrit.
# Les identifiants de la session restent dans ADSF.Core : ces fonctions les obtiennent en
# mémoire, au moment de l'appel, sans jamais les exposer ni les journaliser.

function Get-ADSFCoreModule {
    <#
    .SYNOPSIS
        Module ADSF.Core chargé, ou erreur s'il est absent.
    #>
    [CmdletBinding()]
    [OutputType([psmoduleinfo])]
    param()

    $core = Get-Module -Name 'ADSF.Core'
    if ($null -eq $core) {
        throw $script:Strings.CoreModuleMissing
    }
    return $core
}

function Get-ADSFInventoryDirectoryParameter {
    <#
    .SYNOPSIS
        Paramètres communs des appels AD de la session : -Server, -Credential, -ErrorAction Stop.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [string]$Server
    )

    $core = Get-ADSFCoreModule
    return (& $core { param($TargetServer) Get-ADSFDirectoryParameter -Server $TargetServer } $Server)
}

function Get-ADSFInventoryObject {
    <#
    .SYNOPSIS
        Recherche LDAP en lecture (Get-ADObject) avec une liste explicite d'attributs.
    .DESCRIPTION
        La liste d'attributs est obligatoire et ne peut pas contenir « * » : la collecte ne lit
        que ce dont elle a besoin. Les résultats sont paginés par 500.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory)]
        [string]$SearchBase,

        [Parameter(Mandatory)]
        [string]$LDAPFilter,

        [Parameter(Mandatory)]
        [ValidateScript({ $_ -notcontains '*' })]
        [string[]]$Properties,

        [ValidateSet('Base', 'OneLevel', 'Subtree')]
        [string]$SearchScope = 'Subtree',

        [string]$Server
    )

    $parameters = Get-ADSFInventoryDirectoryParameter -Server $Server
    return @(Get-ADObject -SearchBase $SearchBase -SearchScope $SearchScope -LDAPFilter $LDAPFilter -Properties $Properties -ResultPageSize 500 @parameters)
}

function Get-ADSFSysvolChildItem {
    <#
    .SYNOPSIS
        Liste en lecture les dossiers ou fichiers d'un chemin du SYSVOL.
    .DESCRIPTION
        L'accès au partage se fait avec l'identité du processus, pas avec -Credential : hors
        domaine, ouvrez la session PowerShell avec runas /netonly.
    #>
    [CmdletBinding()]
    [OutputType([System.IO.FileSystemInfo])]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [switch]$Directory,

        [switch]$Recurse
    )

    if ($Directory) {
        return @(Get-ChildItem -LiteralPath $Path -Directory -Force -ErrorAction Stop)
    }
    return @(Get-ChildItem -LiteralPath $Path -File -Force -Recurse:$Recurse -ErrorAction Stop)
}

function Read-ADSFSysvolFile {
    <#
    .SYNOPSIS
        Lit en octets un fichier du SYSVOL.
    #>
    [CmdletBinding()]
    [OutputType([byte[]])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    return , [System.IO.File]::ReadAllBytes($Path)
}

function Test-ADSFSysvolPath {
    <#
    .SYNOPSIS
        Indique si un chemin du SYSVOL existe.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    return [bool](Test-Path -LiteralPath $Path)
}
