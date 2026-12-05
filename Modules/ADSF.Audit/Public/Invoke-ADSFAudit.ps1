function Invoke-ADSFAudit {
    <#
    .SYNOPSIS
        Audite l'annuaire en une commande : session, snapshot, évaluation des 42 règles, scores et rapport HTML.
    .DESCRIPTION
        Étape 1 du flux, en lecture seule. Avec -Client, la commande :
          1. ouvre la session de mission (Enter-ADSFMission, mode Audit, profil Standard) si
             aucune n'est ouverte, en demandant le compte d'audit ; avec -CurrentUser, elle
             utilise le compte de la session Windows ; une session déjà ouverte pour ce
             client est réutilisée ;
          2. prend le snapshot de l'annuaire et du SYSVOL (New-ADSFSnapshot) ;
          3. évalue les règles avec les seuils et les dérogations du profil client ;
          4. écrit dans <dossier de session>\Audit\<AuditId>\ : report.html, findings.csv, paths.csv, graph.json,
             findings.json, summary.json et manifest.json (empreintes SHA-256 des fichiers) ;
          5. ferme la session si elle l'a ouverte.
        Avec -SnapshotPath, elle évalue un snapshot déjà pris, sans annuaire ni session ; le
        résultat va dans le dossier de session du snapshot, ou dans -OutputPath.
    .PARAMETER Client
        Nom du client (profil <ProfilesPath>\<Client>.psd1).
    .PARAMETER Credential
        Compte d'audit fourni par le client. Sans ce paramètre ni -CurrentUser, il est demandé.
    .PARAMETER CurrentUser
        Utilise le compte de la session Windows au lieu d'en demander un.
    .PARAMETER Server
        Contrôleur de domaine à utiliser.
    .PARAMETER SettingsPath
        Fichier de paramètres (par défaut %ProgramData%\ADSecFramework\ADSF.Settings.psd1).
    .PARAMETER SnapshotPath
        Snapshot existant à évaluer (dossier ou manifest.json).
    .PARAMETER OutputPath
        Dossier de sortie en mode snapshot ; par défaut le dossier de session du snapshot.
    .PARAMETER Thresholds
        Seuils en mode snapshot (InactiveDays, MaxDomainAdmins...) ; en mode client, ceux du profil.
    .PARAMETER ExceptionsPath
        Fichier de dérogations ; en mode client, celui du profil par défaut.
    .PARAMETER Tier0AssetsPath
        Fichier d'actifs Tier 0 hors AD (Tier0Assets.psd1) ; en mode client, celui du profil par défaut.
    .PARAMETER Rule
        Limite l'audit à ces règles (identifiants ADSF-<CAT>-<NNN>).
    .EXAMPLE
        Invoke-ADSFAudit -Client Labo
    .EXAMPLE
        Invoke-ADSFAudit -Client Labo -CurrentUser
    .EXAMPLE
        Invoke-ADSFAudit -SnapshotPath 'C:\ProgramData\ADSecFramework\Labo\M-2026-001\RUN-...\Snapshot\SNP-...'
    .OUTPUTS
        ADSF.AuditResult
    #>
    [CmdletBinding(DefaultParameterSetName = 'Client', SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType('ADSF.AuditResult')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Client', Position = 0)]
        [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$')]
        [string]$Client,

        [Parameter(ParameterSetName = 'Client')]
        [System.Management.Automation.PSCredential]
        [System.Management.Automation.Credential()]
        $Credential = [System.Management.Automation.PSCredential]::Empty,

        [Parameter(ParameterSetName = 'Client')]
        [switch]$CurrentUser,

        [Parameter(ParameterSetName = 'Client')]
        [string]$Server,

        [Parameter(ParameterSetName = 'Client')]
        [string]$SettingsPath,

        [Parameter(Mandatory, ParameterSetName = 'Snapshot')]
        [string]$SnapshotPath,

        [Parameter(ParameterSetName = 'Snapshot')]
        [string]$OutputPath,

        [Parameter(ParameterSetName = 'Snapshot')]
        [System.Collections.IDictionary]$Thresholds,

        [string]$ExceptionsPath,

        [string]$Tier0AssetsPath,

        [ValidatePattern('^ADSF-[A-Z]+-\d{3}$')]
        [string[]]$Rule
    )

    $target = $SnapshotPath
    if ($PSCmdlet.ParameterSetName -eq 'Client') {
        $target = $Client
    }
    if (-not $PSCmdlet.ShouldProcess($target, $script:Strings.ShouldProcessAudit)) {
        return
    }

    if ($PSCmdlet.ParameterSetName -eq 'Snapshot') {
        try {
            $resolved = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($SnapshotPath)
            if ([string]::IsNullOrEmpty($OutputPath)) {
                $folder = $resolved
                if (Test-Path -LiteralPath $resolved -PathType Leaf) { $folder = Split-Path -Path $resolved -Parent }
                $OutputPath = Split-Path -Path (Split-Path -Path $folder -Parent) -Parent
            }
            $OutputPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
            $result = Invoke-ADSFAuditCore -SnapshotPath $resolved -OutputPath $OutputPath -ExceptionsPath $ExceptionsPath -Thresholds $Thresholds -Tier0AssetsPath $Tier0AssetsPath -Rule $Rule -Context $null
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
        return $result
    }

    $context = Get-ADSFContext -ErrorAction SilentlyContinue
    $opened = $false
    if ($null -ne $context -and -not [string]::Equals([string]$context.Client, $Client, [System.StringComparison]::OrdinalIgnoreCase)) {
        $record = New-ADSFErrorRecord -Code 'ADSF.AUD.001' -MessageData @($context.Client, $Client)
        $PSCmdlet.ThrowTerminatingError($record)
    }
    try {
        if ($null -eq $context) {
            Write-Progress -Activity 'ADSecFramework' -Status ($script:Strings.StepSession -f $Client) -PercentComplete 5
            $mission = @{ Client = $Client; Mode = 'Audit'; ExecutionProfile = 'Standard' }
            if (-not $CurrentUser) {
                if ($Credential -eq [System.Management.Automation.PSCredential]::Empty) {
                    $Credential = Get-Credential -Message $script:Strings.CredentialPrompt
                    if ($null -eq $Credential) {
                        $record = New-ADSFErrorRecord -Code 'ADSF.AUD.002'
                        $PSCmdlet.ThrowTerminatingError($record)
                    }
                }
                $mission['Credential'] = $Credential
            }
            if (-not [string]::IsNullOrEmpty($Server)) { $mission['Server'] = $Server }
            if (-not [string]::IsNullOrEmpty($SettingsPath)) { $mission['SettingsPath'] = $SettingsPath }
            $context = Enter-ADSFMission @mission -Confirm:$false
            $opened = $true
        }
        if ([string]::IsNullOrEmpty($ExceptionsPath) -and $null -ne $context.Profile.PSObject.Properties['ExceptionsPath']) {
            $ExceptionsPath = [string]$context.Profile.ExceptionsPath
        }
        if ([string]::IsNullOrEmpty($Tier0AssetsPath) -and $null -ne $context.Profile.PSObject.Properties['Tier0AssetsPath']) {
            $Tier0AssetsPath = [string]$context.Profile.Tier0AssetsPath
        }
        $profileThresholds = $null
        if ($null -ne $context.Profile.PSObject.Properties['Thresholds'] -and $null -ne $context.Profile.Thresholds) {
            $profileThresholds = @{}
            if ($context.Profile.Thresholds -is [System.Collections.IDictionary]) {
                foreach ($key in $context.Profile.Thresholds.Keys) { $profileThresholds[[string]$key] = $context.Profile.Thresholds[$key] }
            }
            else {
                foreach ($property in $context.Profile.Thresholds.PSObject.Properties) { $profileThresholds[$property.Name] = $property.Value }
            }
        }
        Write-Progress -Activity 'ADSecFramework' -Status $script:Strings.StepSnapshot -PercentComplete 15
        $snapshot = New-ADSFSnapshot -Confirm:$false
        $result = Invoke-ADSFAuditCore -SnapshotPath ([string]$snapshot.Path) -OutputPath ([string]$context.OutputPath) -ExceptionsPath $ExceptionsPath -Thresholds $profileThresholds -Tier0AssetsPath $Tier0AssetsPath -Rule $Rule -Context ([ordered]@{ Client = $context.Client; Mission = $context.MissionReference })
    }
    catch {
        if ($opened) {
            Exit-ADSFMission -Confirm:$false -ErrorAction SilentlyContinue | Out-Null
        }
        $PSCmdlet.ThrowTerminatingError($_)
    }
    if ($opened) {
        Exit-ADSFMission -Confirm:$false | Out-Null
    }
    return $result
}
