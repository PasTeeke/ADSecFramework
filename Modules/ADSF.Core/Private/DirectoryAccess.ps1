# Accès à l'annuaire, tous en lecture.
# Chaque appel au module ActiveDirectory passe par une de ces fonctions : les tests les
# remplacent par des simulations, et l'audit statique vérifie qu'aucune n'écrit.

function Assert-ADSFActiveDirectoryModule {
    <#
    .SYNOPSIS
        Vérifie que le module ActiveDirectory (RSAT) est disponible, sinon lève ADSF.CORE.001.
    #>
    [CmdletBinding()]
    param()

    if (-not (Get-Command -Name 'Get-ADDomain' -ErrorAction SilentlyContinue)) {
        if (-not (Get-Module -ListAvailable -Name 'ActiveDirectory')) {
            $record = New-ADSFErrorRecord -Code 'ADSF.CORE.001' -MessageData @('ActiveDirectory')
            $PSCmdlet.ThrowTerminatingError($record)
        }
        Import-Module -Name 'ActiveDirectory' -ErrorAction Stop -Verbose:$false
    }
}

function Get-ADSFDirectoryParameter {
    <#
    .SYNOPSIS
        Paramètres communs des appels AD : -Server, -Credential de la session, -ErrorAction Stop.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [string]$Server
    )

    $parameters = @{ ErrorAction = 'Stop' }
    if (-not [string]::IsNullOrEmpty($Server)) {
        $parameters['Server'] = $Server
    }
    if ($null -ne $script:ADSFCredential) {
        $parameters['Credential'] = $script:ADSFCredential
    }
    return $parameters
}

function Find-ADSFDomainController {
    <#
    .SYNOPSIS
        Localise un contrôleur de domaine offrant le service ADWS pour un domaine donné.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$DomainName
    )

    Assert-ADSFActiveDirectoryModule
    $controller = Get-ADDomainController -Discover -DomainName $DomainName -Service 'ADWS' -ErrorAction Stop
    return [string](@($controller.HostName)[0])
}

function Get-ADSFDirectoryDomain {
    <#
    .SYNOPSIS
        Lit l'objet domaine et renvoie une vue normalisée (SID, PDC, niveau fonctionnel...).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string]$Server,

        [string]$Identity
    )

    Assert-ADSFActiveDirectoryModule
    $parameters = Get-ADSFDirectoryParameter -Server $Server
    if (-not [string]::IsNullOrEmpty($Identity)) {
        $parameters['Identity'] = $Identity
    }
    $domain = Get-ADDomain @parameters
    return [pscustomobject]@{
        DNSRoot           = [string]$domain.DNSRoot
        NetBIOSName       = [string]$domain.NetBIOSName
        DomainSid         = [string]$domain.DomainSID.Value
        PdcEmulator       = [string]$domain.PDCEmulator
        DomainMode        = [string]$domain.DomainMode
        Forest            = [string]$domain.Forest
        DistinguishedName = [string]$domain.DistinguishedName
    }
}

function Get-ADSFDirectoryForest {
    <#
    .SYNOPSIS
        Lit l'objet forêt et renvoie une vue normalisée (domaine racine, niveau fonctionnel).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string]$Server
    )

    Assert-ADSFActiveDirectoryModule
    $parameters = Get-ADSFDirectoryParameter -Server $Server
    $forest = Get-ADForest @parameters
    return [pscustomobject]@{
        Name       = [string]$forest.Name
        RootDomain = [string]$forest.RootDomain
        ForestMode = [string]$forest.ForestMode
    }
}

