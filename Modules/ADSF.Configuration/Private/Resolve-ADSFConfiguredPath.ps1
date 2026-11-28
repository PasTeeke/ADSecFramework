function Resolve-ADSFConfiguredPath {
    <#
    .SYNOPSIS
        Résout un chemin de configuration : variables %VAR%, séparateurs, chemin absolu.
    .DESCRIPTION
        Hors Windows, %ProgramData% n'existe pas : il est remplacé par le dossier
        CommonApplicationData de la plateforme, et les barres obliques inverses sont converties.
        Un chemin relatif est résolu par rapport à -BasePath, ou au dossier courant.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [string]$BasePath
    )

    $expanded = [System.Environment]::ExpandEnvironmentVariables($Path)
    $onWindows = ([System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT)
    if (-not $onWindows) {
        if ($expanded -match '%ProgramData%') {
            $commonData = [System.Environment]::GetFolderPath([System.Environment+SpecialFolder]::CommonApplicationData)
            $expanded = [regex]::Replace($expanded, '%ProgramData%', $commonData.Replace('$', '$$'), [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        }
        $expanded = $expanded.Replace('\', '/')
    }

    if (-not [System.IO.Path]::IsPathRooted($expanded)) {
        if ([string]::IsNullOrEmpty($BasePath)) {
            $BasePath = $ExecutionContext.SessionState.Path.CurrentFileSystemLocation.ProviderPath
        }
        $expanded = Join-Path -Path $BasePath -ChildPath $expanded
    }
    return [System.IO.Path]::GetFullPath($expanded)
}
