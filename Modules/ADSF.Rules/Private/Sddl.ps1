# Droits d'écriture lus dans les SDDL du snapshot (GPO-005). Le décodage SDDL est partagé :
# Modules/ADSF.Discovery/Private/SddlConversion.ps1.

# Droits qui permettent de modifier un objet de l'annuaire ou ses permissions.
$script:WriteRightMask = 0x10000000L -bor 0x40000000L -bor 0x40000L -bor 0x80000L
$script:WritePropertyMask = 0x20L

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
