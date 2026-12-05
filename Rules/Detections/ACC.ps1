# Détections de la catégorie ACC : comptes, mots de passe et politiques.

function Test-ADSFAccInactive {
    <#
    .SYNOPSIS
        ADSF-ACC-001 : comptes utilisateurs et ordinateurs activés sans connexion depuis InactiveDays jours.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Parameters
    )

    $maximum = [int]$Parameters['InactiveDays']
    foreach ($type in @('User', 'Computer')) {
        foreach ($account in @(Get-ADSFIndexRecord -Index $Index -Type $type)) {
            if ($account.Enabled -ne $true) {
                continue
            }
            $age = Get-ADSFAgeDay -Index $Index -Timestamp $account.LastLogonTimestamp
            if ($null -ne $age) {
                if ($age -gt $maximum) {
                    New-ADSFRuleItem -Object $account -Detail ('Dernière connexion il y a {0} jours, seuil {1}.' -f $age, $maximum)
                }
                continue
            }
            $created = Get-ADSFAgeDay -Index $Index -Timestamp $account.WhenCreated
            if ($null -ne $created -and $created -gt $maximum) {
                New-ADSFRuleItem -Object $account -Detail ('Aucune connexion enregistrée, compte créé il y a {0} jours.' -f $created)
            }
        }
    }
}

function Test-ADSFAccPasswordNoExpiry {
    <#
    .SYNOPSIS
        ADSF-ACC-002 : comptes utilisateurs activés avec DONT_EXPIRE_PASSWORD.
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

    foreach ($user in @(Get-ADSFIndexRecord -Index $Index -Type 'User')) {
        if ($user.Enabled -eq $true -and (Test-ADSFUacFlag -Account $user -Flag 'DONT_EXPIRE_PASSWORD')) {
            New-ADSFRuleItem -Object $user -Detail 'Indicateur DONT_EXPIRE_PASSWORD.'
        }
    }
}

function Test-ADSFAccPasswordNotRequired {
    <#
    .SYNOPSIS
        ADSF-ACC-003 : comptes activés avec PASSWD_NOTREQD.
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

    foreach ($type in @('User', 'Computer')) {
        foreach ($account in @(Get-ADSFIndexRecord -Index $Index -Type $type)) {
            if ($account.Enabled -eq $true -and (Test-ADSFUacFlag -Account $account -Flag 'PASSWD_NOTREQD')) {
                New-ADSFRuleItem -Object $account -Detail 'Indicateur PASSWD_NOTREQD.'
            }
        }
    }
}

function Test-ADSFAccReversiblePassword {
    <#
    .SYNOPSIS
        ADSF-ACC-004 : chiffrement réversible sur un compte activé, la politique par défaut ou une PSO.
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

    foreach ($user in @(Get-ADSFIndexRecord -Index $Index -Type 'User')) {
        if ($user.Enabled -eq $true -and (Test-ADSFUacFlag -Account $user -Flag 'ENCRYPTED_TEXT_PWD_ALLOWED')) {
            New-ADSFRuleItem -Object $user -Detail 'Indicateur ENCRYPTED_TEXT_PWD_ALLOWED.'
        }
    }
    foreach ($policy in @(Get-ADSFIndexRecord -Index $Index -Type 'PasswordPolicy')) {
        if ($policy.ReversibleEncryptionEnabled -eq $true) {
            $name = [string]$policy.Name
            if ([string]::IsNullOrEmpty($name)) {
                $name = 'Politique par défaut du domaine'
            }
            New-ADSFRuleItem -Object $policy -Name $name -Detail 'Chiffrement réversible activé dans la politique.'
        }
    }
}

function Test-ADSFAccNoPreauth {
    <#
    .SYNOPSIS
        ADSF-ACC-005 : comptes utilisateurs activés avec DONT_REQ_PREAUTH.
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

    foreach ($user in @(Get-ADSFIndexRecord -Index $Index -Type 'User')) {
        if ($user.Enabled -eq $true -and (Test-ADSFUacFlag -Account $user -Flag 'DONT_REQ_PREAUTH')) {
            New-ADSFRuleItem -Object $user -Detail 'Indicateur DONT_REQ_PREAUTH.'
        }
    }
}

function Test-ADSFAccSidHistory {
    <#
    .SYNOPSIS
        ADSF-ACC-006 : comptes et groupes dont sIDHistory est renseigné.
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

    foreach ($type in @('User', 'Computer', 'Group')) {
        foreach ($record in @(Get-ADSFIndexRecord -Index $Index -Type $type)) {
            $history = @($record.SidHistory | Where-Object -FilterScript { -not [string]::IsNullOrEmpty([string]$_) })
            if ($history.Count -gt 0) {
                New-ADSFRuleItem -Object $record -Detail ('sIDHistory : {0}.' -f ($history -join ', '))
            }
        }
    }
}

function Test-ADSFAccMachineAccountQuota {
    <#
    .SYNOPSIS
        ADSF-ACC-007 : ms-DS-MachineAccountQuota du domaine supérieur à 0.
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
    $quota = $Index.DomainRecord.MachineAccountQuota
    if ($null -eq $quota) {
        return (New-ADSFRuleNotEvaluated -Cause 'ms-DS-MachineAccountQuota non lu.')
    }
    if ([int]$quota -gt 0) {
        New-ADSFRuleItem -Object $Index.DomainRecord -Name ([string]$Index.DomainRecord.DnsRoot) -Detail ('ms-DS-MachineAccountQuota = {0}.' -f $quota)
    }
}

