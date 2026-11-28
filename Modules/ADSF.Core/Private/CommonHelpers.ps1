# Fonctions utilitaires internes d'ADSF.Core.

function Test-ADSFWindowsPlatform {
    <#
    .SYNOPSIS
        Indique si le processus tourne sous Windows (compatible PowerShell 5.1 et 7).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    return ([System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT)
}

function Get-ADSFUtcTimestamp {
    <#
    .SYNOPSIS
        Horodatage UTC au format canonique d'ADSF : yyyy-MM-ddTHH:mm:ss.fffZ.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [datetime]$Date = [datetime]::UtcNow
    )

    return $Date.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ', [System.Globalization.CultureInfo]::InvariantCulture)
}

function Get-ADSFSha256Hex {
    <#
    .SYNOPSIS
        Empreinte SHA-256 (hexadécimal minuscule) d'une chaîne encodée en UTF-8 ou d'un fichier.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Text')]
    [OutputType([string])]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Text')]
        [AllowEmptyString()]
        [string]$Text,

        [Parameter(Mandatory, ParameterSetName = 'File')]
        [string]$Path
    )

    if ($PSCmdlet.ParameterSetName -eq 'File') {
        return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hash = $sha.ComputeHash($script:Utf8NoBom.GetBytes($Text))
        return ([System.BitConverter]::ToString($hash) -replace '-', '').ToLowerInvariant()
    }
    finally {
        $sha.Dispose()
    }
}

function New-ADSFIdentifier {
    <#
    .SYNOPSIS
        Identifiant horodaté : <Prefixe>-aaaaMMjj-HHmmss-xxxx (UTC, 4 caractères hexadécimaux aléatoires).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit une chaîne en mémoire.')]
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('RUN', 'PLN')]
        [string]$Prefix
    )

    $stamp = [datetime]::UtcNow.ToString('yyyyMMdd-HHmmss', [System.Globalization.CultureInfo]::InvariantCulture)
    $random = [guid]::NewGuid().ToString('N').Substring(0, 4)
    return '{0}-{1}-{2}' -f $Prefix, $stamp, $random
}

function Test-ADSFPathWithin {
    <#
    .SYNOPSIS
        Indique si un chemin est strictement contenu dans un dossier racine.
    .DESCRIPTION
        Compare les chemins absolus normalisés, racine suivie d'un séparateur, sans tenir
        compte de la casse sous Windows. Un chemin égal à la racine n'est pas « contenu ».
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Root
    )

    $separators = [char[]]@([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $fullPath = [System.IO.Path]::GetFullPath($Path).TrimEnd($separators)
    $fullRoot = [System.IO.Path]::GetFullPath($Root).TrimEnd($separators) + [System.IO.Path]::DirectorySeparatorChar
    $comparison = [System.StringComparison]::Ordinal
    if (Test-ADSFWindowsPlatform) {
        $comparison = [System.StringComparison]::OrdinalIgnoreCase
    }
    return $fullPath.StartsWith($fullRoot, $comparison)
}

function Write-ADSFJsonFile {
    <#
    .SYNOPSIS
        Écrit un objet en JSON (UTF-8 sans BOM).
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Utilisée uniquement par des fonctions publiques qui portent déjà ShouldProcess.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$InputObject,

        [int]$Depth = 12
    )

    $json = ConvertTo-Json -InputObject $InputObject -Depth $Depth
    [System.IO.File]::WriteAllText($Path, $json, $script:Utf8NoBom)
}

function Get-ADSFDomainModeRank {
    <#
    .SYNOPSIS
        Rang d'un niveau fonctionnel de domaine (Windows2016Domain...), -1 s'il est inconnu.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [AllowEmptyString()]
        [AllowNull()]
        [string]$Mode
    )

    if ([string]::IsNullOrEmpty($Mode)) {
        return -1
    }
    for ($index = 0; $index -lt $script:DomainModeOrder.Count; $index++) {
        if ([string]::Equals($script:DomainModeOrder[$index], $Mode, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $index
        }
    }
    return -1
}

function Test-ADSFTcpPort {
    <#
    .SYNOPSIS
        Teste l'ouverture d'un port TCP avec un délai maximal.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string]$HostName,

        [Parameter(Mandatory)]
        [ValidateRange(1, 65535)]
        [int]$Port,

        [ValidateRange(100, 60000)]
        [int]$TimeoutMilliseconds = 3000
    )

    $client = New-Object -TypeName System.Net.Sockets.TcpClient
    try {
        $task = $client.ConnectAsync($HostName, $Port)
        $completed = $task.Wait($TimeoutMilliseconds)
        return ($completed -and $client.Connected)
    }
    catch {
        return $false
    }
    finally {
        $client.Dispose()
    }
}

function Get-ADSFOptionalProperty {
    <#
    .SYNOPSIS
        Valeur d'une propriété facultative d'un objet, ou $null si elle n'existe pas (compatible StrictMode).
    #>
    [CmdletBinding()]
    param(
        [AllowNull()]
        [object]$InputObject,

        [Parameter(Mandatory)]
        [string]$Name
    )

    if ($null -eq $InputObject) {
        return $null
    }
    if ($InputObject -is [System.Collections.IDictionary]) {
        return $InputObject[$Name]
    }
    $property = $InputObject.PSObject.Properties[$Name]
    if ($null -eq $property) {
        return $null
    }
    return $property.Value
}

function ConvertTo-ADSFLdapFilterValue {
    <#
    .SYNOPSIS
        Échappe une valeur pour l'insérer dans un filtre LDAP (RFC 4515).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Value
    )

    $builder = New-Object -TypeName System.Text.StringBuilder
    foreach ($character in $Value.ToCharArray()) {
        switch ($character) {
            '\' { $null = $builder.Append('\5c') }
            '*' { $null = $builder.Append('\2a') }
            '(' { $null = $builder.Append('\28') }
            ')' { $null = $builder.Append('\29') }
            ([char]0) { $null = $builder.Append('\00') }
            default { $null = $builder.Append($character) }
        }
    }
    return $builder.ToString()
}
