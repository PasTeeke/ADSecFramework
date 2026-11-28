# Fonctions internes des sessions de mission.

function Get-ADSFPrivilegedSidMap {
    <#
    .SYNOPSIS
        Table SID -> clé de libellé des identités privilégiées, construite à partir des SID de domaine.
    .DESCRIPTION
        Les groupes de niveau forêt (Schema Admins 518, Enterprise Admins 519, Enterprise Key
        Admins 527) utilisent le SID du domaine racine de la forêt. Les libellés français sont
        dans le fichier de chaînes (PrivilegedLabels) : aucun nom de groupe n'est codé en dur.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [string]$DomainSid,

        [string]$ForestRootDomainSid
    )

    if ([string]::IsNullOrEmpty($ForestRootDomainSid)) {
        $ForestRootDomainSid = $DomainSid
    }
    return @{
        ('{0}-500' -f $DomainSid)           = 'D-500'
        ('{0}-512' -f $DomainSid)           = 'D-512'
        ('{0}-518' -f $ForestRootDomainSid) = 'F-518'
        ('{0}-519' -f $ForestRootDomainSid) = 'F-519'
        ('{0}-520' -f $DomainSid)           = 'D-520'
        ('{0}-526' -f $DomainSid)           = 'D-526'
        ('{0}-527' -f $ForestRootDomainSid) = 'F-527'
        'S-1-5-32-544'                      = 'B-544'
        'S-1-5-32-548'                      = 'B-548'
        'S-1-5-32-549'                      = 'B-549'
        'S-1-5-32-550'                      = 'B-550'
        'S-1-5-32-551'                      = 'B-551'
    }
}

function Resolve-ADSFExecutionAccountName {
    <#
    .SYNOPSIS
        Détermine le nom du compte utilisé pour les accès à l'annuaire.
    .DESCRIPTION
        Avec -Credential : le nom d'utilisateur des identifiants.
        Sinon, sous Windows : l'identité courante, si son domaine NetBIOS est celui du domaine cible.
        Sinon (session runas /netonly, machine hors domaine, autre plateforme) : $null.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()]
        [pscredential]$Credential,

        [string]$DomainNetBIOSName
    )

    if ($null -ne $Credential -and $Credential -ne [pscredential]::Empty) {
        return $Credential.UserName
    }
    if (-not (Test-ADSFWindowsPlatform)) {
        return $null
    }
    try {
        $identityName = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
    }
    catch {
        return $null
    }
    $parts = $identityName -split '\\'
    if ($parts.Count -eq 2 -and [string]::Equals($parts[0], $DomainNetBIOSName, [System.StringComparison]::OrdinalIgnoreCase)) {
        return $identityName
    }
    return $null
}

function Add-ADSFCheckResult {
    <#
    .SYNOPSIS
        Ajoute un résultat de contrôle à la liste et le journalise (Pass = Info, Warn = Warning, Fail = Error).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]]$Checks,

        [Parameter(Mandatory)]
        [psobject]$Result
    )

    $Checks.Add($Result)
    $level = 'Info'
    if ($Result.Status -eq 'Warn') {
        $level = 'Warning'
        Write-Warning -Message $Result.Message
    }
    elseif ($Result.Status -eq 'Fail') {
        $level = 'Error'
    }
    else {
        Write-Verbose -Message $Result.Message
    }
    $data = [ordered]@{
        Check  = $Result.Name
        Status = $Result.Status
        Code   = $Result.Code
    }
    Write-ADSFLog -Level $level -Module 'ADSF.Core' -Action 'Mission.Check' -Message $Result.Message -Target $Result.Target -Data $data
}

function Get-ADSFOpenRunFolder {
    <#
    .SYNOPSIS
        Liste les dossiers de session d'une mission restés ouverts (session.json avec Closed = false).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$MissionPath,

        [string]$ExcludeRunId
    )

    if (-not (Test-Path -LiteralPath $MissionPath -PathType Container)) {
        return
    }
    foreach ($folder in @(Get-ChildItem -LiteralPath $MissionPath -Directory -ErrorAction SilentlyContinue)) {
        if ($folder.Name -eq $ExcludeRunId) {
            continue
        }
        $sessionFile = Join-Path -Path $folder.FullName -ChildPath 'session.json'
        if (-not (Test-Path -LiteralPath $sessionFile -PathType Leaf)) {
            continue
        }
        try {
            $session = [System.IO.File]::ReadAllText($sessionFile, $script:Utf8NoBom) | ConvertFrom-Json -ErrorAction Stop
            if (-not [bool]$session.Closed) {
                $folder.Name
            }
        }
        catch {
            $folder.Name
        }
    }
}