function Test-ADSFAccPreWindows2000 {
    <#
    .SYNOPSIS
        ADSF-ACC-008 : Anonymous ou Everyone membre de Pre-Windows 2000 Compatible Access (B-554).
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

    if (-not $Index.GroupByKey.ContainsKey('B-554')) {
        return (New-ADSFRuleNotEvaluated -Cause 'Groupe Pre-Windows 2000 Compatible Access (B-554) absent du snapshot.')
    }
    $labels = @{ 'S-1-5-7' = $script:Strings.IdentityAnonymous; 'S-1-1-0' = $script:Strings.IdentityWorld }
    $group = $Index.GroupByKey['B-554']
    foreach ($memberDn in @($group.Members)) {
        $sid = Get-ADSFForeignSidFromDn -DistinguishedName ([string]$memberDn)
        if ($null -ne $sid -and $labels.ContainsKey($sid)) {
            $item = New-ADSFRuleItem -Name $labels[$sid] -Detail ('{0} ({1}) membre de Pre-Windows 2000 Compatible Access.' -f $labels[$sid], $sid)
            $item.DistinguishedName = [string]$memberDn
            $item.Sid = $sid
            $item
        }
    }
}

function Test-ADSFAccDefaultPasswordPolicy {
    <#
    .SYNOPSIS
        ADSF-ACC-009 : longueur minimale ou complexité insuffisante dans la politique par défaut.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Parameters
    )

    $minimum = [int]$Parameters['MinPasswordLength']
    $policy = @(Get-ADSFIndexRecord -Index $Index -Type 'PasswordPolicy' | Where-Object -FilterScript { [string]$_.Kind -eq 'Default' })
    if ($policy.Count -eq 0) {
        return (New-ADSFRuleNotEvaluated -Cause 'Politique de mots de passe par défaut absente du snapshot.')
    }
    $problems = [System.Collections.Generic.List[string]]::new()
    if ($null -ne $policy[0].MinPasswordLength -and [int]$policy[0].MinPasswordLength -lt $minimum) {
        $problems.Add(('longueur minimale {0}, seuil {1}' -f $policy[0].MinPasswordLength, $minimum))
    }
    if ($policy[0].ComplexityEnabled -eq $false) {
        $problems.Add('complexité désactivée')
    }
    if ($problems.Count -gt 0) {
        New-ADSFRuleItem -Object $policy[0] -Name 'Politique par défaut du domaine' -Detail (($problems.ToArray() -join ' ; ') + '.')
    }
}

function Test-ADSFAccPrivPasswordNoExpiry {
    <#
    .SYNOPSIS
        ADSF-ACC-010 : comptes utilisateurs privilégiés activés avec DONT_EXPIRE_PASSWORD.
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

    foreach ($user in @(Get-ADSFPrivilegedUser -Index $Index)) {
        if (Test-ADSFUacFlag -Account $user.Data -Flag 'DONT_EXPIRE_PASSWORD') {
            New-ADSFRuleItem -Object $user.Data -Detail ('Privilégié par {0}, mot de passe sans expiration.' -f $user.Groups)
        }
    }
}

function Test-ADSFAccPrivNoPreauth {
    <#
    .SYNOPSIS
        ADSF-ACC-011 : comptes utilisateurs privilégiés activés avec DONT_REQ_PREAUTH.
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

    foreach ($user in @(Get-ADSFPrivilegedUser -Index $Index)) {
        if (Test-ADSFUacFlag -Account $user.Data -Flag 'DONT_REQ_PREAUTH') {
            New-ADSFRuleItem -Object $user.Data -Detail ('Privilégié par {0}, préauthentification Kerberos désactivée.' -f $user.Groups)
        }
    }
}

function Test-ADSFAccSidHistoryDangerous {
    <#
    .SYNOPSIS
        ADSF-ACC-012 : sIDHistory portant un SID du domaine, un RID inférieur à 1000 ou un groupe intégré.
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

    foreach ($type in @('User', 'Computer', 'Group')) {
        foreach ($record in @(Get-ADSFIndexRecord -Index $Index -Type $type)) {
            $reasons = [System.Collections.Generic.List[string]]::new()
            foreach ($sid in @($record.SidHistory | Where-Object -FilterScript { -not [string]::IsNullOrEmpty([string]$_) })) {
                $value = [string]$sid
                if (-not [string]::IsNullOrEmpty($Index.DomainSid) -and $value.StartsWith($Index.DomainSid + '-')) {
                    $reasons.Add(('{0} (SID du domaine lui-même)' -f $value))
                    continue
                }
                if ($value.StartsWith('S-1-5-32-')) {
                    $reasons.Add(('{0} (groupe intégré)' -f $value))
                    continue
                }
                $match = [regex]::Match($value, '^S-1-5-21-\d+-\d+-\d+-(?<rid>\d+)$')
                if ($match.Success -and [long]$match.Groups['rid'].Value -lt 1000) {
                    $reasons.Add(('{0} (RID bien connu {1})' -f $value, $match.Groups['rid'].Value))
                }
            }
            if ($reasons.Count -gt 0) {
                New-ADSFRuleItem -Object $record -Detail ('sIDHistory suspect : {0}.' -f ($reasons.ToArray() -join ', '))
            }
        }
    }
}
