# Lecture des descripteurs de sécurité SDDL : propriétaire et ACE de la DACL, droits traduits en
# masque, alias SDDL traduits en SID. Fichier partagé : chargé par ADSF.Discovery, ADSF.Inventory
# (filtrage des permissions à la collecte) et ADSF.Rules (règles et graphe de contrôle).

$script:SddlRights = @{
    GA = 0x10000000; GR = 0x80000000L; GW = 0x40000000; GX = 0x20000000
    RC = 0x20000; SD = 0x10000; WD = 0x40000; WO = 0x80000
    RP = 0x10; WP = 0x20; CC = 0x1; DC = 0x2; LC = 0x4; SW = 0x8; LO = 0x80; DT = 0x40; CR = 0x100
    FA = 0x1F01FF; FR = 0x120089; FW = 0x120116; FX = 0x1200A0
    KA = 0xF003F; KR = 0x20019; KW = 0x20006; KX = 0x20019
}
function Resolve-ADSFSddlTrustee {
    <#
    .SYNOPSIS
        Traduit un alias SDDL (DA, EA, BA, SY...) en SID, à partir du SID du domaine et de celui de la racine de forêt.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$Trustee,

        [AllowEmptyString()]
        [string]$DomainSid,

        [AllowEmptyString()]
        [string]$ForestRootSid
    )

    if ($Trustee -match '^S-1-') {
        return $Trustee
    }
    if ([string]::IsNullOrEmpty($ForestRootSid)) {
        $ForestRootSid = $DomainSid
    }
    $fixed = @{
        AN = 'S-1-5-7'; AU = 'S-1-5-11'; BA = 'S-1-5-32-544'; BG = 'S-1-5-32-546'; BO = 'S-1-5-32-551'; BU = 'S-1-5-32-545'
        CO = 'S-1-3-0'; CG = 'S-1-3-1'; ED = 'S-1-5-9'; IU = 'S-1-5-4'; LS = 'S-1-5-19'; NS = 'S-1-5-20'; NU = 'S-1-5-2'
        PO = 'S-1-5-32-550'; PS = 'S-1-5-10'; PU = 'S-1-5-32-547'; RD = 'S-1-5-32-555'; RU = 'S-1-5-32-554'; SO = 'S-1-5-32-549'
        SU = 'S-1-5-6'; SY = 'S-1-5-18'; WD = 'S-1-1-0'; AO = 'S-1-5-32-548'; RE = 'S-1-5-32-552'
        RS = 'S-1-5-32-553'; OW = 'S-1-3-4'; WR = 'S-1-5-33'; CD = 'S-1-5-32-574'; RA = 'S-1-5-32-575'
        ES = 'S-1-5-32-576'; MS = 'S-1-5-32-577'; HA = 'S-1-5-32-578'; AA = 'S-1-5-32-579'; RM = 'S-1-5-32-580'
        ER = 'S-1-5-32-573'; LU = 'S-1-5-32-559'; MU = 'S-1-5-32-558'; NO = 'S-1-5-32-556'; IS = 'S-1-5-32-568'; CY = 'S-1-5-32-569'
    }
    if ($fixed.ContainsKey($Trustee)) {
        return $fixed[$Trustee]
    }
    $domainRids = @{ LA = 500; LG = 501; DA = 512; DU = 513; DG = 514; DC = 515; DD = 516; CA = 517; PA = 520; CN = 522; AP = 525; KA = 526 }
    if ($domainRids.ContainsKey($Trustee) -and -not [string]::IsNullOrEmpty($DomainSid)) {
        return ('{0}-{1}' -f $DomainSid, $domainRids[$Trustee])
    }
    $forestRids = @{ EA = 519; SA = 518; RO = 498; EK = 527 }
    if ($forestRids.ContainsKey($Trustee) -and -not [string]::IsNullOrEmpty($ForestRootSid)) {
        return ('{0}-{1}' -f $ForestRootSid, $forestRids[$Trustee])
    }
    return $Trustee
}

function ConvertFrom-ADSFSddlString {
    <#
    .SYNOPSIS
        Décompose une chaîne SDDL : propriétaire (SID) et ACE de la DACL (type, indicateurs, masque, objet, SID).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [AllowEmptyString()]
        [string]$Sddl,

        [AllowEmptyString()]
        [string]$DomainSid,

        [AllowEmptyString()]
        [string]$ForestRootSid
    )

    $owner = $null
    $aces = [System.Collections.Generic.List[object]]::new()
    if ([string]::IsNullOrEmpty($Sddl)) {
        return [pscustomobject]@{ Owner = $null; Aces = $aces.ToArray() }
    }
    $ownerMatch = [regex]::Match($Sddl, '^O:(?<owner>.+?)(?=G:|D:|S:|$)')
    if ($ownerMatch.Success) {
        $owner = Resolve-ADSFSddlTrustee -Trustee $ownerMatch.Groups['owner'].Value -DomainSid $DomainSid -ForestRootSid $ForestRootSid
    }
    $daclStart = $Sddl.IndexOf('D:')
    if ($daclStart -ge 0) {
        $dacl = $Sddl.Substring($daclStart + 2)
        $saclStart = $dacl.IndexOf('S:')
        if ($saclStart -ge 0) {
            $dacl = $dacl.Substring(0, $saclStart)
        }
        foreach ($match in [regex]::Matches($dacl, '\((?<ace>[^)]*)\)')) {
            $fields = $match.Groups['ace'].Value.Split(';')
            if ($fields.Count -lt 6) {
                continue
            }
            $aces.Add([pscustomobject]@{
                    Type          = $fields[0]
                    Flags         = $fields[1]
                    Mask          = ConvertTo-ADSFAccessMask -Rights $fields[2]
                    ObjectType    = $fields[3]
                    InheritedType = $fields[4]
                    Sid           = Resolve-ADSFSddlTrustee -Trustee $fields[5] -DomainSid $DomainSid -ForestRootSid $ForestRootSid
                })
        }
    }
    return [pscustomobject]@{ Owner = $owner; Aces = $aces.ToArray() }
}

function ConvertTo-ADSFAccessMask {
    <#
    .SYNOPSIS
        Masque d'accès d'un champ de droits SDDL : valeur hexadécimale ou suite de codes de deux lettres.
    #>
    [CmdletBinding()]
    [OutputType([long])]
    param(
        [AllowEmptyString()]
        [string]$Rights
    )

    if ($Rights -match '^0x[0-9a-fA-F]+$') {
        return [Convert]::ToInt64($Rights.Substring(2), 16)
    }
    $mask = [long]0
    for ($index = 0; $index + 1 -lt $Rights.Length; $index += 2) {
        $code = $Rights.Substring($index, 2).ToUpperInvariant()
        if ($script:SddlRights.ContainsKey($code)) {
            $mask = $mask -bor [long]$script:SddlRights[$code]
        }
    }
    return $mask
}
