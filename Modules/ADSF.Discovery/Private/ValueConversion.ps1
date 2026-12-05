# Conversions partagées par ADSF.Discovery et ADSF.Inventory (ADSF.Inventory charge ce fichier
# depuis ADSF.Discovery) : valeurs de l'annuaire converties en valeurs JSON stables, identiques
# sous Windows PowerShell 5.1 et PowerShell 7, et tables de décodage des indicateurs.

# userAccountControl ([MS-ADTS] 2.2.16). Noms techniques, non traduits.
$script:UacFlags = [ordered]@{
    SCRIPT                         = 0x1
    ACCOUNTDISABLE                 = 0x2
    HOMEDIR_REQUIRED               = 0x8
    LOCKOUT                        = 0x10
    PASSWD_NOTREQD                 = 0x20
    PASSWD_CANT_CHANGE             = 0x40
    ENCRYPTED_TEXT_PWD_ALLOWED     = 0x80
    TEMP_DUPLICATE_ACCOUNT         = 0x100
    NORMAL_ACCOUNT                 = 0x200
    INTERDOMAIN_TRUST_ACCOUNT      = 0x800
    WORKSTATION_TRUST_ACCOUNT      = 0x1000
    SERVER_TRUST_ACCOUNT           = 0x2000
    DONT_EXPIRE_PASSWORD           = 0x10000
    MNS_LOGON_ACCOUNT              = 0x20000
    SMARTCARD_REQUIRED             = 0x40000
    TRUSTED_FOR_DELEGATION         = 0x80000
    NOT_DELEGATED                  = 0x100000
    USE_DES_KEY_ONLY               = 0x200000
    DONT_REQ_PREAUTH               = 0x400000
    PASSWORD_EXPIRED               = 0x800000
    TRUSTED_TO_AUTH_FOR_DELEGATION = 0x1000000
    PARTIAL_SECRETS_ACCOUNT        = 0x4000000
}

# msDS-SupportedEncryptionTypes ([MS-KILE] 2.2.7).
$script:EncryptionTypeFlags = [ordered]@{
    'DES-CBC-CRC'                = 0x1
    'DES-CBC-MD5'                = 0x2
    'RC4-HMAC'                   = 0x4
    'AES128-CTS-HMAC-SHA1-96'    = 0x8
    'AES256-CTS-HMAC-SHA1-96'    = 0x10
    'AES256-CTS-HMAC-SHA1-96-SK' = 0x20
}

# trustAttributes ([MS-ADTS] 6.1.6.7.9).
$script:TrustAttributeFlags = [ordered]@{
    NON_TRANSITIVE                           = 0x1
    UPLEVEL_ONLY                             = 0x2
    QUARANTINED_DOMAIN                       = 0x4
    FOREST_TRANSITIVE                        = 0x8
    CROSS_ORGANIZATION                       = 0x10
    WITHIN_FOREST                            = 0x20
    TREAT_AS_EXTERNAL                        = 0x40
    USES_RC4_ENCRYPTION                      = 0x80
    CROSS_ORGANIZATION_NO_TGT_DELEGATION     = 0x200
    PIM_TRUST                                = 0x400
    CROSS_ORGANIZATION_ENABLE_TGT_DELEGATION = 0x800
}
$script:TrustDirections = @{ 0 = 'Disabled'; 1 = 'Inbound'; 2 = 'Outbound'; 3 = 'Bidirectional' }
$script:TrustTypes = @{ 1 = 'Downlevel'; 2 = 'Uplevel'; 3 = 'Mit'; 4 = 'Dce' }
$script:GpoStatuses = @{ 0 = 'AllSettingsEnabled'; 1 = 'UserSettingsDisabled'; 2 = 'ComputerSettingsDisabled'; 3 = 'AllSettingsDisabled' }

function Get-ADSFSortedList {
    <#
    .SYNOPSIS
        Trie des chaînes par ordre ordinal (indépendant de la culture), pour des fichiers reproductibles.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [AllowNull()]
        [object[]]$InputObject
    )

    $items = [string[]]@($InputObject | Where-Object -FilterScript { $null -ne $_ } | ForEach-Object -Process { [string]$_ })
    [System.Array]::Sort($items, [System.StringComparer]::Ordinal)
    return $items
}

