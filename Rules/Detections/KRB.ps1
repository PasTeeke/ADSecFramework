# Détections de la catégorie KRB : Kerberos, délégations et chiffrement.

# Bits de msDS-SupportedEncryptionTypes.
$script:EncDes = 0x3
$script:EncRc4 = 0x4
$script:EncAes = 0x18

function Get-ADSFDomainControllerName {
    <#
    .SYNOPSIS
        Noms des DC (nom court et nom DNS, en minuscules), depuis la topologie et les comptes ordinateurs.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index
    )

    $names = @{}
    foreach ($dc in @($Index.DomainController)) {
        foreach ($value in @([string]$dc.Name, [string]$dc.HostName)) {
            if (-not [string]::IsNullOrEmpty($value)) { $names[$value.ToLowerInvariant()] = $true }
        }
    }
    foreach ($computer in @(Get-ADSFIndexRecord -Index $Index -Type 'Computer')) {
        if (Test-ADSFDomainController -Account $computer) {
            foreach ($value in @(([string]$computer.SamAccountName).TrimEnd('$'), [string]$computer.DnsHostName)) {
                if (-not [string]::IsNullOrEmpty($value)) { $names[$value.ToLowerInvariant()] = $true }
            }
        }
    }
    return $names
}

function Test-ADSFKrbKrbtgtPasswordAge {
    <#
    .SYNOPSIS
        ADSF-KRB-001 : âge du mot de passe du compte krbtgt (D-502) au-delà de KrbtgtPasswordMaxAgeDays.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Index,

        [Parameter(Mandatory)]
        [hashtable]$Parameters
    )

    $maximum = [int]$Parameters['KrbtgtPasswordMaxAgeDays']
    $krbtgt = @(Get-ADSFIndexRecord -Index $Index -Type 'User' | Where-Object -FilterScript { [string]$_.WellKnown -eq 'D-502' })
    if ($krbtgt.Count -eq 0) {
        return (New-ADSFRuleNotEvaluated -Cause 'Compte krbtgt (D-502) absent du snapshot.')
    }
    $age = Get-ADSFAgeDay -Index $Index -Timestamp $krbtgt[0].PasswordLastSet
    if ($null -eq $age) {
        return (New-ADSFRuleNotEvaluated -Cause 'Date du dernier changement de mot de passe du compte krbtgt inconnue.')
    }
    if ($age -gt $maximum) {
        New-ADSFRuleItem -Object $krbtgt[0] -Detail ('Mot de passe changé il y a {0} jours, seuil {1}.' -f $age, $maximum)
    }
}

function Test-ADSFKrbUnconstrainedDelegation {
    <#
    .SYNOPSIS
        ADSF-KRB-002 : TRUSTED_FOR_DELEGATION sur un compte activé autre qu'un DC.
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
            if ($account.Enabled -ne $true -or (Test-ADSFDomainController -Account $account)) {
                continue
            }
            if (Test-ADSFUacFlag -Account $account -Flag 'TRUSTED_FOR_DELEGATION') {
                New-ADSFRuleItem -Object $account -Detail 'Délégation non contrainte (TRUSTED_FOR_DELEGATION).'
            }
        }
    }
}

function Test-ADSFKrbConstrainedDelegationToDc {
    <#
    .SYNOPSIS
        ADSF-KRB-003 : msDS-AllowedToDelegateTo vers un service d'un DC.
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

    $dcNames = Get-ADSFDomainControllerName -Index $Index
    if ($dcNames.Count -eq 0) {
        return (New-ADSFRuleNotEvaluated -Cause 'Aucun DC identifié dans le snapshot.')
    }
    foreach ($type in @('User', 'Computer', 'ServiceAccount')) {
        foreach ($account in @(Get-ADSFIndexRecord -Index $Index -Type $type)) {
            if ($account.Enabled -eq $false -or (Test-ADSFDomainController -Account $account)) {
                continue
            }
            $targets = [System.Collections.Generic.List[string]]::new()
            foreach ($spn in @($account.AllowedToDelegateTo)) {
                $parts = ([string]$spn).Split('/')
                if ($parts.Count -lt 2) {
                    continue
                }
                $hostName = $parts[1].Split(':')[0].ToLowerInvariant()
                if ($dcNames.ContainsKey($hostName)) {
                    $targets.Add([string]$spn)
                }
            }
            if ($targets.Count -eq 0) {
                continue
            }
            $mode = 'Kerberos seul'
            if (Test-ADSFUacFlag -Account $account -Flag 'TRUSTED_TO_AUTH_FOR_DELEGATION') {
                $mode = 'avec transition de protocole'
            }
            New-ADSFRuleItem -Object $account -Detail ('Délégation contrainte ({0}) vers : {1}.' -f $mode, ($targets.ToArray() -join ', '))
        }
    }
}

