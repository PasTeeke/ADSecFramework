# Collection sysvol : partie fichiers des GPO (GPT), lue en lecture seule sous
# \\<domaine>\SYSVOL\<domaine>\Policies. Les mots de passe des préférences (cpassword) sont
# détectés, jamais copiés.

function ConvertFrom-ADSFSysvolByteArray {
    <#
    .SYNOPSIS
        Décode un fichier texte du SYSVOL : UTF-16 (GptTmpl.inf, scripts.ini), UTF-8, ou Latin-1 (GPT.INI).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()]
        [byte[]]$Bytes
    )

    if ($null -eq $Bytes -or $Bytes.Length -eq 0) {
        return ''
    }
    if ($Bytes.Length -ge 2 -and $Bytes[0] -eq 0xFF -and $Bytes[1] -eq 0xFE) {
        return [System.Text.Encoding]::Unicode.GetString($Bytes, 2, $Bytes.Length - 2)
    }
    if ($Bytes.Length -ge 2 -and $Bytes[0] -eq 0xFE -and $Bytes[1] -eq 0xFF) {
        return [System.Text.Encoding]::BigEndianUnicode.GetString($Bytes, 2, $Bytes.Length - 2)
    }
    if ($Bytes.Length -ge 3 -and $Bytes[0] -eq 0xEF -and $Bytes[1] -eq 0xBB -and $Bytes[2] -eq 0xBF) {
        return [System.Text.Encoding]::UTF8.GetString($Bytes, 3, $Bytes.Length - 3)
    }
    if ($Bytes.Length -ge 2 -and $Bytes[1] -eq 0) {
        return [System.Text.Encoding]::Unicode.GetString($Bytes)
    }
    return [System.Text.Encoding]::GetEncoding(28591).GetString($Bytes)
}

function ConvertFrom-ADSFIniText {
    <#
    .SYNOPSIS
        Lit un texte au format INI : table section -> table clé -> valeur (texte brut), clés triées.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [AllowEmptyString()]
        [string]$Text,

        [string[]]$Section
    )

    $raw = @{}
    $current = $null
    foreach ($line in ($Text -split "`r?`n")) {
        $trimmed = $line.Trim()
        if ($trimmed.Length -eq 0 -or $trimmed.StartsWith(';')) {
            continue
        }
        $header = [regex]::Match($trimmed, '^\[(?<name>[^\]]+)\]$')
        if ($header.Success) {
            $current = $header.Groups['name'].Value.Trim()
            if (-not $raw.ContainsKey($current)) {
                $raw[$current] = @{}
            }
            continue
        }
        if ($null -eq $current) {
            continue
        }
        $separator = $trimmed.IndexOf('=')
        if ($separator -lt 1) {
            continue
        }
        $raw[$current][$trimmed.Substring(0, $separator).Trim()] = $trimmed.Substring($separator + 1).Trim()
    }
    $result = [ordered]@{}
    foreach ($name in @(Get-ADSFSortedList -InputObject @($raw.Keys))) {
        if ($null -ne $Section -and @($Section) -notcontains $name) {
            continue
        }
        $values = [ordered]@{}
        foreach ($key in @(Get-ADSFSortedList -InputObject @($raw[$name].Keys))) {
            $values[$key] = $raw[$name][$key]
        }
        $result[$name] = $values
    }
    return $result
}

function Get-ADSFSysvolBytesSha256 {
    <#
    .SYNOPSIS
        Empreinte SHA-256 (hexadécimal minuscule) d'un contenu en octets.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [byte[]]$Bytes
    )

    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        return ([System.BitConverter]::ToString($sha.ComputeHash($Bytes)) -replace '-', '').ToLowerInvariant()
    }
    finally {
        $sha.Dispose()
    }
}

