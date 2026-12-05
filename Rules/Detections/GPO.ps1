# Détections de la catégorie GPO : stratégies de groupe, liens et SYSVOL.

function Get-ADSFGpoName {
    <#
    .SYNOPSIS
        Nom d'affichage d'une GPO d'après son GUID ({...}), le GUID lui-même si la GPO est absente.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [string]$Guid
    )

    if (-not $Index.Cache.ContainsKey('gpoByGuid')) {
        $map = @{}
        foreach ($gpo in @(Get-ADSFIndexRecord -Index $Index -Type 'GroupPolicy')) {
            $map[([string]$gpo.Guid).ToUpperInvariant()] = $gpo
        }
        $Index.Cache['gpoByGuid'] = $map
    }
    $key = $Guid.ToUpperInvariant()
    if ($Index.Cache['gpoByGuid'].ContainsKey($key) -and -not [string]::IsNullOrEmpty([string]$Index.Cache['gpoByGuid'][$key].DisplayName)) {
        return ('{0} {1}' -f $Index.Cache['gpoByGuid'][$key].DisplayName, $Guid)
    }
    return $Guid
}

function Test-ADSFGpoCpassword {
    <#
    .SYNOPSIS
        ADSF-GPO-001 : fichiers de préférences de GPO contenant un attribut cpassword.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Parameters', Justification = 'Signature commune des fonctions de détection.')]
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Parameters
    )

    foreach ($policy in @(Get-ADSFIndexRecord -Index $Index -Type 'SysvolPolicy')) {
        $files = @($policy.Preferences | Where-Object -FilterScript { $_.HasCpassword -eq $true } | ForEach-Object -Process { [string]$_.File })
        if ($files.Count -gt 0) {
            $item = New-ADSFRuleItem -Name (Get-ADSFGpoName -Index $Index -Guid ([string]$policy.Guid)) -Detail ('cpassword dans : {0}.' -f ($files -join ', '))
            $item.DistinguishedName = [string]$policy.Path
            $item
        }
    }
}

function Test-ADSFGpoUnlinked {
    <#
    .SYNOPSIS
        ADSF-GPO-002 : GPO sans aucun lien.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Parameters', Justification = 'Signature commune des fonctions de détection.')]
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Parameters
    )

    $linked = @{}
    foreach ($link in @(Get-ADSFIndexRecord -Index $Index -Type 'GpoLink')) {
        $linked[([string]$link.GpoGuid).ToUpperInvariant()] = $true
    }
    foreach ($gpo in @(Get-ADSFIndexRecord -Index $Index -Type 'GroupPolicy')) {
        if (-not $linked.ContainsKey(([string]$gpo.Guid).ToUpperInvariant())) {
            New-ADSFRuleItem -Object $gpo -Detail 'Aucun lien vers un site, le domaine ou une OU.'
        }
    }
}

function Test-ADSFGpoEmpty {
    <#
    .SYNOPSIS
        ADSF-GPO-003 : GPO sans extension et aux versions à 0.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Parameters', Justification = 'Signature commune des fonctions de détection.')]
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Parameters
    )

    foreach ($gpo in @(Get-ADSFIndexRecord -Index $Index -Type 'GroupPolicy')) {
        if ([string]::IsNullOrEmpty([string]$gpo.MachineExtensionNames) -and [string]::IsNullOrEmpty([string]$gpo.UserExtensionNames) -and
            [int]$gpo.UserVersion -eq 0 -and [int]$gpo.ComputerVersion -eq 0) {
            New-ADSFRuleItem -Object $gpo -Detail 'Aucune extension, versions utilisateur et ordinateur à 0.'
        }
    }
}

