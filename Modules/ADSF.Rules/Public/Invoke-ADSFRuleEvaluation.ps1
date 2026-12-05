function Invoke-ADSFRuleEvaluation {
    <#
    .SYNOPSIS
        Évalue les règles du catalogue sur un snapshot et renvoie un constat par règle.
    .DESCRIPTION
        Relit le snapshot (Import-ADSFSnapshot, contrôle d'intégrité et de schéma compris),
        vérifie le catalogue, puis évalue chaque règle :
        - niveau hôte : NotEvaluated, la collecte niveau hôte arrive au lot 3b ;
        - collection nécessaire absente ou NotEvaluated : NotEvaluated, avec sa cause ;
        - erreur de la fonction de détection : NotEvaluated pour cette règle seule ;
        - sinon Compliant, NonCompliant, Exception (tous les écarts couverts par une
          dérogation valide) ou NotApplicable.
        Les âges se calculent par rapport à la fin de la collecte du snapshot : réévaluer un
        snapshot donne toujours le même résultat. Les dérogations expirées sont signalées et
        ne couvrent plus rien. N'accède jamais à l'annuaire.
    .PARAMETER SnapshotPath
        Dossier du snapshot ou son manifest.json.
    .PARAMETER Rule
        Ne évalue que ces règles (Id, caractères génériques acceptés).
    .PARAMETER ExceptionsPath
        Fichier de dérogations du client (Exceptions.psd1).
    .PARAMETER Tier0AssetsPath
        Fichier d'actifs Tier 0 du client (Tier0Assets.psd1) : ces actifs deviennent des cibles du graphe des chemins de contrôle.
    .PARAMETER GraphPath
        Écrit aussi le graphe des chemins de contrôle (actifs Tier 0, chemins, nœuds et arcs utiles) dans ce fichier JSON, si le snapshot porte la collection des permissions.
    .PARAMETER Thresholds
        Seuils de la fiche de mission (InactiveDays, KrbtgtPasswordMaxAgeDays...), prioritaires sur ceux des règles.
    .PARAMETER SkipIntegrityCheck
        Évalue sans contrôler le snapshot (à éviter, réservé à l'examen d'un snapshot altéré).
    .EXAMPLE
        Invoke-ADSFRuleEvaluation -SnapshotPath .\Snapshot\SNP-20261205-101530-9f3c | Where-Object Status -eq 'NonCompliant'
    .EXAMPLE
        Invoke-ADSFRuleEvaluation -SnapshotPath $chemin -Rule 'ADSF-KRB-*' -Thresholds @{ KrbtgtPasswordMaxAgeDays = 90 }
    .OUTPUTS
        ADSF.Finding
    #>
    [CmdletBinding()]
    [OutputType('ADSF.Finding')]
    param(
        [Parameter(Mandatory)]
        [string]$SnapshotPath,

        [string[]]$Rule = @('*'),

        [string]$ExceptionsPath,

        [string]$Tier0AssetsPath,

        [string]$GraphPath,

        [System.Collections.IDictionary]$Thresholds,

        [switch]$SkipIntegrityCheck
    )

    $catalog = Test-ADSFRuleCatalog
    if ($catalog.Status -eq 'Fail') {
        $details = @($catalog.Errors | Select-Object -First 5 | ForEach-Object -Process { '{0} : {1}' -f $_.Path, $_.Message }) -join ' ; '
        $record = New-ADSFErrorRecord -Code 'ADSF.RULE.001' -MessageData @($details) -TargetObject $catalog
        $PSCmdlet.ThrowTerminatingError($record)
    }
    # Sans try, une erreur levée par une autre fonction ne terminerait que l'instruction.
    try {
        $index = New-ADSFSnapshotIndex -Path $SnapshotPath -SkipIntegrityCheck:$SkipIntegrityCheck
        $exceptions = @()
        if (-not [string]::IsNullOrEmpty($ExceptionsPath)) {
            $exceptions = @(Read-ADSFExceptionFile -Path $ExceptionsPath)
        }
        if (-not [string]::IsNullOrEmpty($Tier0AssetsPath)) {
            $index.AdditionalTier0 = @(Read-ADSFTier0AssetFile -Path $Tier0AssetsPath)
        }
        $rules = @(Get-ADSFRule -Id $Rule)
    }
    catch {
        $PSCmdlet.ThrowTerminatingError($_)
    }
    if ($rules.Count -eq 0) {
        $record = New-ADSFErrorRecord -Code 'ADSF.RULE.005' -MessageData @(($Rule -join ', '))
        $PSCmdlet.ThrowTerminatingError($record)
    }

    $today = (Get-Date).Date
    foreach ($ruleObject in $rules) {
        $finding = Invoke-ADSFRuleDetection -Rule $ruleObject -Index $index -Thresholds $Thresholds -Exceptions $exceptions -Today $today
        $result = [pscustomobject]$finding
        $result.PSObject.TypeNames.Insert(0, 'ADSF.Finding')
        $result
    }
    if (-not [string]::IsNullOrEmpty($GraphPath) -and @(Get-ADSFIndexRecord -Index $index -Type 'PermissionFilter').Count -gt 0) {
        Export-ADSFControlGraph -Index $index -Graph (New-ADSFControlGraph -Index $index) -Path $GraphPath
    }
}
