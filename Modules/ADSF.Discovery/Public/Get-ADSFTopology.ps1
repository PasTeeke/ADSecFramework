function Get-ADSFTopology {
    <#
    .SYNOPSIS
        Décrit la forêt et le domaine de la session : DC, niveaux fonctionnels, FSMO, sites, approbations, schéma.
    .DESCRIPTION
        Lit, en lecture seule et sur le DC de la session, le RootDSE, le domaine et la forêt,
        puis six parties : attributs facultatifs du schéma (LAPS, Key Credential, RBCD, gMSA),
        forêt (version du schéma, dSHeuristics, durée de vie des objets supprimés,
        fonctionnalités facultatives), domaine (FSMO, quota de comptes machines, politique
        de mots de passe par défaut), contrôleurs de domaine, sites et sous-réseaux,
        approbations.

        Sans RootDSE, domaine ou forêt, rien n'est lisible : ADSF.DISC.001 est levée. Une autre
        partie illisible (droit manquant, conteneur absent) est marquée NotEvaluated avec sa
        cause dans Parts, et les autres parties sont lues.

        Chaque enregistrement porte sa forêt et son domaine. ADSF.Inventory reprend ce résultat
        pour les collections topology, trusts, passwordpolicies et gpolinks du snapshot.
    .PARAMETER Context
        Contexte de session (Get-ADSFContext) ; par défaut, la session ouverte.
    .EXAMPLE
        $topology = Get-ADSFTopology
        $topology.Records | Where-Object { $_.Type -eq 'DomainController' } | ForEach-Object { $_.Data }
    .EXAMPLE
        (Get-ADSFTopology).Parts | Format-Table Name, Status, Cause
    .OUTPUTS
        ADSF.Topology
    #>
    [CmdletBinding()]
    [OutputType('ADSF.Topology')]
    param(
        [AllowNull()]
        [object]$Context
    )

    if ($null -eq $Context) {
        $Context = Get-ADSFContext -ErrorAction SilentlyContinue
    }
    if ($null -eq $Context) {
        $record = New-ADSFErrorRecord -Code 'ADSF.CORE.003'
        $PSCmdlet.ThrowTerminatingError($record)
    }

    $server = [string](Get-ADSFRawValue -InputObject $Context -Name 'Server')
    try {
        Assert-ADSFDiscoveryDirectoryModule
        $rootDse = Get-ADSFDiscoveryRootDse -Server $server
        $domain = Get-ADSFDiscoveryDomain -Server $server
        $forest = Get-ADSFDiscoveryForest -Server $server
    }
    catch {
        Write-ADSFLog -Level Error -Module 'ADSF.Discovery' -Action 'Topology.Failed' -Message $_.Exception.Message -Target $server
        $record = New-ADSFErrorRecord -Code 'ADSF.DISC.001' -MessageData @($server, $_.Exception.Message) -TargetObject $server -Exception $_.Exception
        $PSCmdlet.ThrowTerminatingError($record)
    }

    $domainSid = [string](Get-ADSFRawValue -InputObject $Context -Name 'DomainSid')
    $forestRootSid = [string](Get-ADSFRawValue -InputObject $Context -Name 'ForestRootDomainSid')
    if ([string]::IsNullOrEmpty($forestRootSid)) {
        $forestRootSid = $domainSid
    }
    $state = @{
        Server                     = $server
        Forest                     = [string](Get-ADSFRawScalar -InputObject $forest -Name 'Name')
        Domain                     = [string](Get-ADSFRawScalar -InputObject $domain -Name 'DNSRoot')
        DomainDN                   = [string](Get-ADSFRawValue -InputObject $Context -Name 'DomainDistinguishedName')
        DomainSid                  = $domainSid
        ConfigNC                   = [string](Get-ADSFRawScalar -InputObject $rootDse -Name 'configurationNamingContext')
        SchemaNC                   = [string](Get-ADSFRawScalar -InputObject $rootDse -Name 'schemaNamingContext')
        DomainControllersContainer = [string](Get-ADSFRawScalar -InputObject $domain -Name 'DomainControllersContainer')
        RootDse                    = $rootDse
        RawDomain                  = $domain
        RawForest                  = $forest
        SchemaAttributes           = @()
    }
    if ([string]::IsNullOrEmpty($state.DomainDN)) {
        $state.DomainDN = [string](Get-ADSFRawScalar -InputObject $domain -Name 'DistinguishedName')
    }

    $parts = [System.Collections.Generic.List[object]]::new()
    $records = [System.Collections.Generic.List[object]]::new()
    $trusts = @()
    $gpLinks = [System.Collections.Generic.List[object]]::new()
    $defaultPolicy = $null

    foreach ($part in @('SchemaAttributes', 'Forest', 'Domain', 'DomainControllers', 'Sites', 'Trusts')) {
        $status = 'Collected'
        $cause = $null
        try {
            switch ($part) {
                'SchemaAttributes' { $state.SchemaAttributes = @(Get-ADSFTopologySchemaAttribute -State $state) }
                'Forest' { $records.Add((Get-ADSFTopologyForestRecord -State $state)) }
                'Domain' {
                    $domainData = Get-ADSFTopologyDomainData -State $state
                    $records.Add($domainData.Record)
                    $defaultPolicy = $domainData.DefaultPasswordPolicy
                    $gpLinks.Add([pscustomobject]@{ ContainerDistinguishedName = $state.DomainDN; ContainerType = 'Domain'; GpLink = $domainData.GpLink })
                }
                'DomainControllers' {
                    foreach ($item in @(Get-ADSFTopologyControllerRecord -State $state)) { $records.Add($item) }
                }
                'Sites' {
                    $siteData = Get-ADSFTopologySiteData -State $state
                    foreach ($item in @($siteData.Records)) { $records.Add($item) }
                    foreach ($item in @($siteData.GpLinks)) { $gpLinks.Add($item) }
                }
                'Trusts' { $trusts = @(Get-ADSFTopologyTrustRecord -State $state) }
            }
        }
        catch {
            $status = 'NotEvaluated'
            $cause = $_.Exception.Message
            Write-ADSFLog -Level Warning -Module 'ADSF.Discovery' -Action 'Topology.Part' -Message ($script:Strings.PartNotEvaluated -f $part, $cause) -Data ([ordered]@{ Part = $part })
        }
        $parts.Add([pscustomobject]@{ Name = $part; Status = $status; Cause = $cause })
    }

    $topology = [pscustomobject]@{
        PSTypeName                 = 'ADSF.Topology'
        Forest                     = $state.Forest
        RootDomain                 = [string](Get-ADSFRawScalar -InputObject $forest -Name 'RootDomain')
        Domain                     = $state.Domain
        NetBIOSName                = [string](Get-ADSFRawScalar -InputObject $domain -Name 'NetBIOSName')
        DomainSid                  = $domainSid
        ForestRootDomainSid        = $forestRootSid
        DomainDistinguishedName    = $state.DomainDN
        DomainMode                 = [string](Get-ADSFRawScalar -InputObject $domain -Name 'DomainMode')
        ForestMode                 = [string](Get-ADSFRawScalar -InputObject $forest -Name 'ForestMode')
        Server                     = $server
        ConfigurationNamingContext = $state.ConfigNC
        SchemaNamingContext        = $state.SchemaNC
        DomainControllersContainer = $state.DomainControllersContainer
        SchemaAttributes           = @($state.SchemaAttributes)
        Records                    = $records.ToArray()
        Trusts                     = @($trusts)
        DefaultPasswordPolicy      = $defaultPolicy
        GpLinks                    = $gpLinks.ToArray()
        Parts                      = $parts.ToArray()
        CollectedAt                = Get-ADSFUtcTimestamp
    }
    $missing = @($parts | Where-Object -FilterScript { $_.Status -ne 'Collected' } | ForEach-Object -Process { $_.Name })
    Write-ADSFLog -Module 'ADSF.Discovery' -Action 'Topology.Read' -Message ($script:Strings.TopologyRead -f $state.Forest, $state.Domain, $server, $records.Count) -Data ([ordered]@{
            Forest       = $state.Forest
            Domain       = $state.Domain
            Server       = $server
            NotEvaluated = $missing
        })
    return $topology
}
