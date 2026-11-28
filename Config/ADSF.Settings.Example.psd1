@{
    # Exemple de paramètres globaux ADSecFramework.
    # Copiez ce fichier en %ProgramData%\ADSecFramework\ADSF.Settings.psd1 (ou pointez la
    # variable d'environnement ADSF_SETTINGS_PATH dessus), puis adaptez-le.
    # Toutes les clés sauf SchemaVersion sont facultatives : une clé absente reprend la valeur
    # par défaut du module ADSF.Configuration. Validation :
    #   Test-ADSFConfiguration -Path .\ADSF.Settings.psd1 -Kind Settings
    SchemaVersion   = '1.0'

    # Racine des données de mission : <OutputRoot>\<Client>\<Mission>\<RunId>
    # Les variables d'environnement entre % sont développées.
    OutputRoot      = 'D:\ADSF\Missions'

    # Dossier des profils clients (<Client>.psd1)
    ProfilesPath    = 'D:\ADSF\Profiles'

    Logging         = @{
        # Debug, Info, Warning ou Error
        MinimumLevel   = 'Info'
        # Copie des événements dans le journal Windows « Application » (source ADSecFramework).
        # La création de la source demande une fois des droits d'administrateur local.
        EnableEventLog = $false
    }

    Reporting       = @{
        # fr-FR ou en-US
        Language = 'fr-FR'
    }

    OptionalModules = @{
        # Audit des mots de passe (hachages NT) : nécessite aussi l'autorisation écrite
        # PasswordAuditApproval dans la fiche de mission du client.
        DSInternals = $false
        # Export Excel des rapports
        ImportExcel = $false
    }

    Security        = @{
        # Refuse les modes Préparation et Application si l'intégrité du framework
        # (catalogue ou manifeste SHA-256) n'est pas vérifiée.
        RequireIntegrityForWrite = $true
        # Profil Privilégié hors poste d'administration Tier 0 / contrôleur de domaine :
        #   Warn  = autorisé avec -AcknowledgeUntrustedHost, acquittement journalisé ;
        #   Block = toujours refusé.
        PawEnforcement           = 'Warn'
    }
}