function Get-ADSFUtcTimestamp {
    <#
    .SYNOPSIS
        Horodatage UTC au format canonique d'ADSF : yyyy-MM-ddTHH:mm:ss.fffZ.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [datetime]$Date = [datetime]::UtcNow
    )

    return $Date.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ', [System.Globalization.CultureInfo]::InvariantCulture)
}

function Get-ADSFRawValue {
    <#
    .SYNOPSIS
        Valeur d'une propriété d'un objet de l'annuaire, $null si elle est absente.
    .DESCRIPTION
        Le mode strict interdit de lire une propriété absente : un attribut non renseigné
        n'est pas renvoyé par l'annuaire. La recherche ignore la casse.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [AllowNull()]
        [object]$InputObject,

        [Parameter(Mandatory)]
        [string]$Name
    )

    if ($null -eq $InputObject) {
        return $null
    }
    if ($InputObject -is [System.Collections.IDictionary]) {
        if ($InputObject.Contains($Name)) {
            return $InputObject[$Name]
        }
        return $null
    }
    $property = $InputObject.PSObject.Properties[$Name]
    if ($null -eq $property) {
        return $null
    }
    return $property.Value
}

function ConvertTo-ADSFSnapshotValue {
    <#
    .SYNOPSIS
        Convertit une valeur de l'annuaire en valeur JSON stable.
    .DESCRIPTION
        Dates en UTC au format canonique, GUID en texte, SID en notation S-1-..., descripteurs
        de sécurité en SDDL (propriétaire, groupe et DACL), tableaux d'octets en Base64,
        énumérations en texte, collections en tableaux. Une valeur inconnue devient son texte.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [AllowNull()]
        [object]$Value
    )

    if ($null -eq $Value) {
        return $null
    }
    if ($Value -is [string] -or $Value -is [bool]) {
        return $Value
    }
    if ($Value -is [int] -or $Value -is [long] -or $Value -is [double] -or $Value -is [decimal] -or
        $Value -is [int16] -or $Value -is [byte] -or $Value -is [uint16] -or $Value -is [uint32] -or $Value -is [uint64] -or $Value -is [single]) {
        return $Value
    }
    if ($Value -is [datetime]) {
        return Get-ADSFUtcTimestamp -Date $Value
    }
    if ($Value -is [guid]) {
        return $Value.ToString()
    }
    if ($Value -is [byte[]]) {
        return [System.Convert]::ToBase64String($Value)
    }
    if ($Value -is [enum]) {
        return $Value.ToString()
    }
    if ($Value.GetType().FullName -eq 'System.Security.Principal.SecurityIdentifier') {
        return [string]$Value.Value
    }
    if ($null -ne $Value.PSObject.Methods['GetSecurityDescriptorSddlForm']) {
        return ConvertTo-ADSFSddl -Value $Value
    }
    if ($Value -is [System.Collections.IDictionary]) {
        $table = [ordered]@{}
        foreach ($key in $Value.Keys) {
            $table[[string]$key] = ConvertTo-ADSFSnapshotValue -Value $Value[$key]
        }
        return $table
    }
    if ($Value -is [System.Collections.IEnumerable]) {
        $items = [System.Collections.Generic.List[object]]::new()
        foreach ($item in $Value) {
            $items.Add((ConvertTo-ADSFSnapshotValue -Value $item))
        }
        return , $items.ToArray()
    }
    return $Value.ToString()
}

function Get-ADSFRawList {
    <#
    .SYNOPSIS
        Valeurs d'un attribut multivalué, converties, toujours sous forme de tableau (vide si absent).
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [AllowNull()]
        [object]$InputObject,

        [Parameter(Mandatory)]
        [string]$Name
    )

    $raw = Get-ADSFRawValue -InputObject $InputObject -Name $Name
    $items = [System.Collections.Generic.List[object]]::new()
    if ($null -eq $raw) {
        return $items.ToArray()
    }
    if ($raw -is [string] -or $raw -is [byte[]] -or $raw -isnot [System.Collections.IEnumerable]) {
        $items.Add((ConvertTo-ADSFSnapshotValue -Value $raw))
        return $items.ToArray()
    }
    foreach ($item in $raw) {
        if ($null -ne $item) {
            $items.Add((ConvertTo-ADSFSnapshotValue -Value $item))
        }
    }
    return $items.ToArray()
}