function Test-ADSFGpoSysvolMismatch {
    <#
    .SYNOPSIS
        ADSF-GPO-004 : versions différentes entre annuaire et SYSVOL, dossier absent ou orphelin.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Parameters', Justification = 'Signature commune des fonctions de détection.')]
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Parameters
    )

    $sysvol = @{}
    foreach ($policy in @(Get-ADSFIndexRecord -Index $Index -Type 'SysvolPolicy')) {
        $sysvol[([string]$policy.Guid).ToUpperInvariant()] = $policy
    }
    $known = @{}
    foreach ($gpo in @(Get-ADSFIndexRecord -Index $Index -Type 'GroupPolicy')) {
        $key = ([string]$gpo.Guid).ToUpperInvariant()
        $known[$key] = $true
        if (-not $sysvol.ContainsKey($key) -or $sysvol[$key].FolderExists -ne $true) {
            New-ADSFRuleItem -Object $gpo -Detail 'Dossier SYSVOL absent.'
            continue
        }
        $policy = $sysvol[$key]
        if ($null -ne $policy.UserVersion -and $null -ne $policy.ComputerVersion -and
            ([int]$policy.UserVersion -ne [int]$gpo.UserVersion -or [int]$policy.ComputerVersion -ne [int]$gpo.ComputerVersion)) {
            New-ADSFRuleItem -Object $gpo -Detail ('Versions annuaire {0}/{1}, SYSVOL {2}/{3} (utilisateur/ordinateur).' -f $gpo.UserVersion, $gpo.ComputerVersion, $policy.UserVersion, $policy.ComputerVersion)
        }
    }
    foreach ($key in @(Get-ADSFSortedList -InputObject @($sysvol.Keys))) {
        if (-not $known.ContainsKey($key) -and $sysvol[$key].HasGroupPolicyContainer -ne $true) {
            $item = New-ADSFRuleItem -Name ([string]$sysvol[$key].Guid) -Detail 'Dossier SYSVOL sans objet GPO dans l''annuaire (orphelin).'
            $item.DistinguishedName = [string]$sysvol[$key].Path
            $item
        }
    }
}

function Test-ADSFGpoWriteNonTier0 {
    <#
    .SYNOPSIS
        ADSF-GPO-005 : identités hors Tier 0 pouvant modifier une GPO liée au domaine ou à l'OU des DC.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Parameters', Justification = 'Signature commune des fonctions de détection.')]
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Parameters
    )

    if ($null -eq $Index.DomainRecord) {
        return (New-ADSFRuleNotEvaluated -Cause 'Enregistrement du domaine absent du snapshot.')
    }
    $targets = @{}
    foreach ($container in @([string]$Index.DomainDN, [string]$Index.DomainRecord.DomainControllersContainer)) {
        if (-not [string]::IsNullOrEmpty($container)) {
            $targets[$container.ToLowerInvariant()] = $true
        }
    }
    $guids = @{}
    foreach ($link in @(Get-ADSFIndexRecord -Index $Index -Type 'GpoLink')) {
        if ($link.Enabled -eq $true -and $targets.ContainsKey(([string]$link.ContainerDistinguishedName).ToLowerInvariant())) {
            $guids[([string]$link.GpoGuid).ToUpperInvariant()] = [string]$link.ContainerDistinguishedName
        }
    }
    $acls = @{}
    foreach ($acl in @(Get-ADSFIndexRecord -Index $Index -Type 'Acl')) {
        if ([string]$acl.Reason -eq 'GroupPolicy') {
            $acls[([string]$acl.DistinguishedName).ToLowerInvariant()] = $acl
        }
    }
    $trusted = @{}
    foreach ($sid in @((Get-ADSFTier0Sid -Index $Index).Keys)) {
        $trusted[$sid] = $true
    }
    foreach ($entry in @((Get-ADSFPrivilegedAccount -Index $Index).Values)) {
        $trusted[[string]$entry.Entry.Data.Sid] = $true
    }
    foreach ($dn in @((Get-ADSFNestedPrivilegedGroup -Index $Index).Keys)) {
        $trusted[[string]$Index.ByDn[$dn].Data.Sid] = $true
    }
    # Propriétaire créateur et SELF : pseudo-identités sans portée réelle sur un objet GPO.
    $ignored = @('S-1-3-0', 'S-1-5-10')
    foreach ($gpo in @(Get-ADSFIndexRecord -Index $Index -Type 'GroupPolicy')) {
        $key = ([string]$gpo.Guid).ToUpperInvariant()
        if (-not $guids.ContainsKey($key)) {
            continue
        }
        $acl = $acls[([string]$gpo.DistinguishedName).ToLowerInvariant()]
        if ($null -eq $acl) {
            New-ADSFRuleItem -Object $gpo -Detail 'ACL de la GPO absente du snapshot : droits non vérifiés.'
            continue
        }
        foreach ($trustee in @(Get-ADSFWriteTrustee -Sddl ([string]$acl.Sddl) -DomainSid $Index.DomainSid)) {
            if ($trusted.ContainsKey($trustee.Sid) -or $ignored -contains $trustee.Sid) {
                continue
            }
            $label = $trustee.Sid
            if ($Index.BySid.ContainsKey($trustee.Sid)) {
                $label = '{0} ({1})' -f $Index.BySid[$trustee.Sid].Data.SamAccountName, $trustee.Sid
            }
            $item = New-ADSFRuleItem -Object $gpo -Detail ('{0} : {1} ; GPO liée à {2}.' -f $label, (@($trustee.Rights) -join ', '), $guids[$key])
            $item.Name = '{0} / {1}' -f $gpo.DisplayName, $label
            $item
        }
    }
}