function Test-ADSFKrbServiceAccountAesKey {
    <#
    .SYNOPSIS
        ADSF-KRB-004 : comptes activés à SPN sans AES annoncé, ou dont le mot de passe précède le groupe D-521.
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

    $reference = $null
    if ($Index.GroupByKey.ContainsKey('D-521')) {
        $reference = $Index.GroupByKey['D-521'].WhenCreated
    }
    foreach ($type in @('User', 'ServiceAccount')) {
        foreach ($account in @(Get-ADSFIndexRecord -Index $Index -Type $type)) {
            if ($account.Enabled -ne $true -or @($account.ServicePrincipalNames).Count -eq 0) {
                continue
            }
            $reasons = [System.Collections.Generic.List[string]]::new()
            $types = $account.SupportedEncryptionTypes
            if ($null -eq $types) {
                # Un gMSA reçoit des clés AES à sa création ; pour un utilisateur, l'absence de valeur laisse le choix au KDC.
                if ($type -eq 'User') {
                    $reasons.Add('msDS-SupportedEncryptionTypes non renseigné')
                }
            }
            elseif (([int]$types -band $script:EncAes) -eq 0) {
                $reasons.Add(('msDS-SupportedEncryptionTypes = {0}, sans AES' -f $types))
            }
            if ($null -ne $reference -and -not [string]::IsNullOrEmpty([string]$account.PasswordLastSet)) {
                $passwordAge = Get-ADSFAgeDay -Index $Index -Timestamp $account.PasswordLastSet
                $groupAge = Get-ADSFAgeDay -Index $Index -Timestamp $reference
                if ($passwordAge -gt $groupAge) {
                    $reasons.Add($script:Strings.DetailPasswordBeforeD521)
                }
            }
            if ($reasons.Count -gt 0) {
                New-ADSFRuleItem -Object $account -Detail (($reasons.ToArray() -join ' ; ') + '.')
            }
        }
    }
}

function Test-ADSFKrbRbcdOnDc {
    <#
    .SYNOPSIS
        ADSF-KRB-005 : msDS-AllowedToActOnBehalfOfOtherIdentity renseigné sur un compte de DC.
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

    $dcs = @(Get-ADSFIndexRecord -Index $Index -Type 'Computer' | Where-Object -FilterScript { Test-ADSFDomainController -Account $_ })
    if ($dcs.Count -eq 0) {
        return (New-ADSFRuleNotEvaluated -Cause 'Aucun compte ordinateur de DC dans le snapshot (OU des DC hors périmètre ?).')
    }
    foreach ($dc in $dcs) {
        if (-not [string]::IsNullOrEmpty([string]$dc.AllowedToActOnBehalfSddl)) {
            $trustees = @((ConvertFrom-ADSFSddlString -Sddl ([string]$dc.AllowedToActOnBehalfSddl) -DomainSid $Index.DomainSid).Aces | ForEach-Object -Process { $_.Sid } | Select-Object -Unique)
            New-ADSFRuleItem -Object $dc -Detail ('Délégation par ressource autorisée pour : {0}.' -f ($trustees -join ', '))
        }
    }
}

function Test-ADSFKrbUserSpn {
    <#
    .SYNOPSIS
        ADSF-KRB-006 : comptes utilisateurs activés portant un SPN.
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
        if ($user.Enabled -eq $true -and [string]$user.WellKnown -ne 'D-502' -and @($user.ServicePrincipalNames).Count -gt 0) {
            New-ADSFRuleItem -Object $user -Detail ('SPN : {0}.' -f (@($user.ServicePrincipalNames) -join ', '))
        }
    }
}

function Test-ADSFKrbPrivilegedSpn {
    <#
    .SYNOPSIS
        ADSF-KRB-007 : comptes utilisateurs privilégiés activés portant un SPN.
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
        if (@($user.Data.ServicePrincipalNames).Count -gt 0) {
            New-ADSFRuleItem -Object $user.Data -Detail ('Privilégié par {0}, SPN : {1}.' -f $user.Groups, (@($user.Data.ServicePrincipalNames) -join ', '))
        }
    }
}

function Test-ADSFKrbDesOnly {
    <#
    .SYNOPSIS
        ADSF-KRB-008 : comptes activés avec USE_DES_KEY_ONLY ou limités à DES.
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
            if ($account.Enabled -ne $true) {
                continue
            }
            if (Test-ADSFUacFlag -Account $account -Flag 'USE_DES_KEY_ONLY') {
                New-ADSFRuleItem -Object $account -Detail 'Indicateur USE_DES_KEY_ONLY.'
                continue
            }
            $types = $account.SupportedEncryptionTypes
            if ($null -ne $types -and ([int]$types -band $script:EncDes) -ne 0 -and ([int]$types -band ($script:EncRc4 -bor $script:EncAes)) -eq 0) {
                New-ADSFRuleItem -Object $account -Detail ('msDS-SupportedEncryptionTypes = {0} : DES seul.' -f $types)
            }
        }
    }
}