function Get-ADSFRawScalar {
    <#
    .SYNOPSIS
        Valeur d'un attribut monovalué, convertie. Une collection à un élément est déballée.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [AllowNull()]
        [object]$InputObject,

        [Parameter(Mandatory)]
        [string]$Name
    )

    $raw = Get-ADSFRawValue -InputObject $InputObject -Name $Name
    if ($null -eq $raw) {
        return $null
    }
    if ($raw -isnot [string] -and $raw -isnot [byte[]] -and $raw -is [System.Collections.IEnumerable] -and
        $null -eq $raw.PSObject.Methods['GetSecurityDescriptorSddlForm'] -and $raw -isnot [System.Collections.IDictionary]) {
        $first = $null
        foreach ($item in $raw) {
            $first = $item
            break
        }
        return ConvertTo-ADSFSnapshotValue -Value $first
    }
    return ConvertTo-ADSFSnapshotValue -Value $raw
}

function Get-ADSFRawSidList {
    <#
    .SYNOPSIS
        SID d'un attribut multivalué (sIDHistory...), en notation S-1-..., toujours sous forme de tableau.
    .DESCRIPTION
        Chaque valeur est convertie depuis sa forme brute (SecurityIdentifier, octets ou texte)
        avant toute autre conversion : un SID binaire ne doit pas devenir du Base64.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [AllowNull()]
        [object]$InputObject,

        [Parameter(Mandatory)]
        [string]$Name
    )

    $raw = Get-ADSFRawValue -InputObject $InputObject -Name $Name
    $sids = [System.Collections.Generic.List[string]]::new()
    if ($null -eq $raw) {
        return $sids.ToArray()
    }
    $values = @($raw)
    if ($raw -is [byte[]] -or $raw -is [string]) {
        $values = @(, $raw)
    }
    foreach ($value in $values) {
        $sid = ConvertFrom-ADSFSidByteArray -Value $value
        if (-not [string]::IsNullOrEmpty($sid)) {
            $sids.Add($sid)
        }
    }
    return $sids.ToArray()
}

function ConvertTo-ADSFSddl {
    <#
    .SYNOPSIS
        Forme SDDL d'un descripteur de sécurité : propriétaire, groupe et DACL (sans SACL).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()]
        [object]$Value
    )

    if ($null -eq $Value) {
        return $null
    }
    if ($Value -is [string]) {
        return $Value
    }
    if ($null -ne $Value.PSObject.Methods['GetSecurityDescriptorSddlForm']) {
        return [string]$Value.GetSecurityDescriptorSddlForm('Owner, Group, Access')
    }
    return $Value.ToString()
}

function Get-ADSFSddlOwner {
    <#
    .SYNOPSIS
        SID ou alias SDDL du propriétaire (section O:) d'une chaîne SDDL.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()]
        [string]$Sddl
    )

    if ([string]::IsNullOrEmpty($Sddl)) {
        return $null
    }
    $match = [regex]::Match($Sddl, '^O:(?<owner>.+?)(?=G:|D:|S:|$)')
    if ($match.Success) {
        return $match.Groups['owner'].Value
    }
    return $null
}

function ConvertFrom-ADSFFileTime {
    <#
    .SYNOPSIS
        Convertit une date FILETIME de l'annuaire (lastLogonTimestamp, pwdLastSet...) en horodatage UTC.
    .DESCRIPTION
        0 (jamais) et 0x7FFFFFFFFFFFFFFF (n'expire jamais) donnent $null.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()]
        [object]$Value
    )

    if ($null -eq $Value) {
        return $null
    }
    if ($Value -is [datetime]) {
        return Get-ADSFUtcTimestamp -Date $Value
    }
    $ticks = [long]0
    if (-not [long]::TryParse([string]$Value, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$ticks)) {
        return $null
    }
    if ($ticks -le 0 -or $ticks -ge [long]::MaxValue) {
        return $null
    }
    return Get-ADSFUtcTimestamp -Date ([datetime]::FromFileTimeUtc($ticks))
}

