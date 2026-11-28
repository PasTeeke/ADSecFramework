function Get-ADSFSnapshot {
    <#
    .SYNOPSIS
        Relit un instantané d'annuaire, après contrôle de son intégrité.
    .DESCRIPTION
        Vérifie d'abord l'instantané avec Test-ADSFSnapshotIntegrity : s'il a été modifié,
        lève ADSF.COL.005 et ne renvoie rien. Renvoie ensuite les enregistrements, un objet
        ADSF.SnapshotRecord (Type, Id, Data) par ligne, filtrés par type si demandé ; ou, avec
        -Manifest, le seul manifeste. Les horodatages restent du texte UTC
        (yyyy-MM-ddTHH:mm:ss.fffZ) sous Windows PowerShell 5.1 comme sous PowerShell 7.
    .PARAMETER Path
        Dossier de session, manifeste snapshot.json ou fichier snapshot.ndjson. Par défaut,
        dossier de la session ouverte.
    .PARAMETER Type
        Ne renvoie que les enregistrements de ces types (User, Group, Acl...).
    .PARAMETER Manifest
        Renvoie le manifeste au lieu des enregistrements.
    .PARAMETER SkipIntegrityCheck
        Lit sans contrôle d'intégrité, par exemple pour examiner un instantané altéré.
    .EXAMPLE
        Get-ADSFSnapshot -Type 'User' | Where-Object { $_.Data.UacFlags -contains 'DONT_REQ_PREAUTH' }
    .EXAMPLE
        Get-ADSFSnapshot -Path .\RUN-20261128-101500-1a2b -Manifest
    .OUTPUTS
        ADSF.SnapshotRecord, ou ADSF.SnapshotManifest avec -Manifest.
    #>
    [CmdletBinding()]
    [OutputType('ADSF.SnapshotRecord', 'ADSF.SnapshotManifest')]
    param(
        [Parameter(Position = 0)]
        [string]$Path,

        [string[]]$Type,

        [switch]$Manifest,

        [switch]$SkipIntegrityCheck
    )

    $manifestPath = Resolve-ADSFSnapshotManifestPath -Path $Path
    if ($null -eq $manifestPath) {
        $record = New-ADSFErrorRecord -Code 'ADSF.CORE.003'
        $PSCmdlet.ThrowTerminatingError($record)
    }
    $content = Read-ADSFSnapshotManifest -Path $manifestPath

    if (-not $SkipIntegrityCheck) {
        $check = Test-ADSFSnapshotIntegrity -Path $manifestPath
        if ($check.Status -eq 'Fail') {
            $details = @($check.Errors | ForEach-Object -Process { $_.Message }) -join ' '
            $record = New-ADSFErrorRecord -Code 'ADSF.COL.005' -MessageData @($manifestPath, $details) -TargetObject $check
            $PSCmdlet.ThrowTerminatingError($record)
        }
    }

    if ($Manifest) {
        $content.PSObject.TypeNames.Insert(0, 'ADSF.SnapshotManifest')
        $content | Add-Member -MemberType NoteProperty -Name 'ManifestPath' -Value $manifestPath -Force
        return $content
    }

    $dataPath = Join-Path -Path (Split-Path -Path $manifestPath -Parent) -ChildPath ([System.IO.Path]::GetFileName([string]$content.DataFile))
    $reader = New-Object -TypeName System.IO.StreamReader -ArgumentList $dataPath, $script:Utf8NoBom
    try {
        while ($null -ne ($line = $reader.ReadLine())) {
            if ([string]::IsNullOrWhiteSpace($line)) {
                continue
            }
            $item = Restore-ADSFSnapshotText -InputObject ($line | ConvertFrom-Json)
            if ($null -ne $Type -and @($Type) -notcontains [string]$item.Type) {
                continue
            }
            $item.PSObject.TypeNames.Insert(0, 'ADSF.SnapshotRecord')
            $item
        }
    }
    finally {
        $reader.Dispose()
    }
}
