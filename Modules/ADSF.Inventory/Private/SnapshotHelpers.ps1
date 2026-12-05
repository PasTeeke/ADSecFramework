# Écriture et relecture des snapshots : dossier <RunId>\Snapshot\<SnapshotId>\ contenant un
# fichier NDJSON par collection (lignes triées par type puis par Id) et manifest.json.

function Get-ADSFFileSha256 {
    <#
    .SYNOPSIS
        Empreinte SHA-256 (hexadécimal minuscule) d'un fichier.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function New-ADSFSnapshotId {
    <#
    .SYNOPSIS
        Identifiant de snapshot : SNP-aaaaMMjj-HHmmss-xxxx (UTC, 4 caractères hexadécimaux aléatoires).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit une chaîne en mémoire.')]
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $stamp = [datetime]::UtcNow.ToString('yyyyMMdd-HHmmss', [System.Globalization.CultureInfo]::InvariantCulture)
    $random = [guid]::NewGuid().ToString('N').Substring(0, 4)
    return 'SNP-{0}-{1}' -f $stamp, $random
}

function Write-ADSFCollectionFile {
    <#
    .SYNOPSIS
        Écrit les enregistrements d'une collection en NDJSON (UTF-8 sans BOM, fins de ligne LF), triés par type puis par Id.
    .DESCRIPTION
        Le tri ordinal rend le fichier reproductible : deux collectes d'un annuaire inchangé
        donnent le même contenu. Renvoie le nombre de lignes, les comptes par type et l'empreinte.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Records
    )

    # Tri par clé « type, caractère nul, Id » ; Array.Sort(clés, éléments) ne trie pas les
    # éléments une fois appelé depuis PowerShell : tri d'une liste par comparaison ordinale.
    $entries = [System.Collections.Generic.List[object]]::new()
    foreach ($record in $Records) {
        $entries.Add([pscustomobject]@{ Key = ('{0}{1}{2}' -f [string]$record.Type, [char]0, [string]$record.Id); Record = $record })
    }
    $entries.Sort([System.Comparison[object]] { param($left, $right) [string]::CompareOrdinal($left.Key, $right.Key) })
    $items = @($entries | ForEach-Object -Process { $_.Record })
    $types = [ordered]@{}
    $writer = New-Object -TypeName System.IO.StreamWriter -ArgumentList $Path, $false, $script:Utf8NoBom
    $writer.NewLine = "`n"
    try {
        foreach ($item in $items) {
            $writer.WriteLine((ConvertTo-Json -InputObject $item -Compress -Depth 10))
            $type = [string]$item.Type
            if ($types.Contains($type)) { $types[$type]++ } else { $types[$type] = 1 }
        }
    }
    finally {
        $writer.Dispose()
    }
    $sortedTypes = [ordered]@{}
    foreach ($type in @(Get-ADSFSortedList -InputObject @($types.Keys))) {
        $sortedTypes[$type] = $types[$type]
    }
    return @{ Count = $items.Count; Types = $sortedTypes; Sha256 = (Get-ADSFFileSha256 -Path $Path) }
}

function Write-ADSFInventoryJsonFile {
    <#
    .SYNOPSIS
        Écrit un objet en JSON indenté (UTF-8 sans BOM).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$InputObject
    )

    $json = ConvertTo-Json -InputObject $InputObject -Depth 8
    [System.IO.File]::WriteAllText($Path, $json, $script:Utf8NoBom)
}

function ConvertTo-ADSFHashtable {
    <#
    .SYNOPSIS
        Convertit un objet relu depuis JSON en tables ordonnées, pour la validation par schéma.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [AllowNull()]
        [object]$InputObject
    )

    if ($null -eq $InputObject) {
        return $null
    }
    if ($InputObject -is [string] -or $InputObject.GetType().IsValueType) {
        return $InputObject
    }
    if ($InputObject -is [System.Collections.IDictionary]) {
        $table = [ordered]@{}
        foreach ($key in $InputObject.Keys) {
            $table[[string]$key] = ConvertTo-ADSFHashtable -InputObject $InputObject[$key]
        }
        return $table
    }
    if ($InputObject.GetType().FullName -eq 'System.Management.Automation.PSCustomObject') {
        $table = [ordered]@{}
        foreach ($property in $InputObject.PSObject.Properties) {
            $table[$property.Name] = ConvertTo-ADSFHashtable -InputObject $property.Value
        }
        return $table
    }
    if ($InputObject -is [System.Collections.IEnumerable]) {
        $items = [System.Collections.Generic.List[object]]::new()
        foreach ($item in $InputObject) {
            $items.Add((ConvertTo-ADSFHashtable -InputObject $item))
        }
        return , $items.ToArray()
    }
    return $InputObject
}

