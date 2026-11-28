function Resolve-ADSFWellKnownPrincipal {
    <#
    .SYNOPSIS
        Résout un compte ou groupe intégré par RID ou SID, avec son nom localisé.
    .DESCRIPTION
        Les noms des groupes intégrés dépendent de la langue d'installation de l'AD
        (« Admins du domaine » ou « Domain Admins ») : ADSF les identifie toujours par SID.
        -Rid construit le SID à partir du SID du domaine ; les RID de niveau forêt
        (518 Schema Admins, 519 Enterprise Admins, 527 Enterprise Key Admins) utilisent le SID
        du domaine racine de la forêt. -Sid accepte un SID complet (S-1-5-32-544...).
        La résolution interroge l'annuaire, puis, à défaut et sous Windows, la traduction
        locale du SID. Les résultats sont mis en cache pour la session.
    .PARAMETER Rid
        Identifiant relatif dans le domaine : 500, 502, 512, 513, 516, 518, 519, 520, 521, 525, 526, 527...
    .PARAMETER Sid
        SID complet.
    .PARAMETER Context
        Contexte de session ; par défaut, celui de la session ouverte.
    .EXAMPLE
        Resolve-ADSFWellKnownPrincipal -Rid 512
    .EXAMPLE
        Resolve-ADSFWellKnownPrincipal -Sid 'S-1-5-32-544', 'S-1-5-32-551'
    .OUTPUTS
        ADSF.Principal
    #>
    [CmdletBinding(DefaultParameterSetName = 'Rid')]
    [OutputType('ADSF.Principal')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Rid', ValueFromPipeline)]
        [ValidateRange(1, 2147483647)]
        [int[]]$Rid,

        [Parameter(Mandatory, ParameterSetName = 'Sid', ValueFromPipeline)]
        [ValidatePattern('^S-1-[0-9]+(-[0-9]+)+$')]
        [string[]]$Sid,

        [psobject]$Context
    )

    begin {
        if ($null -eq $Context) {
            $Context = $script:ADSFContext
        }
        if ($null -eq $Context -or [string]::IsNullOrEmpty([string](Get-ADSFOptionalProperty -InputObject $Context -Name 'DomainSid'))) {
            $record = New-ADSFErrorRecord -Code 'ADSF.CORE.031'
            $PSCmdlet.ThrowTerminatingError($record)
        }
        $forestRootSid = [string](Get-ADSFOptionalProperty -InputObject $Context -Name 'ForestRootDomainSid')
        if ([string]::IsNullOrEmpty($forestRootSid)) {
            $forestRootSid = [string]$Context.DomainSid
        }
        $server = [string](Get-ADSFOptionalProperty -InputObject $Context -Name 'Server')
    }

    process {
        $targets = [System.Collections.Generic.List[object]]::new()
        if ($PSCmdlet.ParameterSetName -eq 'Rid') {
            foreach ($relativeId in $Rid) {
                $baseSid = [string]$Context.DomainSid
                if ($script:ForestLevelRids -contains $relativeId) {
                    $baseSid = $forestRootSid
                }
                $targets.Add([pscustomobject]@{ Sid = ('{0}-{1}' -f $baseSid, $relativeId); Rid = $relativeId })
            }
        }
        else {
            foreach ($value in $Sid) {
                $relativeId = $null
                $lastPart = @($value -split '-')[-1]
                $parsed = 0
                if ([int]::TryParse($lastPart, [ref]$parsed)) {
                    $relativeId = $parsed
                }
                $targets.Add([pscustomobject]@{ Sid = $value; Rid = $relativeId })
            }
        }

        foreach ($target in $targets) {
            if ($script:PrincipalCache.ContainsKey($target.Sid)) {
                $script:PrincipalCache[$target.Sid]
                continue
            }

            $found = $null
            try {
                $found = Find-ADSFDirectoryObjectBySid -Sid $target.Sid -Server $server
            }
            catch {
                Write-Verbose -Message $_.Exception.Message
            }

            $principal = $null
            if ($null -ne $found) {
                $principal = [pscustomobject]@{
                    PSTypeName        = 'ADSF.Principal'
                    Sid               = $target.Sid
                    Rid               = $target.Rid
                    Name              = $found.SamAccountName
                    DisplayName       = $found.Name
                    DistinguishedName = $found.DistinguishedName
                    ObjectClass       = $found.ObjectClass
                    Source            = 'Directory'
                }
            }
            elseif (Test-ADSFWindowsPlatform) {
                try {
                    $account = ([System.Security.Principal.SecurityIdentifier]$target.Sid).Translate([System.Security.Principal.NTAccount]).Value
                    $principal = [pscustomobject]@{
                        PSTypeName        = 'ADSF.Principal'
                        Sid               = $target.Sid
                        Rid               = $target.Rid
                        Name              = $account
                        DisplayName       = $account
                        DistinguishedName = $null
                        ObjectClass       = $null
                        Source            = 'Local'
                    }
                    Write-Verbose -Message ($script:Strings.PrincipalLocal -f $target.Sid, $account)
                }
                catch {
                    $principal = $null
                }
            }

            if ($null -eq $principal) {
                $record = New-ADSFErrorRecord -Code 'ADSF.CORE.030' -MessageData @($target.Sid) -TargetObject $target.Sid
                $PSCmdlet.WriteError($record)
                continue
            }
            $script:PrincipalCache[$target.Sid] = $principal
            $principal
        }
    }
}
