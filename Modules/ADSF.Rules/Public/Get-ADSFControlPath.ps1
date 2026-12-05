function Get-ADSFControlPath {
    <#
    .SYNOPSIS
        Chemins de contrôle vers le Tier 0 calculés sur un snapshot : qui peut, de proche en proche, prendre le contrôle d'un actif Tier 0.
    .DESCRIPTION
        Construit le graphe des chemins de contrôle à partir du snapshot seul (aucun accès à
        l'annuaire) : appartenance aux groupes, ACE dangereuses et propriétaires, héritage des
        conteneurs, portée des GPO, délégations, lecture des mots de passe gMSA. Les actifs
        Tier 0 sont reconnus automatiquement (racine du domaine, AdminSDHolder, contrôleurs de
        domaine, groupes et comptes d'administration, AD CS, Entra Connect...) ; d'autres peuvent
        être ajoutés avec -Tier0Asset.
        Seules les identités d'entrée sont renvoyées : celles qui détiennent elles-mêmes le
        premier droit du chemin. Les membres d'un groupe exposé sont comptés dans MemberCount
        du groupe. Le chemin renvoyé est le plus court.
    .PARAMETER SnapshotPath
        Dossier du snapshot ou son manifest.json.
    .PARAMETER Tier0Asset
        DN, SID ou nom d'hôte d'objets supplémentaires à traiter comme Tier 0.
    .PARAMETER Principal
        Ne renvoie que les chemins de ces identités (nom de compte ou SID, caractères génériques acceptés).
    .PARAMETER GraphPath
        Écrit aussi le sous-graphe utile (actifs Tier 0, objets exposés et arcs entre eux) dans ce fichier JSON.
    .PARAMETER SkipIntegrityCheck
        Calcule sans contrôler le snapshot (à éviter, réservé à l'examen d'un snapshot altéré).
    .EXAMPLE
        Get-ADSFControlPath -SnapshotPath .\Snapshot\SNP-20261205-101530-9f3c | Format-Table Principal, FirstRight, Target, Hops
    .EXAMPLE
        Get-ADSFControlPath -SnapshotPath $chemin -Principal 'GG-*' | Select-Object -ExpandProperty Path
    .OUTPUTS
        ADSF.ControlPath
    #>
    [CmdletBinding()]
    [OutputType('ADSF.ControlPath')]
    param(
        [Parameter(Mandatory)]
        [string]$SnapshotPath,

        [string[]]$Tier0Asset = @(),

        [string[]]$Principal = @('*'),

        [string]$GraphPath,

        [switch]$SkipIntegrityCheck
    )

    try {
        $index = New-ADSFSnapshotIndex -Path $SnapshotPath -SkipIntegrityCheck:$SkipIntegrityCheck
    }
    catch {
        $PSCmdlet.ThrowTerminatingError($_)
    }
    if (-not $index.Collections.ContainsKey('permissions') -or @('Collected', 'Partial') -notcontains $index.Collections['permissions'].Status) {
        $record = New-ADSFErrorRecord -Code 'ADSF.RULE.006' -MessageData @([string]$index.SnapshotId)
        $PSCmdlet.ThrowTerminatingError($record)
    }
    $graph = New-ADSFControlGraph -Index $index -AdditionalTier0 $Tier0Asset
    foreach ($unresolved in $graph.Unresolved) {
        Write-Warning -Message ($script:Strings.Tier0AssetUnresolved -f $unresolved)
    }
    if (-not [string]::IsNullOrEmpty($GraphPath)) {
        Export-ADSFControlGraph -Graph $graph -Path $GraphPath -SnapshotId $index.SnapshotId
    }
    foreach ($path in Get-ADSFGraphPath -Index $index -Graph $graph) {
        $match = $false
        foreach ($pattern in $Principal) {
            if ([string]$path.Principal -like $pattern -or [string]$path.Sid -like $pattern) {
                $match = $true
                break
            }
        }
        if ($match) {
            $path
        }
    }
}
