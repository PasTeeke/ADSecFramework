# Fonctions utilitaires internes d'ADSF.Collect : conversion des valeurs de l'annuaire en
# valeurs JSON stables, identiques sous Windows PowerShell 5.1 et PowerShell 7.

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

function Get-ADSFFileSha256 {
    <#
    .SYNOPSIS
        Empreinte SHA-256 (hexadécimal minuscule) d'un fichier.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function New-ADSFSnapshotId {
    <#
    .SYNOPSIS
        Identifiant d'instantané : SNP-aaaaMMjj-HHmmss-xxxx (UTC, 4 caractères hexadécimaux aléatoires).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit une chaîne en mémoire.')]
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $stamp = [datetime]::UtcNow.ToString('yyyyMMdd-HHmmss', [System.Globalization.CultureInfo]::InvariantCulture)
    $random = [guid]::NewGuid().ToString('N').Substring(0, 4)
    return 'SNP-{0}-{1}' -f $stamp, $random
}

function Write-ADSFCollectJsonFile {
    <#
    .SYNOPSIS
        Écrit un objet en JSON indenté (UTF-8 sans BOM).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$InputObject
    )

    $json = ConvertTo-Json -InputObject $InputObject -Depth 8
    [System.IO.File]::WriteAllText($Path, $json, $script:Utf8NoBom)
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
        $sid = ConvertFrom-ADSFSidBytes -Value $value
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

function ConvertFrom-ADSFSidBytes {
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
        Construit un enregistrement d'instantané : Type, Id et données.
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
        [System.Collections.IDictionary]$Data
    )

    return [ordered]@{
        Type = $Type
        Id   = $Id
        Data = $Data
    }
}

function New-ADSFGpoLinkRecord {
    <#
    .SYNOPSIS
        Enregistrements GpoLink des liens de GPO d'un conteneur.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit des objets en mémoire.')]
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [string]$ContainerDistinguishedName,

        [Parameter(Mandatory)]
        [ValidateSet('Domain', 'OrganizationalUnit', 'Site')]
        [string]$ContainerType,

        [AllowNull()]
        [string]$GpLink
    )

    foreach ($link in ConvertFrom-ADSFGpLink -GpLink $GpLink) {
        New-ADSFSnapshotRecord -Type 'GpoLink' -Id ('{0}@{1}' -f $link.GpoGuid, $ContainerDistinguishedName) -Data ([ordered]@{
                ContainerDistinguishedName = $ContainerDistinguishedName
                ContainerType              = $ContainerType
                GpoGuid                    = $link.GpoGuid
                GpoDistinguishedName       = $link.GpoDistinguishedName
                Enabled                    = $link.Enabled
                Enforced                   = $link.Enforced
                LinkOrder                  = $link.LinkOrder
            })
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
    foreach ($rid in @(544, 548, 549, 550, 551, 552)) {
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

function Resolve-ADSFSnapshotManifestPath {
    <#
    .SYNOPSIS
        Chemin du manifeste d'instantané : dossier de session, snapshot.json ou snapshot.ndjson.
    .DESCRIPTION
        Sans chemin, prend le dossier de la session de mission ouverte. Renvoie $null si aucun
        chemin n'est donné ni aucune session ouverte.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string]$Path
    )

    if ([string]::IsNullOrEmpty($Path)) {
        $context = Get-ADSFContext -ErrorAction SilentlyContinue
        if ($null -eq $context -or [string]::IsNullOrEmpty([string]$context.OutputPath)) {
            return $null
        }
        $Path = [string]$context.OutputPath
    }
    $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    if (Test-Path -LiteralPath $fullPath -PathType Container) {
        return (Join-Path -Path $fullPath -ChildPath $script:ManifestFileName)
    }
    if ($fullPath.EndsWith('.ndjson', [System.StringComparison]::OrdinalIgnoreCase)) {
        return (Join-Path -Path (Split-Path -Path $fullPath -Parent) -ChildPath $script:ManifestFileName)
    }
    return $fullPath
}

function Read-ADSFSnapshotManifest {
    <#
    .SYNOPSIS
        Lit un manifeste d'instantané ; lève ADSF.COL.004 s'il manque, ADSF.COL.006 s'il est illisible.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        $record = New-ADSFErrorRecord -Code 'ADSF.COL.004' -MessageData @($Path) -TargetObject $Path
        $PSCmdlet.ThrowTerminatingError($record)
    }
    try {
        $manifest = Restore-ADSFSnapshotText -InputObject ([System.IO.File]::ReadAllText($Path, $script:Utf8NoBom) | ConvertFrom-Json -ErrorAction Stop)
        foreach ($required in @('FormatVersion', 'SnapshotId', 'DataFile', 'LineCount', 'Sha256', 'RecordCounts')) {
            if ($null -eq $manifest.PSObject.Properties[$required]) {
                throw ($required)
            }
        }
    }
    catch {
        $record = New-ADSFErrorRecord -Code 'ADSF.COL.006' -MessageData @($Path, $_.Exception.Message) -TargetObject $Path -Exception $_.Exception
        $PSCmdlet.ThrowTerminatingError($record)
    }
    return $manifest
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