function Test-ADSFGpoConflict {
    <#
    .SYNOPSIS
        ADSF-GPO-006 : même clé de GptTmpl.inf avec des valeurs différentes entre GPO liées au même conteneur.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Parameters', Justification = 'Signature commune des fonctions de détection.')]
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Parameters
    )

    $templates = @{}
    foreach ($policy in @(Get-ADSFIndexRecord -Index $Index -Type 'SysvolPolicy')) {
        if ($null -ne $policy.SecurityTemplate) {
            $templates[([string]$policy.Guid).ToUpperInvariant()] = $policy.SecurityTemplate
        }
    }
    $containers = [ordered]@{}
    foreach ($link in @(Get-ADSFIndexRecord -Index $Index -Type 'GpoLink' | Sort-Object -Property ContainerDistinguishedName, LinkOrder)) {
        if ($link.Enabled -ne $true) {
            continue
        }
        $container = [string]$link.ContainerDistinguishedName
        if (-not $containers.Contains($container)) {
            $containers[$container] = [System.Collections.Generic.List[string]]::new()
        }
        $containers[$container].Add(([string]$link.GpoGuid).ToUpperInvariant())
    }
    foreach ($container in $containers.Keys) {
        $values = [ordered]@{}
        foreach ($guid in $containers[$container]) {
            if (-not $templates.ContainsKey($guid)) {
                continue
            }
            foreach ($section in @($templates[$guid].PSObject.Properties)) {
                if ($null -eq $section.Value) {
                    continue
                }
                foreach ($setting in @($section.Value.PSObject.Properties)) {
                    $name = '[{0}] {1}' -f $section.Name, $setting.Name
                    if (-not $values.Contains($name)) {
                        $values[$name] = [ordered]@{}
                    }
                    $value = [string]$setting.Value
                    if (-not $values[$name].Contains($value)) {
                        $values[$name][$value] = [System.Collections.Generic.List[string]]::new()
                    }
                    $values[$name][$value].Add((Get-ADSFGpoName -Index $Index -Guid $guid))
                }
            }
        }
        foreach ($name in $values.Keys) {
            if ($values[$name].Count -lt 2) {
                continue
            }
            $parts = @($values[$name].Keys | ForEach-Object -Process { '{0} = {1}' -f (@($values[$name][$_]) -join ' + '), $_ })
            $item = New-ADSFRuleItem -Name ('{0} {1}' -f $container, $name) -Detail ('Valeurs différentes : {0}.' -f ($parts -join ' ; '))
            $item.DistinguishedName = $container
            $item
        }
    }
}
