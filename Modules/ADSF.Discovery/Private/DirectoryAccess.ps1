# Accès à l'annuaire d'ADSF.Discovery, tous en lecture.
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

function Assert-ADSFDiscoveryDirectoryModule {
    <#
    .SYNOPSIS
        Vérifie que le module ActiveDirectory (RSAT) est disponible, sinon lève ADSF.CORE.001.
    #>
    [CmdletBinding()]
    param()

    $core = Get-ADSFCoreModule
    & $core { Assert-ADSFActiveDirectoryModule }
}

function Get-ADSFDiscoveryDirectoryParameter {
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

function Get-ADSFDiscoveryRootDse {
    <#
    .SYNOPSIS
        Lit l'objet RootDSE du contrôleur de domaine (contextes de nommage, niveaux fonctionnels).
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [string]$Server
    )

    $parameters = Get-ADSFDiscoveryDirectoryParameter -Server $Server
    return (Get-ADRootDSE @parameters)
}

function Get-ADSFDiscoveryForest {
    <#
    .SYNOPSIS
        Lit l'objet forêt (Get-ADForest).
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [string]$Server
    )

    $parameters = Get-ADSFDiscoveryDirectoryParameter -Server $Server
    return (Get-ADForest @parameters)
}

function Get-ADSFDiscoveryDomain {
    <#
    .SYNOPSIS
        Lit l'objet domaine (Get-ADDomain).
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [string]$Server
    )

    $parameters = Get-ADSFDiscoveryDirectoryParameter -Server $Server
    return (Get-ADDomain @parameters)
}

function Get-ADSFDiscoveryDomainController {
    <#
    .SYNOPSIS
        Liste les contrôleurs de domaine du domaine (Get-ADDomainController -Filter *).
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [string]$Server
    )

    $parameters = Get-ADSFDiscoveryDirectoryParameter -Server $Server
    return @(Get-ADDomainController -Filter '*' @parameters)
}

function Get-ADSFDiscoveryObject {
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

    $parameters = Get-ADSFDiscoveryDirectoryParameter -Server $Server
    return @(Get-ADObject -SearchBase $SearchBase -SearchScope $SearchScope -LDAPFilter $LDAPFilter -Properties $Properties -ResultPageSize 500 @parameters)
}
