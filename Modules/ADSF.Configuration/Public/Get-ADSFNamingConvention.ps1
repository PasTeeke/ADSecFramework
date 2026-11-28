function Get-ADSFNamingConvention {
    <#
    .SYNOPSIS
        Renvoie les conventions de nommage effectives : valeurs par défaut, surchargées par le profil client.
    .DESCRIPTION
        Les conventions couvrent les groupes (T{Tier}-{Type}-{Name}), les comptes
        d'administration (t{Tier}-{Identifier}), les GPO (ADSF-{Target}-{Name}), les gMSA
        (g{Tier}{Service}, 15 caractères au plus) et les noms d'OU. Chaque clé de la section
        Naming du profil remplace la valeur par défaut ; les noms d'OU sont fusionnés un par un.
    .PARAMETER ClientProfile
        Profil client (Get-ADSFClientProfile). Sans profil, renvoie les valeurs par défaut.
    .EXAMPLE
        Get-ADSFNamingConvention -ClientProfile (Get-ADSFClientProfile -Client 'ClientA')
    .OUTPUTS
        ADSF.NamingConvention
    #>
    [CmdletBinding()]
    [OutputType('ADSF.NamingConvention')]
    param(
        [psobject]$ClientProfile
    )

    $defaults = Import-PowerShellDataFile -LiteralPath (Join-Path -Path $script:DataPath -ChildPath 'NamingConvention.Default.psd1')
    $override = $null
    if ($null -ne $ClientProfile -and $ClientProfile.Naming -is [System.Collections.IDictionary]) {
        $override = $ClientProfile.Naming
    }
    $effective = Merge-ADSFHashtable -Base $defaults -Override $override

    return [pscustomobject]@{
        PSTypeName          = 'ADSF.NamingConvention'
        GroupPattern        = [string]$effective['GroupPattern']
        AdminAccountPattern = [string]$effective['AdminAccountPattern']
        GpoPattern          = [string]$effective['GpoPattern']
        GmsaPattern         = [string]$effective['GmsaPattern']
        GmsaMaxLength       = [int]$effective['GmsaMaxLength']
        OuNames             = $effective['OuNames']
    }
}
