function Test-ADSFConfiguration {
    <#
    .SYNOPSIS
        Valide un fichier de configuration ADSF (ou une table) contre son schéma.
    .DESCRIPTION
        Charge le fichier avec Import-PowerShellDataFile (aucun code exécuté), le compare au
        schéma du type demandé, puis applique les règles de cohérence entre clés (dates de
        mission, périmètre, dérogations...).
        Ne lève pas d'erreur pour un contenu invalide : le résultat indique le statut Fail et
        la liste des erreurs, chacune avec le chemin de la clé fautive.
    .PARAMETER Path
        Chemin du fichier .psd1 à valider.
    .PARAMETER Data
        Table déjà chargée à valider, à la place d'un fichier.
    .PARAMETER Kind
        Type de fichier : Settings, ClientProfile, TierModel, Exceptions, SnapshotManifest
        (manifeste d'un snapshot), SnapshotRecord (une ligne d'un fichier de snapshot), Rule (fiche
        de règle d'audit) ou Finding (constat d'audit).
    .EXAMPLE
        Test-ADSFConfiguration -Path .\Config\Profiles\Exemple.psd1 -Kind ClientProfile
    .EXAMPLE
        $result = Test-ADSFConfiguration -Path .\ADSF.Settings.psd1 -Kind Settings
        $result.Errors | Format-Table Path, Message
    .OUTPUTS
        ADSF.ValidationResult
    #>
    [CmdletBinding(DefaultParameterSetName = 'Path')]
    [OutputType('ADSF.ValidationResult')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Path', Position = 0)]
        [string]$Path,

        [Parameter(Mandatory, ParameterSetName = 'Data')]
        [System.Collections.IDictionary]$Data,

        [Parameter(Mandatory)]
        [ValidateSet('Settings', 'ClientProfile', 'TierModel', 'Exceptions', 'Tier0Assets', 'SnapshotManifest', 'SnapshotRecord', 'Rule', 'Finding')]
        [string]$Kind
    )

    $target = '(données en mémoire)'
    if ($PSCmdlet.ParameterSetName -eq 'Path') {
        $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
        $target = $fullPath
        if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
            $record = New-ADSFErrorRecord -Code 'ADSF.CFG.001' -MessageData @($fullPath)
            $issue = New-ADSFValidationIssue -Path '' -Message $record.Exception.Message -Code 'ADSF.CFG.001'
            return (New-ADSFValidationResult -Name ('Configuration.{0}' -f $Kind) -Status 'Fail' -Message $record.Exception.Message -Target $fullPath -Errors @($issue) -Code 'ADSF.CFG.001')
        }
        try {
            $Data = Import-PowerShellDataFile -LiteralPath $fullPath -ErrorAction Stop
        }
        catch {
            $record = New-ADSFErrorRecord -Code 'ADSF.CFG.003' -MessageData @($fullPath, $_.Exception.Message)
            $issue = New-ADSFValidationIssue -Path '' -Message $record.Exception.Message -Code 'ADSF.CFG.003'
            return (New-ADSFValidationResult -Name ('Configuration.{0}' -f $Kind) -Status 'Fail' -Message $record.Exception.Message -Target $fullPath -Errors @($issue) -Code 'ADSF.CFG.003')
        }
    }

    $schema = Get-ADSFSchema -Kind $Kind
    $errors = [System.Collections.Generic.List[object]]::new()
    $warnings = [System.Collections.Generic.List[object]]::new()

    Test-ADSFSchemaNode -Value $Data -Schema $schema['Root'] -Path '' -Issues $errors

    # Compatibilité de version : même version majeure que le schéma.
    $expectedMajor = ([string]$schema['SchemaVersion']).Split('.')[0]
    $actualVersion = [string]$Data['SchemaVersion']
    if (-not [string]::IsNullOrEmpty($actualVersion) -and $actualVersion.Split('.')[0] -ne $expectedMajor) {
        $errors.Add((New-ADSFValidationIssue -Path 'SchemaVersion' -Message ($script:Strings.SchemaVersionMismatch -f $actualVersion, $expectedMajor) -Code 'ADSF.CFG.002'))
    }

    Test-ADSFConfigurationRule -Kind $Kind -Data $Data -Errors $errors -Warnings $warnings

    $dataTable = [ordered]@{
        Kind          = $Kind
        SchemaVersion = $actualVersion
    }
    if ($errors.Count -gt 0) {
        $message = $script:Strings.ValidationFailed -f $Kind, $errors.Count
        return (New-ADSFValidationResult -Name ('Configuration.{0}' -f $Kind) -Status 'Fail' -Message $message -Target $target -Errors $errors.ToArray() -Warnings $warnings.ToArray() -Code 'ADSF.CFG.002' -Data $dataTable)
    }
    if ($warnings.Count -gt 0) {
        $message = $script:Strings.ValidationWarnings -f $Kind, $warnings.Count
        return (New-ADSFValidationResult -Name ('Configuration.{0}' -f $Kind) -Status 'Warn' -Message $message -Target $target -Warnings $warnings.ToArray() -Data $dataTable)
    }
    $message = $script:Strings.ValidationPassed -f $Kind
    return (New-ADSFValidationResult -Name ('Configuration.{0}' -f $Kind) -Status 'Pass' -Message $message -Target $target -Data $dataTable)
}
