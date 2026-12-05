# Lecture des descripteurs de sécurité SDDL du snapshot : propriétaire et ACE de la DACL, droits
# traduits en masque, alias SDDL traduits en SID. Utilisé par les règles d'ACL (GPO-005, lot 3a).

$script:SddlRights = @{
    GA = 0x10000000; GR = 0x80000000L; GW = 0x40000000; GX = 0x20000000
    RC = 0x20000; SD = 0x10000; WD = 0x40000; WO = 0x80000
    RP = 0x10; WP = 0x20; CC = 0x1; DC = 0x2; LC = 0x4; SW = 0x8; LO = 0x80; DT = 0x40; CR = 0x100
    FA = 0x1F01FF; FR = 0x120089; FW = 0x120116; FX = 0x1200A0
    KA = 0xF003F; KR = 0x20019; KW = 0x20006; KX = 0x20019
}
# Droits qui permettent de modifier un objet de l'annuaire ou ses permissions.
$script:WriteRightMask = 0x10000000L -bor 0x40000000L -bor 0x40000L -bor 0x80000L
$script:WritePropertyMask = 0x20L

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
    }
    if ($fixed.ContainsKey($Trustee)) {
        return $fixed[$Trustee]
    }
    $domainRids = @{ LA = 500; LG = 501; DA = 512; DU = 513; DG = 514; DC = 515; DD = 516; CA = 517; PA = 520; RO = 498; RS = 553; CN = 522 }
    if ($domainRids.ContainsKey($Trustee) -and -not [string]::IsNullOrEmpty($DomainSid)) {
        return ('{0}-{1}' -f $DomainSid, $domainRids[$Trustee])
    }
    $forestRids = @{ EA = 519; SA = 518 }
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

function Get-ADSFWriteTrustee {
    <#
    .SYNOPSIS
        Identités qui peuvent modifier un objet : propriétaire, et ACE d'autorisation qui s'appliquent à l'objet avec un droit d'écriture.
    .DESCRIPTION
        Droits retenus : contrôle total (GA), écriture générique (GW), modification des
        permissions (WD), prise de propriété (WO), écriture de toutes les propriétés (WP sans
        GUID d'objet). Les ACE héritables seulement (IO) et les ACE de refus sont ignorées.
        Renvoie un objet par identité : SID et droits trouvés.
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

    $parsed = ConvertFrom-ADSFSddlString -Sddl $Sddl -DomainSid $DomainSid -ForestRootSid $ForestRootSid
    $found = [ordered]@{}
    if (-not [string]::IsNullOrEmpty($parsed.Owner)) {
        $found[$parsed.Owner] = [System.Collections.Generic.List[string]]::new()
        $found[$parsed.Owner].Add('propriétaire')
    }
    foreach ($ace in $parsed.Aces) {
        if (@('A', 'OA') -notcontains $ace.Type -or $ace.Flags -match 'IO') {
            continue
        }
        $rights = [System.Collections.Generic.List[string]]::new()
        if (($ace.Mask -band $script:WriteRightMask) -ne 0) {
            $rights.Add(('droits 0x{0:X}' -f ($ace.Mask -band $script:WriteRightMask)))
        }
        if (($ace.Mask -band $script:WritePropertyMask) -ne 0 -and [string]::IsNullOrEmpty($ace.ObjectType)) {
            $rights.Add('écriture de toutes les propriétés')
        }
        if ($rights.Count -eq 0) {
            continue
        }
        if (-not $found.Contains($ace.Sid)) {
            $found[$ace.Sid] = [System.Collections.Generic.List[string]]::new()
        }
        foreach ($right in $rights) {
            if (-not $found[$ace.Sid].Contains($right)) {
                $found[$ace.Sid].Add($right)
            }
        }
    }
    foreach ($sid in $found.Keys) {
        [pscustomobject]@{ Sid = [string]$sid; Rights = @($found[$sid]) }
    }
}