function ConvertFrom-ADSFInterval {
    <#
    .SYNOPSIS
        Convertit une durée de l'annuaire (intervalle négatif en centaines de nanosecondes, ou TimeSpan) en minutes.
    .DESCRIPTION
        L'intervalle minimal (0x8000000000000000) signifie « jamais » ou « jusqu'au
        déverrouillage par un administrateur » : la fonction renvoie alors $null.
    #>
    [CmdletBinding()]
    [OutputType([double])]
    param(
        [AllowNull()]
        [object]$Value
    )

    if ($null -eq $Value) {
        return $null
    }
    if ($Value -is [timespan]) {
        if ($Value -eq [timespan]::MinValue -or $Value -eq [timespan]::MaxValue) {
            return $null
        }
        return [math]::Round([math]::Abs($Value.TotalMinutes), 2)
    }
    $ticks = [long]0
    if (-not [long]::TryParse([string]$Value, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$ticks)) {
        return $null
    }
    if ($ticks -eq [long]::MinValue) {
        return $null
    }
    return [math]::Round([math]::Abs($ticks) / 600000000.0, 2)
}

function ConvertFrom-ADSFSidByteArray {
    <#
    .SYNOPSIS
        Convertit un SID binaire en notation S-1-... (sans API propre à Windows).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()]
        [object]$Value
    )

    if ($null -eq $Value) {
        return $null
    }
    if ($Value -is [string]) {
        return $Value
    }
    if ($Value.GetType().FullName -eq 'System.Security.Principal.SecurityIdentifier') {
        return [string]$Value.Value
    }
    $bytes = [byte[]]$Value
    if ($bytes.Length -lt 8) {
        return $null
    }
    $count = [int]$bytes[1]
    if ($bytes.Length -lt (8 + 4 * $count)) {
        return $null
    }
    $authority = [long]0
    for ($index = 2; $index -lt 8; $index++) {
        $authority = ($authority * 256) + [long]$bytes[$index]
    }
    $parts = [System.Collections.Generic.List[string]]::new()
    $parts.Add('S')
    $parts.Add(([string][int]$bytes[0]))
    $parts.Add($authority.ToString([System.Globalization.CultureInfo]::InvariantCulture))
    for ($index = 0; $index -lt $count; $index++) {
        $parts.Add([System.BitConverter]::ToUInt32($bytes, 8 + 4 * $index).ToString([System.Globalization.CultureInfo]::InvariantCulture))
    }
    return ($parts.ToArray() -join '-')
}

function ConvertTo-ADSFFlagList {
    <#
    .SYNOPSIS
        Noms des indicateurs présents dans une valeur entière, d'après une table nom -> valeur.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [AllowNull()]
        [object]$Value,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Flags
    )

    $names = [System.Collections.Generic.List[string]]::new()
    if ($null -eq $Value) {
        return $names.ToArray()
    }
    $number = [long]$Value
    foreach ($name in $Flags.Keys) {
        $bit = [long]$Flags[$name]
        if (($number -band $bit) -eq $bit) {
            $names.Add([string]$name)
        }
    }
    return $names.ToArray()
}

function ConvertFrom-ADSFGpLink {
    <#
    .SYNOPSIS
        Décode l'attribut gPLink d'un conteneur (domaine, OU, site) en liens de GPO.
    .DESCRIPTION
        Chaque élément [LDAP://<DN de la GPO>;<options>] donne un lien. Options : bit 1 = lien
        désactivé, bit 2 = lien appliqué (enforced). LinkOrder suit la console GPMC : 1 est le
        lien de plus forte priorité, soit le dernier élément de l'attribut.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [AllowNull()]
        [string]$GpLink
    )

    $links = [System.Collections.Generic.List[object]]::new()
    if ([string]::IsNullOrEmpty($GpLink)) {
        return $links.ToArray()
    }
    $linkMatches = [regex]::Matches($GpLink, '\[LDAP://(?<dn>[^;\]]+);(?<options>\d+)\]', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    $total = $linkMatches.Count
    $index = 0
    foreach ($match in $linkMatches) {
        $dn = $match.Groups['dn'].Value
        $options = [int]$match.Groups['options'].Value
        $guidMatch = [regex]::Match($dn, '(?i)^cn=(?<guid>\{[0-9a-f-]{36}\})')
        $guid = $null
        if ($guidMatch.Success) {
            $guid = $guidMatch.Groups['guid'].Value.ToUpperInvariant()
        }
        $links.Add([pscustomobject]@{
                GpoDistinguishedName = $dn
                GpoGuid              = $guid
                Enabled              = (($options -band 1) -eq 0)
                Enforced             = (($options -band 2) -eq 2)
                LinkOrder            = $total - $index
            })
        $index++
    }
    return $links.ToArray()
}

function New-ADSFSnapshotRecord {
    <#
    .SYNOPSIS
        Construit un enregistrement de snapshot : Type, Id, forêt, domaine et données.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit un objet en mémoire.')]
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [string]$Type,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Id,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Forest,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Domain,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Data
    )

    return [ordered]@{
        Type   = $Type
        Id     = $Id
        Forest = $Forest
        Domain = $Domain
        Data   = $Data
    }
}