function Get-ADSFDirectoryAccount {
    <#
    .SYNOPSIS
        Lit un compte utilisateur et ses groupes effectifs (SID).
    .DESCRIPTION
        Les groupes viennent de l'attribut construit tokenGroups ; s'il est illisible, de la
        recherche récursive des appartenances (LDAP_MATCHING_RULE_IN_CHAIN). Le groupe
        principal est ajouté à partir de primaryGroupID.
        tokenGroups n'est renvoyé que par une lecture de base d'un objet : il est lu à part, sur
        le DN du compte, et jamais dans la recherche par nom (refusée par l'annuaire).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,

        [string]$Server,

        [string]$DomainSid
    )

    Assert-ADSFActiveDirectoryModule
    $parameters = Get-ADSFDirectoryParameter -Server $Server
    $properties = @('objectSid', 'primaryGroupID', 'userPrincipalName', 'sAMAccountName', 'distinguishedName')

    if ($Identity.Contains('@')) {
        $escaped = $Identity.Replace("'", "''")
        $user = Get-ADUser -Filter ("userPrincipalName -eq '{0}'" -f $escaped) -Properties $properties @parameters | Select-Object -First 1
    }
    else {
        $samAccountName = @($Identity -split '\\')[-1]
        $user = Get-ADUser -Identity $samAccountName -Properties $properties @parameters
    }
    if ($null -eq $user) {
        return $null
    }

    $groupSids = [System.Collections.Generic.List[string]]::new()
    $source = 'tokenGroups'
    try {
        $token = Get-ADObject -SearchBase ([string]$user.DistinguishedName) -SearchScope Base -LDAPFilter '(objectClass=*)' -Properties 'tokenGroups' @parameters |
            Select-Object -First 1
        foreach ($sid in @($token.tokenGroups)) {
            if ($null -ne $sid) {
                $groupSids.Add([string]$sid.Value)
            }
        }
    }
    catch {
        Write-Verbose -Message $_.Exception.Message
        $groupSids.Clear()
    }
    if ($groupSids.Count -eq 0) {
        $source = 'memberChain'
        $filter = '(member:1.2.840.113556.1.4.1941:={0})' -f (ConvertTo-ADSFLdapFilterValue -Value ([string]$user.DistinguishedName))
        foreach ($group in @(Get-ADGroup -LDAPFilter $filter @parameters)) {
            $groupSids.Add([string]$group.SID.Value)
        }
    }
    if (-not [string]::IsNullOrEmpty($DomainSid) -and $null -ne $user.primaryGroupID) {
        $groupSids.Add(('{0}-{1}' -f $DomainSid, $user.primaryGroupID))
    }

    return [pscustomobject]@{
        SamAccountName    = [string]$user.SamAccountName
        UserPrincipalName = [string]$user.UserPrincipalName
        DistinguishedName = [string]$user.DistinguishedName
        Sid               = [string]$user.SID.Value
        GroupSids         = @($groupSids | Select-Object -Unique)
        GroupSource       = $source
    }
}

function Find-ADSFDirectoryObjectBySid {
    <#
    .SYNOPSIS
        Recherche un objet de l'annuaire par son SID (groupes intégrés compris, CN=Builtin).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^S-1-[0-9]+(-[0-9]+)+$')]
        [string]$Sid,

        [string]$Server
    )

    Assert-ADSFActiveDirectoryModule
    $parameters = Get-ADSFDirectoryParameter -Server $Server
    $found = Get-ADObject -LDAPFilter ('(objectSid={0})' -f $Sid) -Properties 'sAMAccountName', 'name', 'objectClass' @parameters | Select-Object -First 1
    if ($null -eq $found) {
        return $null
    }
    return [pscustomobject]@{
        Sid               = $Sid
        SamAccountName    = [string]$found.sAMAccountName
        Name              = [string]$found.Name
        DistinguishedName = [string]$found.DistinguishedName
        ObjectClass       = [string]$found.ObjectClass
    }
}

function Get-ADSFDirectoryComputer {
    <#
    .SYNOPSIS
        Lit un compte ordinateur (DN et nom DNS).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [string]$Server
    )

    Assert-ADSFActiveDirectoryModule
    $parameters = Get-ADSFDirectoryParameter -Server $Server
    $computer = Get-ADComputer -Identity $Name @parameters
    return [pscustomobject]@{
        DistinguishedName = [string]$computer.DistinguishedName
        DNSHostName       = [string]$computer.DNSHostName
    }
}

function Get-ADSFComputerSystemInfo {
    <#
    .SYNOPSIS
        Informations CIM sur la machine locale : appartenance au domaine, rôle, système.
        Renvoie $null hors Windows ou si CIM est indisponible.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    if (-not (Test-ADSFWindowsPlatform)) {
        return $null
    }
    try {
        $system = Get-CimInstance -ClassName 'Win32_ComputerSystem' -ErrorAction Stop -Verbose:$false
        $os = Get-CimInstance -ClassName 'Win32_OperatingSystem' -ErrorAction Stop -Verbose:$false
        return [pscustomobject]@{
            PartOfDomain = [bool]$system.PartOfDomain
            Domain       = [string]$system.Domain
            DomainRole   = [int]$system.DomainRole
            OSCaption    = [string]$os.Caption
            OSVersion    = [string]$os.Version
        }
    }
    catch {
        Write-Verbose -Message $_.Exception.Message
        return $null
    }
}