function Get-ADSFSessionSnapshotRoot {
    <#
    .SYNOPSIS
        Dossier des snapshots de la session ouverte (<RunId>\Snapshot), $null sans session.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $context = Get-ADSFContext -ErrorAction SilentlyContinue
    if ($null -eq $context -or [string]::IsNullOrEmpty([string]$context.OutputPath)) {
        return $null
    }
    return (Join-Path -Path ([string]$context.OutputPath) -ChildPath $script:SnapshotFolderName)
}

function Resolve-ADSFSnapshotManifestPath {
    <#
    .SYNOPSIS
        Chemin du manifeste : dossier du snapshot, manifest.json, ou dernier snapshot de la session ouverte.
    .DESCRIPTION
        Sans chemin, prend le snapshot le plus récent (manifeste écrit en dernier) du dossier
        Snapshot de la session. Renvoie $null si rien n'est trouvé.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string]$Path
    )

    if ([string]::IsNullOrEmpty($Path)) {
        $root = Get-ADSFSessionSnapshotRoot
        if ($null -eq $root -or -not (Test-Path -LiteralPath $root -PathType Container)) {
            return $null
        }
        # Le plus récent : date d'écriture du manifeste (l'identifiant n'a qu'une précision à la
        # seconde), puis identifiant pour départager.
        $candidates = @(Get-ChildItem -LiteralPath $root -Directory | Where-Object -FilterScript { $_.Name -match '^SNP-' } | ForEach-Object -Process {
                $manifest = Join-Path -Path $_.FullName -ChildPath $script:ManifestFileName
                $ticks = [long]0
                if (Test-Path -LiteralPath $manifest -PathType Leaf) {
                    $ticks = (Get-Item -LiteralPath $manifest).LastWriteTimeUtc.Ticks
                }
                [pscustomobject]@{ Key = ('{0:D20}|{1}' -f $ticks, $_.Name); Name = $_.Name }
            })
        if ($candidates.Count -eq 0) {
            return $null
        }
        $keys = [string[]]@($candidates | ForEach-Object -Process { $_.Key })
        $names = [string[]]@($candidates | ForEach-Object -Process { $_.Name })
        [System.Array]::Sort($keys, $names, [System.StringComparer]::Ordinal)
        return (Join-Path -Path (Join-Path -Path $root -ChildPath $names[-1]) -ChildPath $script:ManifestFileName)
    }
    $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    if (Test-Path -LiteralPath $fullPath -PathType Container) {
        return (Join-Path -Path $fullPath -ChildPath $script:ManifestFileName)
    }
    return $fullPath
}

function Read-ADSFSnapshotManifest {
    <#
    .SYNOPSIS
        Lit un manifeste de snapshot ; lève ADSF.INV.002 s'il manque, ADSF.INV.004 s'il est illisible.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        $record = New-ADSFErrorRecord -Code 'ADSF.INV.002' -MessageData @($Path) -TargetObject $Path
        $PSCmdlet.ThrowTerminatingError($record)
    }
    try {
        $manifest = Restore-ADSFSnapshotText -InputObject ([System.IO.File]::ReadAllText($Path, $script:Utf8NoBom) | ConvertFrom-Json -ErrorAction Stop)
        foreach ($required in @('SchemaVersion', 'SnapshotId', 'Collections')) {
            if ($null -eq $manifest.PSObject.Properties[$required]) {
                throw ($required)
            }
        }
    }
    catch {
        $record = New-ADSFErrorRecord -Code 'ADSF.INV.004' -MessageData @($Path, $_.Exception.Message) -TargetObject $Path -Exception $_.Exception
        $PSCmdlet.ThrowTerminatingError($record)
    }
    return $manifest
}
