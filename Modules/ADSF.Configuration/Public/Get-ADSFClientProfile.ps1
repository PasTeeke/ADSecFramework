function Get-ADSFClientProfile {
    <#
    .SYNOPSIS
        Charge et valide un profil client avec sa fiche de mission.
    .DESCRIPTION
        Cherche <ProfilesPath>\<Client>.psd1 (ou le fichier donné par -Path), le valide contre
        le schéma ClientProfile et les règles de cohérence, puis renvoie un objet dont les
        dates sont converties en DateTime et les seuils absents complétés par les valeurs
        par défaut. Un profil invalide provoque une erreur bloquante listant chaque écart.
        Les avertissements de validation (par exemple un profil Privilégié sans référence
        d'autorisation) sont conservés dans la propriété Warnings.
    .PARAMETER Client
        Nom du client, qui est aussi le nom du fichier de profil.
    .PARAMETER Path
        Chemin explicite du fichier de profil.
    .PARAMETER Settings
        Paramètres à utiliser (Get-ADSFSetting par défaut).
    .EXAMPLE
        Get-ADSFClientProfile -Client 'ClientA'
    .EXAMPLE
        Get-ADSFClientProfile -Path '.\Config\Profiles\Exemple.psd1'
    .OUTPUTS
        ADSF.ClientProfile
    #>
    [CmdletBinding(DefaultParameterSetName = 'Client')]
    [OutputType('ADSF.ClientProfile')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Client', Position = 0)]
        [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$')]
        [string]$Client,

        [Parameter(Mandatory, ParameterSetName = 'Path')]
        [string]$Path,

        [psobject]$Settings
    )

    if ($PSCmdlet.ParameterSetName -eq 'Client') {
        if ($null -eq $Settings) {
            $Settings = Get-ADSFSetting
        }
        $fullPath = Join-Path -Path $Settings.ProfilesPath -ChildPath ('{0}.psd1' -f $Client)
        if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
            $record = New-ADSFErrorRecord -Code 'ADSF.CFG.005' -MessageData @($Client, $fullPath) -TargetObject $fullPath
            $PSCmdlet.ThrowTerminatingError($record)
        }
    }
    else {
        $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
        if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
            $record = New-ADSFErrorRecord -Code 'ADSF.CFG.001' -MessageData @($fullPath) -TargetObject $fullPath
            $PSCmdlet.ThrowTerminatingError($record)
        }
    }

    $validation = Test-ADSFConfiguration -Path $fullPath -Kind 'ClientProfile'
    if (-not $validation.Valid) {
        $details = ($validation.Errors | ForEach-Object -Process { '{0} : {1}' -f $_.Path, $_.Message }) -join $script:Strings.IssueSeparator
        $record = New-ADSFErrorRecord -Code 'ADSF.CFG.002' -MessageData @($fullPath, @($validation.Errors).Count, $details) -TargetObject $validation
        $PSCmdlet.ThrowTerminatingError($record)
    }

    $data = Import-PowerShellDataFile -LiteralPath $fullPath
    $culture = [System.Globalization.CultureInfo]::InvariantCulture
    $mission = $data['Mission']
    $scope = $mission['Scope']

    $thresholds = [ordered]@{}
    foreach ($key in $script:DefaultThresholds.Keys) {
        $thresholds[$key] = $script:DefaultThresholds[$key]
    }
    if ($data['Thresholds'] -is [System.Collections.IDictionary]) {
        foreach ($key in @($data['Thresholds'].Keys)) {
            $thresholds[[string]$key] = $data['Thresholds'][$key]
        }
    }

    $retention = $script:DefaultRetentionDays
    if ($null -ne $mission['RetentionDays']) {
        $retention = [int]$mission['RetentionDays']
    }

    $naming = @{}
    if ($data['Naming'] -is [System.Collections.IDictionary]) {
        $naming = $data['Naming']
    }

    $exceptionsPath = $null
    if (-not [string]::IsNullOrWhiteSpace([string]$data['ExceptionsPath'])) {
        $exceptionsPath = Resolve-ADSFConfiguredPath -Path ([string]$data['ExceptionsPath']) -BasePath ([System.IO.Path]::GetDirectoryName($fullPath))
    }

    $tier0AssetsPath = $null
    if ($data.Contains('Tier0AssetsPath') -and -not [string]::IsNullOrWhiteSpace([string]$data['Tier0AssetsPath'])) {
        $tier0AssetsPath = Resolve-ADSFConfiguredPath -Path ([string]$data['Tier0AssetsPath']) -BasePath ([System.IO.Path]::GetDirectoryName($fullPath))
    }

    $preferredDc = $null
    if (-not [string]::IsNullOrWhiteSpace([string]$data['Domain']['PreferredDC'])) {
        $preferredDc = [string]$data['Domain']['PreferredDC']
    }

    $profileObject = [pscustomobject]@{
        PSTypeName     = 'ADSF.ClientProfile'
        Client         = [string]$data['Client']
        Path           = $fullPath
        FileHash       = Get-ADSFFileSha256 -Path $fullPath
        Mission        = [pscustomobject]@{
            Reference             = [string]$mission['Reference']
            Mandate               = $mission['Mandate']
            StartDate             = [datetime]::ParseExact([string]$mission['StartDate'], 'yyyy-MM-dd', $culture)
            EndDate               = [datetime]::ParseExact([string]$mission['EndDate'], 'yyyy-MM-dd', $culture)
            ExecutionProfile      = [string]$mission['ExecutionProfile']
            PrivilegedApproval    = $mission['PrivilegedApproval']
            PasswordAuditApproval = $mission['PasswordAuditApproval']
            Scope                 = [pscustomobject]@{
                Domains = @($scope['Domains'])
                OUs     = @($scope['OUs'] | Where-Object -FilterScript { $null -ne $_ })
            }
            RetentionDays         = $retention
        }
        Domain         = [pscustomobject]@{
            Fqdn        = [string]$data['Domain']['Fqdn']
            PreferredDC = $preferredDc
        }
        Thresholds     = [pscustomobject]$thresholds
        Naming         = $naming
        ExceptionsPath = $exceptionsPath
        Tier0AssetsPath = $tier0AssetsPath
        Warnings       = @($validation.Warnings)
    }

    Write-Verbose -Message ($script:Strings.ProfileLoaded -f $fullPath)
    return $profileObject
}
