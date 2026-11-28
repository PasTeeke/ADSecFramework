function Get-ADSFExecutionHost {
    <#
    .SYNOPSIS
        Décrit la machine d'exécution et indique si c'est un hôte de confiance Tier 0.
    .DESCRIPTION
        Rapporte le nom de la machine, son système, la version de PowerShell, son appartenance
        au domaine et, si elle est jointe au domaine cible, son DN. La machine est un poste
        d'administration Tier 0 si son compte se trouve sous l'OU <Paw>,<Tier0> du domaine
        (noms d'OU de la convention de nommage). Un contrôleur de domaine du domaine cible est
        aussi un hôte de confiance Tier 0.
        Sans paramètre, utilise les informations de la session de mission ouverte.
    .PARAMETER DomainDns
        Nom DNS du domaine cible.
    .PARAMETER DomainDistinguishedName
        DN du domaine cible (DC=corp,DC=exemple,DC=fr).
    .PARAMETER Server
        Contrôleur de domaine à interroger.
    .PARAMETER NamingConvention
        Convention de nommage (Get-ADSFNamingConvention) ; par défaut, celle du profil de la session.
    .EXAMPLE
        Get-ADSFExecutionHost
    .OUTPUTS
        ADSF.ExecutionHost
    #>
    [CmdletBinding()]
    [OutputType('ADSF.ExecutionHost')]
    param(
        [string]$DomainDns,

        [string]$DomainDistinguishedName,

        [string]$Server,

        [psobject]$NamingConvention
    )

    $context = $script:ADSFContext
    if ([string]::IsNullOrEmpty($DomainDns) -and $null -ne $context) {
        $DomainDns = $context.Domain
    }
    if ([string]::IsNullOrEmpty($DomainDistinguishedName) -and $null -ne $context) {
        $DomainDistinguishedName = $context.DomainDistinguishedName
    }
    if ([string]::IsNullOrEmpty($Server) -and $null -ne $context) {
        $Server = $context.Server
    }
    if ($null -eq $NamingConvention) {
        $clientProfile = $null
        if ($null -ne $context) {
            $clientProfile = $context.Profile
        }
        $NamingConvention = Get-ADSFNamingConvention -ClientProfile $clientProfile
    }

    $onWindows = Test-ADSFWindowsPlatform
    $system = Get-ADSFComputerSystemInfo
    $computerName = [System.Environment]::MachineName

    $operatingSystem = [System.Environment]::OSVersion.VersionString
    $joined = $false
    $joinedDomain = $null
    $isDomainController = $false
    if ($null -ne $system) {
        $operatingSystem = '{0} ({1})' -f $system.OSCaption, $system.OSVersion
        $joined = $system.PartOfDomain
        if ($joined) {
            $joinedDomain = $system.Domain
        }
        $isDomainController = ($system.DomainRole -ge 4)
    }

    $isTargetDomain = $joined -and -not [string]::IsNullOrEmpty($DomainDns) -and
        [string]::Equals($joinedDomain, $DomainDns, [System.StringComparison]::OrdinalIgnoreCase)

    $distinguishedName = $null
    if ($isTargetDomain) {
        try {
            $distinguishedName = (Get-ADSFDirectoryComputer -Name $computerName -Server $Server).DistinguishedName
        }
        catch {
            Write-Verbose -Message $_.Exception.Message
        }
    }

    $isTier0Paw = $false
    if (-not [string]::IsNullOrEmpty($distinguishedName) -and -not [string]::IsNullOrEmpty($DomainDistinguishedName)) {
        $ouNames = $NamingConvention.OuNames
        $suffix = ',OU={0},OU={1},{2}' -f $ouNames['Paw'], $ouNames['Tier0'], $DomainDistinguishedName
        $isTier0Paw = $distinguishedName.EndsWith($suffix, [System.StringComparison]::OrdinalIgnoreCase)
    }

    return [pscustomobject]@{
        PSTypeName          = 'ADSF.ExecutionHost'
        ComputerName        = $computerName
        OperatingSystem     = $operatingSystem
        PSVersion           = $PSVersionTable.PSVersion.ToString()
        PSEdition           = [string]$PSVersionTable.PSEdition
        IsWindows           = $onWindows
        DomainJoined        = [bool]$joined
        JoinedDomain        = $joinedDomain
        IsTargetDomain      = [bool]$isTargetDomain
        DistinguishedName   = $distinguishedName
        IsDomainController  = [bool]($isTargetDomain -and $isDomainController)
        IsTier0Paw          = [bool]$isTier0Paw
        IsTrustedTier0Host  = [bool]($isTier0Paw -or ($isTargetDomain -and $isDomainController))
    }
}