function Get-ADSFWellKnownSidMap {
    <#
    .SYNOPSIS
        Table SID -> clé des identités bien connues et privilégiées (D-512, F-519, B-544...).
    .DESCRIPTION
        D- : RID du domaine collecté ; F- : RID du domaine racine de la forêt ; B- : groupe
        intégré S-1-5-32-<RID>. Les noms d'affichage dépendent de la langue : seule la clé sert
        de critère.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [string]$DomainSid,

        [string]$ForestRootDomainSid
    )

    if ([string]::IsNullOrEmpty($ForestRootDomainSid)) {
        $ForestRootDomainSid = $DomainSid
    }
    $map = @{}
    foreach ($rid in @(500, 502, 512, 516, 517, 520, 521, 522, 525, 526)) {
        $map[('{0}-{1}' -f $DomainSid, $rid)] = 'D-{0}' -f $rid
    }
    foreach ($rid in @(498, 518, 519, 527)) {
        $map[('{0}-{1}' -f $ForestRootDomainSid, $rid)] = 'F-{0}' -f $rid
    }
    foreach ($rid in @(544, 548, 549, 550, 551, 552, 554)) {
        $map[('S-1-5-32-{0}' -f $rid)] = 'B-{0}' -f $rid
    }
    return $map
}

function Get-ADSFWellKnownKey {
    <#
    .SYNOPSIS
        Clé d'identité bien connue d'un SID (D-512...), $null sinon.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()]
        [string]$Sid,

        [Parameter(Mandatory)]
        [hashtable]$Map
    )

    if ([string]::IsNullOrEmpty($Sid) -or -not $Map.ContainsKey($Sid)) {
        return $null
    }
    return [string]$Map[$Sid]
}

function Restore-ADSFSnapshotText {
    <#
    .SYNOPSIS
        Remet en texte canonique les dates qu'une relecture JSON a converties en DateTime.
    .DESCRIPTION
        Sous PowerShell 7, ConvertFrom-Json convertit les chaînes au format ISO 8601 en
        DateTime ; Windows PowerShell 5.1 les laisse en texte. Les enregistrements relus
        portent donc toujours des horodatages texte yyyy-MM-ddTHH:mm:ss.fffZ, quelle que soit
        la version. L'objet est modifié sur place.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [AllowNull()]
        [object]$InputObject
    )

    if ($null -eq $InputObject) {
        return $null
    }
    if ($InputObject -is [datetime]) {
        return Get-ADSFUtcTimestamp -Date $InputObject
    }
    if ($InputObject -is [string] -or $InputObject.GetType().IsValueType) {
        return $InputObject
    }
    if ($InputObject -is [System.Array]) {
        for ($index = 0; $index -lt $InputObject.Length; $index++) {
            $InputObject[$index] = Restore-ADSFSnapshotText -InputObject $InputObject[$index]
        }
        return , $InputObject
    }
    if ($InputObject.GetType().FullName -eq 'System.Management.Automation.PSCustomObject') {
        foreach ($property in $InputObject.PSObject.Properties) {
            $value = $property.Value
            if ($value -is [System.Array]) {
                $null = Restore-ADSFSnapshotText -InputObject $value
            }
            else {
                $property.Value = Restore-ADSFSnapshotText -InputObject $value
            }
        }
    }
    return $InputObject
}
