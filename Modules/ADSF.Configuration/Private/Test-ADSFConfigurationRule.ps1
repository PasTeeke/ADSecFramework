function Test-ADSFConfigurationRule {
    <#
    .SYNOPSIS
        Règles de cohérence entre clés, appliquées après la validation par schéma.
    .DESCRIPTION
        ClientProfile : nom de client réservé, date de fin avant date de début, domaine hors
        périmètre, OU hors des domaines du périmètre (erreurs) ; profil Privilégié sans référence
        d'autorisation (avertissement).
        Exceptions : dérogation au-delà de 12 mois (erreur), dérogation expirée ou en double
        (avertissement).
        SnapshotRecord : champs de Data contrôlés selon le type de l'enregistrement.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Settings', 'ClientProfile', 'TierModel', 'Exceptions', 'Tier0Assets', 'SnapshotManifest', 'SnapshotRecord', 'Rule', 'Finding')]
        [string]$Kind,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Data,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]]$Errors,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]]$Warnings,

        [datetime]$Today = (Get-Date).Date
    )

    $code = 'ADSF.CFG.002'
    $culture = [System.Globalization.CultureInfo]::InvariantCulture

    switch ($Kind) {
        'ClientProfile' {
            $client = [string]$Data['Client']
            foreach ($reserved in $script:ReservedClientNames) {
                if ([string]::Equals($client, $reserved, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $Errors.Add((New-ADSFValidationIssue -Path 'Client' -Message ($script:Strings.ReservedClientName -f $client) -Code $code))
                }
            }

            $mission = $Data['Mission']
            if ($mission -isnot [System.Collections.IDictionary]) {
                return
            }
            $start = [datetime]::MinValue
            $end = [datetime]::MinValue
            $startOk = [datetime]::TryParseExact([string]$mission['StartDate'], 'yyyy-MM-dd', $culture, [System.Globalization.DateTimeStyles]::None, [ref]$start)
            $endOk = [datetime]::TryParseExact([string]$mission['EndDate'], 'yyyy-MM-dd', $culture, [System.Globalization.DateTimeStyles]::None, [ref]$end)
            if ($startOk -and $endOk -and $end -lt $start) {
                $Errors.Add((New-ADSFValidationIssue -Path 'Mission.EndDate' -Message ($script:Strings.EndBeforeStart -f $mission['EndDate'], $mission['StartDate']) -Code $code))
            }

            $scopeDomains = @()
            if ($mission['Scope'] -is [System.Collections.IDictionary]) {
                $scopeDomains = @($mission['Scope']['Domains'] | Where-Object -FilterScript { $_ -is [string] })
            }
            $domain = $Data['Domain']
            if ($domain -is [System.Collections.IDictionary] -and $domain['Fqdn'] -is [string]) {
                $inScope = $false
                foreach ($scopeDomain in $scopeDomains) {
                    if ([string]::Equals($scopeDomain, [string]$domain['Fqdn'], [System.StringComparison]::OrdinalIgnoreCase)) {
                        $inScope = $true
                    }
                }
                if (-not $inScope) {
                    $Errors.Add((New-ADSFValidationIssue -Path 'Domain.Fqdn' -Message ($script:Strings.DomainNotInScope -f $domain['Fqdn']) -Code $code))
                }
            }

            if ($mission['Scope'] -is [System.Collections.IDictionary] -and $null -ne $mission['Scope']['OUs']) {
                $suffixes = @($scopeDomains | ForEach-Object -Process { ',DC=' + (($_ -split '\.') -join ',DC=') })
                $index = 0
                foreach ($ou in @($mission['Scope']['OUs'])) {
                    if ($ou -is [string]) {
                        $matched = $false
                        foreach ($suffix in $suffixes) {
                            if ($ou.EndsWith($suffix, [System.StringComparison]::OrdinalIgnoreCase)) {
                                $matched = $true
                            }
                        }
                        if (-not $matched) {
                            $Errors.Add((New-ADSFValidationIssue -Path ('Mission.Scope.OUs[{0}]' -f $index) -Message ($script:Strings.OuOutsideDomain -f $ou) -Code $code))
                        }
                    }
                    $index++
                }
            }

            if ([string]$mission['ExecutionProfile'] -eq 'Privileged' -and [string]::IsNullOrWhiteSpace([string]$mission['PrivilegedApproval'])) {
                $Warnings.Add((New-ADSFValidationIssue -Path 'Mission.PrivilegedApproval' -Message $script:Strings.PrivilegedWithoutApproval -Code 'ADSF.CORE.011'))
            }
        }
        'Exceptions' {
            $seen = @{}
            $index = 0
            foreach ($exception in @($Data['Exceptions'])) {
                if ($exception -is [System.Collections.IDictionary]) {
                    $expires = [datetime]::MinValue
                    if ([datetime]::TryParseExact([string]$exception['ExpiresOn'], 'yyyy-MM-dd', $culture, [System.Globalization.DateTimeStyles]::None, [ref]$expires)) {
                        if ($expires -gt $Today.AddDays(366)) {
                            $Errors.Add((New-ADSFValidationIssue -Path ('Exceptions[{0}].ExpiresOn' -f $index) -Message ($script:Strings.ExceptionTooLong -f $exception['ExpiresOn']) -Code $code))
                        }
                        elseif ($expires -lt $Today) {
                            $Warnings.Add((New-ADSFValidationIssue -Path ('Exceptions[{0}].ExpiresOn' -f $index) -Message ($script:Strings.ExceptionExpired -f $exception['ExpiresOn']) -Code $code))
                        }
                    }
                    $key = '{0}|{1}' -f $exception['RuleId'], ([string]$exception['Scope']).ToLowerInvariant()
                    if ($seen.ContainsKey($key)) {
                        $Warnings.Add((New-ADSFValidationIssue -Path ('Exceptions[{0}]' -f $index) -Message ($script:Strings.ExceptionDuplicate -f $exception['RuleId'], $exception['Scope']) -Code $code))
                    }
                    $seen[$key] = $true
                }
                $index++
            }
        }
        'SnapshotRecord' {
            # Champs de Data propres au type d'enregistrement (section Types du schéma).
            $types = (Get-ADSFSchema -Kind 'SnapshotRecord')['Types']
            $type = [string]$Data['Type']
            if ($types.ContainsKey($type) -and $Data['Data'] -is [System.Collections.IDictionary]) {
                Test-ADSFSchemaNode -Value $Data['Data'] -Schema $types[$type] -Path 'Data' -Issues $Errors
            }
        }
        default {
            return
        }
    }
}
