function New-ADSFClientProfile {
    <#
    .SYNOPSIS
        Crée le fichier de profil d'un client, avec sa fiche de mission.
    .DESCRIPTION
        Construit le profil à partir du gabarit du module, le valide contre le schéma
        ClientProfile avant écriture, puis l'écrit en UTF-8 avec BOM dans le dossier des
        profils (<ProfilesPath>\<Client>.psd1). Les valeurs sont écrites comme littéraux
        entre apostrophes : aucun code ne peut être injecté dans le fichier.
        Les seuils, conventions de nommage et dérogations se complètent ensuite à la main.
    .PARAMETER Client
        Nom du client (lettres, chiffres, point, tiret, souligné ; 64 caractères au plus).
    .PARAMETER Domain
        Nom DNS du domaine du client, par exemple corp.exemple.fr.
    .PARAMETER MissionReference
        Référence de la mission.
    .PARAMETER Mandate
        Référence du bon de commande ou du contrat.
    .PARAMETER StartDate
        Date de début de la mission.
    .PARAMETER EndDate
        Date de fin de la mission.
    .PARAMETER ExecutionProfile
        Standard (défaut) ou Privileged.
    .PARAMETER PrivilegedApproval
        Référence de l'autorisation écrite du client pour le profil Privilégié.
    .PARAMETER RetentionDays
        Durée de conservation des données après la fin de mission (90 jours par défaut).
    .PARAMETER Path
        Dossier de destination ; par défaut ProfilesPath des paramètres.
    .PARAMETER Settings
        Paramètres à utiliser (Get-ADSFSetting par défaut).
    .PARAMETER Force
        Remplace un profil existant.
    .EXAMPLE
        New-ADSFClientProfile -Client 'ClientA' -Domain 'corp.exemple.fr' -MissionReference 'M-2026-014' -StartDate '2026-12-01' -EndDate '2026-12-19'
    .OUTPUTS
        System.IO.FileInfo
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType([System.IO.FileInfo])]
    param(
        [Parameter(Mandatory)]
        [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$')]
        [string]$Client,

        [Parameter(Mandatory)]
        [ValidatePattern('^(?=.{1,253}$)([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z][A-Za-z0-9-]{0,62}$')]
        [string]$Domain,

        [Parameter(Mandatory)]
        [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$')]
        [string]$MissionReference,

        [ValidateLength(1, 128)]
        [string]$Mandate,

        [Parameter(Mandatory)]
        [datetime]$StartDate,

        [Parameter(Mandatory)]
        [datetime]$EndDate,

        [ValidateSet('Standard', 'Privileged')]
        [string]$ExecutionProfile = 'Standard',

        [ValidateLength(1, 256)]
        [string]$PrivilegedApproval,

        [ValidateRange(0, 3650)]
        [int]$RetentionDays = 90,

        [string]$Path,

        [psobject]$Settings,

        [switch]$Force
    )

    if ([string]::IsNullOrEmpty($Path)) {
        if ($null -eq $Settings) {
            $Settings = Get-ADSFSetting
        }
        $Path = $Settings.ProfilesPath
    }
    $directory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $filePath = Join-Path -Path $directory -ChildPath ('{0}.psd1' -f $Client)

    $start = $StartDate.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
    $end = $EndDate.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
    $mandateValue = $null
    if ($PSBoundParameters.ContainsKey('Mandate')) {
        $mandateValue = $Mandate
    }
    $approvalValue = $null
    if ($PSBoundParameters.ContainsKey('PrivilegedApproval')) {
        $approvalValue = $PrivilegedApproval
    }

    # Validation avant écriture, sur la même structure que le fichier généré.
    $candidate = @{
        SchemaVersion  = '1.0'
        Client         = $Client
        Mission        = @{
            Reference             = $MissionReference
            Mandate               = $mandateValue
            StartDate             = $start
            EndDate               = $end
            ExecutionProfile      = $ExecutionProfile
            PrivilegedApproval    = $approvalValue
            PasswordAuditApproval = $null
            Scope                 = @{ Domains = @($Domain); OUs = @() }
            RetentionDays         = $RetentionDays
        }
        Domain         = @{ Fqdn = $Domain; PreferredDC = $null }
        Thresholds     = @{ InactiveDays = 90; KrbtgtPasswordMaxAgeDays = 180; AdminPasswordMaxAgeDays = 365 }
        Naming         = @{}
        ExceptionsPath = $null
        Tier0AssetsPath = $null
    }
    $validation = Test-ADSFConfiguration -Data $candidate -Kind 'ClientProfile'
    if (-not $validation.Valid) {
        $details = ($validation.Errors | ForEach-Object -Process { '{0} : {1}' -f $_.Path, $_.Message }) -join $script:Strings.IssueSeparator
        $record = New-ADSFErrorRecord -Code 'ADSF.CFG.007' -MessageData @('ClientProfile', @($validation.Errors).Count, $details) -TargetObject $validation
        $PSCmdlet.ThrowTerminatingError($record)
    }
    foreach ($warning in @($validation.Warnings)) {
        Write-Warning -Message ('{0} : {1}' -f $warning.Path, $warning.Message)
    }

    if ((Test-Path -LiteralPath $filePath) -and -not $Force) {
        $record = New-ADSFErrorRecord -Code 'ADSF.CFG.006' -MessageData @($filePath) -TargetObject $filePath
        $PSCmdlet.ThrowTerminatingError($record)
    }

    $template = [System.IO.File]::ReadAllText((Join-Path -Path $script:DataPath -ChildPath 'ClientProfile.Template.txt'), $script:Utf8Bom)
    $replacements = [ordered]@{
        '{{Generated}}'           = (Get-Date).ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
        "'{{Client}}'"            = ConvertTo-ADSFPsd1Literal -Value $Client
        "'{{MissionReference}}'"  = ConvertTo-ADSFPsd1Literal -Value $MissionReference
        '{{Mandate}}'             = ConvertTo-ADSFPsd1Literal -Value $mandateValue
        "'{{StartDate}}'"         = ConvertTo-ADSFPsd1Literal -Value $start
        "'{{EndDate}}'"           = ConvertTo-ADSFPsd1Literal -Value $end
        "'{{ExecutionProfile}}'"  = ConvertTo-ADSFPsd1Literal -Value $ExecutionProfile
        '{{PrivilegedApproval}}'  = ConvertTo-ADSFPsd1Literal -Value $approvalValue
        "'{{Domain}}'"            = ConvertTo-ADSFPsd1Literal -Value $Domain
        '{{RetentionDays}}'       = ConvertTo-ADSFPsd1Literal -Value $RetentionDays
    }
    $content = $template
    foreach ($token in $replacements.Keys) {
        $content = $content.Replace([string]$token, [string]$replacements[$token])
    }

    if (-not $PSCmdlet.ShouldProcess($filePath, $script:Strings.ShouldProcessProfile)) {
        return
    }
    if (-not (Test-Path -LiteralPath $directory)) {
        $null = New-Item -Path $directory -ItemType Directory -Force -ErrorAction Stop
    }
    [System.IO.File]::WriteAllText($filePath, $content, $script:Utf8Bom)
    return (Get-Item -LiteralPath $filePath)
}
