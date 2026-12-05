function Get-ADSFSchema {
    <#
    .SYNOPSIS
        Charge (avec cache) le schéma .psd1 d'un type de fichier de configuration.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Settings', 'ClientProfile', 'TierModel', 'Exceptions', 'Tier0Assets', 'SnapshotManifest', 'SnapshotRecord', 'Rule', 'Finding')]
        [string]$Kind
    )

    if ($script:SchemaCache.ContainsKey($Kind)) {
        return $script:SchemaCache[$Kind]
    }
    $path = Join-Path -Path $script:SchemaPath -ChildPath ('{0}.schema.psd1' -f $Kind)
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        $record = New-ADSFErrorRecord -Code 'ADSF.CFG.004' -MessageData @($Kind) -TargetObject $path
        $PSCmdlet.ThrowTerminatingError($record)
    }
    $schema = Import-PowerShellDataFile -LiteralPath $path
    $script:SchemaCache[$Kind] = $schema
    return $schema
}
