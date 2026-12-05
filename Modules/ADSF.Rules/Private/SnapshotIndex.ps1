# Index d'un snapshot pour l'évaluation des règles : enregistrements par type, par DN et par
# SID, membres par groupe principal, date de référence. Les règles ne lisent que cet index.

function New-ADSFSnapshotIndex {
    <#
    .SYNOPSIS
        Construit l'index d'un snapshot (relu par Import-ADSFSnapshot, contrôle d'intégrité compris).
    .DESCRIPTION
        La date de référence est la fin de la collecte (CompletedAt du manifeste) : les âges
        calculés par les règles ne dépendent pas du moment où l'évaluation est lancée.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit un objet en mémoire.')]
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [switch]$SkipIntegrityCheck
    )

    $manifest = Import-ADSFSnapshot -Path $Path -Manifest -SkipIntegrityCheck:$SkipIntegrityCheck
    $records = @(Import-ADSFSnapshot -Path $Path -SkipIntegrityCheck)
    $completedAt = [datetime]::ParseExact([string]$manifest.CompletedAt, 'yyyy-MM-ddTHH:mm:ss.fffZ', [System.Globalization.CultureInfo]::InvariantCulture,
        [System.Globalization.DateTimeStyles]::AdjustToUniversal -bor [System.Globalization.DateTimeStyles]::AssumeUniversal)
    return (New-ADSFIndexFromRecord -Manifest $manifest -Record $records -ReferenceDate $completedAt -Path ([string]$manifest.ManifestPath))
}

function New-ADSFIndexFromRecord {
    <#
    .SYNOPSIS
        Construit l'index à partir d'un manifeste et d'enregistrements déjà chargés (utilisé aussi par les tests).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit un objet en mémoire.')]
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [object]$Manifest,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Record,

        [Parameter(Mandatory)]
        [datetime]$ReferenceDate,

        [AllowEmptyString()]
        [string]$Path
    )

    $index = @{
        Path             = $Path
        Manifest         = $Manifest
        SnapshotId       = [string]$Manifest.SnapshotId
        ReferenceDate    = $ReferenceDate.ToUniversalTime()
        Forest           = [string]$Manifest.Forest
        Domain           = [string]$Manifest.Domain
        DomainSid        = [string]$Manifest.DomainSid
        DomainDN         = $null
        Collections      = @{}
        ByType           = @{}
        ByDn             = @{}
        BySid            = @{}
        GroupByKey       = @{}
        PrimaryMembers   = @{}
        DomainRecord     = $null
        DomainController = @()
        AdditionalTier0  = @()
        Cache            = @{}
    }
    foreach ($entry in @($Manifest.Collections)) {
        $index.Collections[[string]$entry.Name] = @{ Status = [string]$entry.Status; Cause = [string]$entry.Cause }
    }
    foreach ($type in @('Forest', 'Domain', 'DomainController', 'Site', 'Trust', 'PasswordPolicy', 'OrganizationalUnit', 'User', 'Computer', 'ServiceAccount', 'Group', 'GroupPolicy', 'GpoLink', 'SysvolPolicy', 'Acl')) {
        $index.ByType[$type] = [System.Collections.Generic.List[object]]::new()
    }
    foreach ($item in $Record) {
        $type = [string]$item.Type
        if (-not $index.ByType.ContainsKey($type)) {
            $index.ByType[$type] = [System.Collections.Generic.List[object]]::new()
        }
        $index.ByType[$type].Add($item.Data)
        if (@('User', 'Computer', 'ServiceAccount', 'Group') -contains $type) {
            $entry = [pscustomobject]@{ Type = $type; Data = $item.Data }
            $dn = [string]$item.Data.DistinguishedName
            if (-not [string]::IsNullOrEmpty($dn)) {
                $index.ByDn[$dn.ToLowerInvariant()] = $entry
            }
            $sid = [string]$item.Data.Sid
            if (-not [string]::IsNullOrEmpty($sid)) {
                $index.BySid[$sid] = $entry
            }
            if ($type -eq 'Group' -and -not [string]::IsNullOrEmpty([string]$item.Data.WellKnown)) {
                $index.GroupByKey[[string]$item.Data.WellKnown] = $item.Data
            }
            if ($type -ne 'Group' -and $null -ne $item.Data.PrimaryGroupId) {
                $rid = [string]$item.Data.PrimaryGroupId
                if (-not $index.PrimaryMembers.ContainsKey($rid)) {
                    $index.PrimaryMembers[$rid] = [System.Collections.Generic.List[object]]::new()
                }
                $index.PrimaryMembers[$rid].Add($entry)
            }
        }
    }
    $domain = @($index.ByType['Domain'])
    if ($domain.Count -gt 0) {
        $index.DomainRecord = $domain[0]
        $index.DomainDN = [string]$domain[0].DistinguishedName
    }
    $index.DomainController = @($index.ByType['DomainController'])
    return $index
}

