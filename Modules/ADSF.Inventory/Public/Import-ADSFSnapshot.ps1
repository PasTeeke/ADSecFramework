function Import-ADSFSnapshot {
    <#
    .SYNOPSIS
        Relit un snapshot, après contrôle de ses empreintes et de son schéma.
    .DESCRIPTION
        Vérifie d'abord le snapshot avec Test-ADSFSnapshot : s'il a été modifié ou s'il n'est
        pas conforme au schéma, lève ADSF.INV.003 et ne renvoie rien. Renvoie ensuite les
        enregistrements des collections demandées, un objet ADSF.SnapshotRecord (Type, Id,
        Forest, Domain, Data) par ligne, collection après collection ; ou, avec -Manifest, le
        seul manifeste. Les horodatages restent du texte UTC (yyyy-MM-ddTHH:mm:ss.fffZ) sous
        Windows PowerShell 5.1 comme sous PowerShell 7.
    .PARAMETER Path
        Dossier du snapshot ou son manifest.json. Par défaut, le dernier snapshot de la
        session ouverte.
    .PARAMETER Collection
        Ne renvoie que ces collections (users, groups, acls...).
    .PARAMETER Manifest
        Renvoie le manifeste au lieu des enregistrements.
    .PARAMETER SkipIntegrityCheck
        Lit sans contrôle, par exemple pour examiner un snapshot altéré.
    .EXAMPLE
        Import-ADSFSnapshot -Collection 'users' | Where-Object { $_.Data.UacFlags -contains 'DONT_REQ_PREAUTH' }
    .EXAMPLE
        Import-ADSFSnapshot -Path .\Snapshot\SNP-20261128-101530-9f3c -Manifest
    .OUTPUTS
        ADSF.SnapshotRecord, ou ADSF.SnapshotManifest avec -Manifest.
    #>
    [CmdletBinding()]
    [OutputType('ADSF.SnapshotRecord', 'ADSF.SnapshotManifest')]
    param(
        [Parameter(Position = 0)]
        [string]$Path,

        [ValidateSet('topology', 'trusts', 'passwordpolicies', 'ous', 'users', 'computers', 'groups', 'serviceaccounts',
            'gpos', 'gpolinks', 'sysvol', 'acls', 'permissions', 'tier0hints')]
        [string[]]$Collection,

        [switch]$Manifest,

        [switch]$SkipIntegrityCheck
    )

    $manifestPath = Resolve-ADSFSnapshotManifestPath -Path $Path
    if ($null -eq $manifestPath) {
        $record = New-ADSFErrorRecord -Code 'ADSF.INV.002' -MessageData @($script:Strings.NoSessionSnapshot)
        $PSCmdlet.ThrowTerminatingError($record)
    }
    # Sans try, une erreur levée par une autre fonction ne terminerait que l'instruction.
    try {
        $content = Read-ADSFSnapshotManifest -Path $manifestPath
        $check = $null
        if (-not $SkipIntegrityCheck) {
            $check = Test-ADSFSnapshot -Path $manifestPath
        }
    }
    catch {
        $PSCmdlet.ThrowTerminatingError($_)
    }

    if (-not $SkipIntegrityCheck) {
        if ($check.Status -eq 'Fail') {
            $details = @($check.Errors | Select-Object -First 5 | ForEach-Object -Process { $_.Message }) -join ' '
            $record = New-ADSFErrorRecord -Code 'ADSF.INV.003' -MessageData @($manifestPath, $details) -TargetObject $check
            $PSCmdlet.ThrowTerminatingError($record)
        }
    }

    if ($Manifest) {
        $content.PSObject.TypeNames.Insert(0, 'ADSF.SnapshotManifest')
        $content | Add-Member -MemberType NoteProperty -Name 'ManifestPath' -Value $manifestPath -Force
        return $content
    }

    $folder = Split-Path -Path $manifestPath -Parent
    foreach ($entry in @($content.Collections)) {
        if (([string]$entry.Status -ne 'Collected' -and [string]$entry.Status -ne 'Partial') -or [string]::IsNullOrEmpty([string]$entry.File)) {
            continue
        }
        if ($null -ne $Collection -and @($Collection) -notcontains [string]$entry.Name) {
            continue
        }
        $dataPath = Join-Path -Path $folder -ChildPath ([System.IO.Path]::GetFileName([string]$entry.File))
        $reader = New-Object -TypeName System.IO.StreamReader -ArgumentList $dataPath, $script:Utf8NoBom
        try {
            while ($null -ne ($line = $reader.ReadLine())) {
                if ([string]::IsNullOrWhiteSpace($line)) {
                    continue
                }
                $item = Restore-ADSFSnapshotText -InputObject ($line | ConvertFrom-Json)
                $item.PSObject.TypeNames.Insert(0, 'ADSF.SnapshotRecord')
                $item
            }
        }
        finally {
            $reader.Dispose()
        }
    }
}
