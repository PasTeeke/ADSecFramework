@{
    # Valeurs par défaut des paramètres globaux d'ADSecFramework.
    # Elles sont surchargées par le fichier ADSF.Settings.psd1, cherché dans cet ordre :
    #   1. paramètre -Path de Get-ADSFSetting ;
    #   2. variable d'environnement ADSF_SETTINGS_PATH ;
    #   3. %ProgramData%\ADSecFramework\ADSF.Settings.psd1.
    SchemaVersion   = '1.0'

    # Racine des données de mission : <OutputRoot>\<Client>\<Mission>\<RunId>
    OutputRoot      = '%ProgramData%\ADSecFramework'

    # Dossier des profils clients (<Client>.psd1)
    ProfilesPath    = '%ProgramData%\ADSecFramework\Profiles'

    Logging         = @{
        MinimumLevel   = 'Info'
        EnableEventLog = $false
    }

    Reporting       = @{
        Language = 'fr-FR'
    }

    OptionalModules = @{
        DSInternals = $false
        ImportExcel = $false
    }

    Security        = @{
        # Refuse les modes d'écriture si l'intégrité du framework n'est pas vérifiable.
        RequireIntegrityForWrite = $true
        # Profil Privilégié hors poste d'administration Tier 0 :
        #   Warn  = autorisé avec -AcknowledgeUntrustedHost, acquittement journalisé ;
        #   Block = toujours refusé.
        PawEnforcement           = 'Warn'
    }
}