function Get-ADSFIndexRecord {
    <#
    .SYNOPSIS
        Données des enregistrements d'un type (User, Group, GroupPolicy...), tableau vide s'il n'y en a pas.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [string]$Type
    )

    if (-not $Index.ByType.ContainsKey($Type)) {
        return @()
    }
    return $Index.ByType[$Type].ToArray()
}

function Get-ADSFAgeDay {
    <#
    .SYNOPSIS
        Nombre de jours entre un horodatage du snapshot et la date de référence ; $null si l'horodatage est vide.
    #>
    [CmdletBinding()]
    [OutputType([double])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [AllowNull()]
        [object]$Timestamp
    )

    if ($null -eq $Timestamp -or [string]::IsNullOrEmpty([string]$Timestamp)) {
        return $null
    }
    $value = [datetime]::ParseExact([string]$Timestamp, 'yyyy-MM-ddTHH:mm:ss.fffZ', [System.Globalization.CultureInfo]::InvariantCulture,
        [System.Globalization.DateTimeStyles]::AdjustToUniversal -bor [System.Globalization.DateTimeStyles]::AssumeUniversal)
    return [math]::Floor(($Index.ReferenceDate - $value).TotalDays)
}

function Test-ADSFUacFlag {
    <#
    .SYNOPSIS
        Indique si un compte porte un indicateur userAccountControl (nom technique : DONT_REQ_PREAUTH...).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [object]$Account,

        [Parameter(Mandatory)]
        [string]$Flag
    )

    return (@($Account.UacFlags) -contains $Flag)
}

function Test-ADSFDomainController {
    <#
    .SYNOPSIS
        Indique si un compte ordinateur est un DC (indicateur SERVER_TRUST_ACCOUNT, ou RODC PARTIAL_SECRETS_ACCOUNT).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [object]$Account
    )

    return ((Test-ADSFUacFlag -Account $Account -Flag 'SERVER_TRUST_ACCOUNT') -or (Test-ADSFUacFlag -Account $Account -Flag 'PARTIAL_SECRETS_ACCOUNT'))
}

function New-ADSFRuleItem {
    <#
    .SYNOPSIS
        Objet en écart d'une règle : nom, DN, SID, objectGUID et détail lisible.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit un objet en mémoire.')]
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [AllowNull()]
        [object]$Object,

        [AllowEmptyString()]
        [string]$Name,

        [AllowEmptyString()]
        [string]$Detail
    )

    $item = [ordered]@{ Name = $null; DistinguishedName = $null; Sid = $null; ObjectGuid = $null; Detail = $null }
    if ($null -ne $Object) {
        foreach ($property in @('DistinguishedName', 'Sid', 'ObjectGuid')) {
            if ($null -ne $Object.PSObject.Properties[$property]) {
                $item[$property] = $Object.$property
            }
        }
        foreach ($property in @('SamAccountName', 'DisplayName', 'HostName', 'Name')) {
            if ($null -eq $item.Name -and $null -ne $Object.PSObject.Properties[$property] -and -not [string]::IsNullOrEmpty([string]$Object.$property)) {
                $item.Name = [string]$Object.$property
            }
        }
    }
    if (-not [string]::IsNullOrEmpty($Name)) {
        $item.Name = $Name
    }
    if (-not [string]::IsNullOrEmpty($Detail)) {
        $item.Detail = $Detail
    }
    return $item
}

function New-ADSFRuleNotApplicable {
    <#
    .SYNOPSIS
        Marqueur renvoyé par une fonction de détection quand la règle ne s'applique pas, avec sa cause.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit un objet en mémoire.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Cause
    )

    return [pscustomobject]@{ PSTypeName = 'ADSF.RuleNotApplicable'; Cause = $Cause }
}

function New-ADSFRuleNotEvaluated {
    <#
    .SYNOPSIS
        Marqueur renvoyé par une fonction de détection quand une donnée nécessaire manque, avec sa cause.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit un objet en mémoire.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Cause
    )

    return [pscustomobject]@{ PSTypeName = 'ADSF.RuleNotEvaluated'; Cause = $Cause }
}
