function Get-ADSFSetting {
    <#
    .SYNOPSIS
        Renvoie les paramètres globaux effectifs d'ADSecFramework.
    .DESCRIPTION
        Part des valeurs par défaut du module, puis applique le fichier ADSF.Settings.psd1
        trouvé dans cet ordre :
          1. paramètre -Path ;
          2. variable d'environnement ADSF_SETTINGS_PATH ;
          3. %ProgramData%\ADSecFramework\ADSF.Settings.psd1.
        Le fichier est validé contre le schéma Settings avant d'être appliqué. Les chemins
        (OutputRoot, ProfilesPath) sont résolus en chemins absolus ; hors Windows,
        %ProgramData% est remplacé par le dossier de données communes de la plateforme.
        Les paramètres utilisateur ne sont jamais rangés dans le dossier du framework, dont
        l'intégrité est contrôlée.
    .PARAMETER Path
        Chemin explicite du fichier de paramètres.
    .EXAMPLE
        Get-ADSFSetting
    .EXAMPLE
        Get-ADSFSetting -Path 'D:\Missions\ADSF.Settings.psd1'
    .OUTPUTS
        ADSF.Settings
    #>
    [CmdletBinding()]
    [OutputType('ADSF.Settings')]
    param(
        [string]$Path
    )

    $defaults = Import-PowerShellDataFile -LiteralPath (Join-Path -Path $script:DataPath -ChildPath 'Settings.Default.psd1')

    $source = $null
    if (-not [string]::IsNullOrEmpty($Path)) {
        $source = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            $record = New-ADSFErrorRecord -Code 'ADSF.CFG.001' -MessageData @($source) -TargetObject $source
            $PSCmdlet.ThrowTerminatingError($record)
        }
    }
    elseif (-not [string]::IsNullOrEmpty($env:ADSF_SETTINGS_PATH) -and (Test-Path -LiteralPath $env:ADSF_SETTINGS_PATH -PathType Leaf)) {
        $source = [System.IO.Path]::GetFullPath($env:ADSF_SETTINGS_PATH)
    }
    else {
        $defaultPath = Resolve-ADSFConfiguredPath -Path '%ProgramData%\ADSecFramework\ADSF.Settings.psd1'
        if (Test-Path -LiteralPath $defaultPath -PathType Leaf) {
            $source = $defaultPath
        }
    }

    $effective = $defaults
    if ($null -ne $source) {
        $validation = Test-ADSFConfiguration -Path $source -Kind 'Settings'
        if (-not $validation.Valid) {
            $details = ($validation.Errors | ForEach-Object -Process { '{0} : {1}' -f $_.Path, $_.Message }) -join $script:Strings.IssueSeparator
            $record = New-ADSFErrorRecord -Code 'ADSF.CFG.002' -MessageData @($source, @($validation.Errors).Count, $details) -TargetObject $validation
            $PSCmdlet.ThrowTerminatingError($record)
        }
        $fileData = Import-PowerShellDataFile -LiteralPath $source
        $effective = Merge-ADSFHashtable -Base $defaults -Override $fileData
        Write-Verbose -Message ($script:Strings.SettingsSource -f $source)
    }
    else {
        Write-Verbose -Message $script:Strings.SettingsDefaultsOnly
    }

    $baseForRelative = $null
    if ($null -ne $source) {
        $baseForRelative = [System.IO.Path]::GetDirectoryName($source)
    }

    return [pscustomobject]@{
        PSTypeName      = 'ADSF.Settings'
        SourcePath      = $source
        OutputRoot      = Resolve-ADSFConfiguredPath -Path ([string]$effective['OutputRoot']) -BasePath $baseForRelative
        ProfilesPath    = Resolve-ADSFConfiguredPath -Path ([string]$effective['ProfilesPath']) -BasePath $baseForRelative
        Logging         = $effective['Logging']
        Reporting       = $effective['Reporting']
        OptionalModules = $effective['OptionalModules']
        Security        = $effective['Security']
    }
}