function Get-ADSFSysvolPolicyData {
    <#
    .SYNOPSIS
        Données d'un dossier de GPO du SYSVOL : version, modèle de sécurité, préférences, scripts.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State,

        [Parameter(Mandatory)]
        [string]$Guid,

        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [bool]$HasGroupPolicyContainer
    )

    $readErrors = [System.Collections.Generic.List[string]]::new()
    $files = @()
    try {
        $files = @(Get-ADSFSysvolChildItem -Path $Path -Recurse)
    }
    catch {
        $readErrors.Add(('{0} : {1}' -f $Path, $_.Exception.Message))
    }

    $prefix = $Path.TrimEnd([char[]]@('\', '/')).Length
    $byRelative = @{}
    foreach ($file in $files) {
        $relative = ([string]$file.FullName).Substring([math]::Min($prefix, ([string]$file.FullName).Length)).TrimStart([char[]]@('\', '/')).Replace('/', '\')
        $byRelative[$relative.ToLowerInvariant()] = @{ Relative = $relative; File = $file }
    }

    $gptVersion = $null
    $securityTemplate = $null
    $preferences = [System.Collections.Generic.List[object]]::new()
    $scripts = [System.Collections.Generic.List[object]]::new()

    foreach ($key in @(Get-ADSFSortedList -InputObject @($byRelative.Keys))) {
        $entry = $byRelative[$key]
        $isGpt = ($key -eq 'gpt.ini')
        $isTemplate = ($key -eq 'machine\microsoft\windows nt\secedit\gpttmpl.inf')
        $isScripts = ($key -match '^(machine|user)\\scripts\\(ps)?scripts\.ini$')
        $isPreference = ($key -match '^(machine|user)\\preferences\\[^\\]+\\(groups|services|scheduledtasks|datasources|drives|printers)\.xml$')
        if (-not ($isGpt -or $isTemplate -or $isScripts -or $isPreference)) {
            continue
        }
        try {
            $bytes = Read-ADSFSysvolFile -Path ([string]$entry.File.FullName)
        }
        catch {
            $readErrors.Add(('{0} : {1}' -f $entry.Relative, $_.Exception.Message))
            continue
        }
        $text = ConvertFrom-ADSFSysvolByteArray -Bytes $bytes
        if ($isGpt) {
            $match = [regex]::Match($text, '(?im)^\s*Version\s*=\s*(?<v>\d+)')
            if ($match.Success) {
                $gptVersion = [long]$match.Groups['v'].Value
            }
        }
        elseif ($isTemplate) {
            $securityTemplate = ConvertFrom-ADSFIniText -Text $text -Section $script:SecurityTemplateSections
        }
        elseif ($isScripts) {
            $scope = 'Machine'
            if ($key.StartsWith('user')) {
                $scope = 'User'
            }
            $ini = ConvertFrom-ADSFIniText -Text $text
            foreach ($kind in $ini.Keys) {
                foreach ($name in $ini[$kind].Keys) {
                    $line = [regex]::Match([string]$name, '^(?<order>\d+)CmdLine$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                    if ($line.Success) {
                        $scripts.Add([ordered]@{ Scope = $scope; Kind = [string]$kind; Order = [int]$line.Groups['order'].Value; Command = [string]$ini[$kind][$name] })
                    }
                }
            }
        }
        else {
            $preferences.Add([ordered]@{
                    File         = $entry.Relative
                    Kind         = (@($entry.Relative -split '\\')[-1] -replace '\.xml$', '')
                    Size         = $bytes.Length
                    Sha256       = Get-ADSFSysvolBytesSha256 -Bytes $bytes
                    HasCpassword = [regex]::IsMatch($text, '(?i)\bcpassword\s*=\s*"[^"]+"')
                })
        }
    }
    if ($readErrors.Count -gt 0) {
        $State.Partial = $script:Strings.SysvolReadErrors -f $readErrors.Count
    }
    $userVersion = $null
    $computerVersion = $null
    if ($null -ne $gptVersion) {
        $userVersion = [int](($gptVersion -shr 16) -band 0xFFFF)
        $computerVersion = [int]($gptVersion -band 0xFFFF)
    }
    $sortedScripts = @($scripts.ToArray() | Sort-Object -Property { $_.Scope }, { $_.Kind }, { $_.Order })
    return [ordered]@{
        Guid                    = $Guid
        Path                    = $Path
        FolderExists            = $true
        HasGroupPolicyContainer = $HasGroupPolicyContainer
        FileCount               = $files.Count
        GptVersion              = $gptVersion
        UserVersion             = $userVersion
        ComputerVersion         = $computerVersion
        SecurityTemplate        = $securityTemplate
        Preferences             = @($preferences.ToArray())
        Scripts                 = $sortedScripts
        ReadErrors              = @($readErrors.ToArray())
    }
}

function Get-ADSFSysvolCollectionRecord {
    <#
    .SYNOPSIS
        Collection sysvol : un enregistrement SysvolPolicy par GPO, dans l'annuaire ou dans le SYSVOL.
    .DESCRIPTION
        Un dossier sans conteneur dans l'annuaire est un GPT orphelin (HasGroupPolicyContainer
        faux) ; un conteneur sans dossier donne FolderExists faux. Le partage est lu avec
        l'identité du processus : hors domaine, ouvrez la session avec runas /netonly.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$State
    )

    $root = '\\{0}\SYSVOL\{0}\Policies' -f $State.Domain
    $containers = @{}
    foreach ($gpo in Get-ADSFInventoryObject -SearchBase ('CN=Policies,CN=System,{0}' -f $State.DomainDN) -SearchScope OneLevel -LDAPFilter '(objectClass=groupPolicyContainer)' -Properties @('objectGUID') -Server $State.Server) {
        $containers[([string](Get-ADSFRawValue -InputObject $gpo -Name 'Name')).ToUpperInvariant()] = $true
    }
    if (-not (Test-ADSFSysvolPath -Path $root)) {
        throw ($script:Strings.SysvolUnreachable -f $root)
    }
    $seen = @{}
    foreach ($folder in Get-ADSFSysvolChildItem -Path $root -Directory) {
        $guid = ([string]$folder.Name).ToUpperInvariant()
        if ($guid -notmatch '^\{[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}\}$') {
            continue
        }
        $seen[$guid] = $true
        $data = Get-ADSFSysvolPolicyData -State $State -Guid $guid -Path ([string]$folder.FullName) -HasGroupPolicyContainer ($containers.ContainsKey($guid))
        New-ADSFInventoryRecord -State $State -Type 'SysvolPolicy' -Id $guid -Data $data
    }
    foreach ($guid in @(Get-ADSFSortedList -InputObject @($containers.Keys))) {
        if ($seen.ContainsKey($guid)) {
            continue
        }
        New-ADSFInventoryRecord -State $State -Type 'SysvolPolicy' -Id $guid -Data ([ordered]@{
                Guid                    = $guid
                Path                    = ('{0}\{1}' -f $root, $guid)
                FolderExists            = $false
                HasGroupPolicyContainer = $true
                FileCount               = 0
                GptVersion              = $null
                UserVersion             = $null
                ComputerVersion         = $null
                SecurityTemplate        = $null
                Preferences             = @()
                Scripts                 = @()
                ReadErrors              = @()
            })
    }
}
