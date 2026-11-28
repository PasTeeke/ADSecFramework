# Profil client ADSecFramework - EXEMPLE
# Créez vos profils avec New-ADSFClientProfile plutôt qu'à la main.
# Ce fichier est lu par Import-PowerShellDataFile : aucune commande n'y est exécutée.
# Validation : Test-ADSFConfiguration -Path .\Exemple.psd1 -Kind ClientProfile
@{
    SchemaVersion  = '1.0'
    Client         = 'ClientA'

    Mission        = @{
        Reference             = 'M-2026-014'
        # Référence du bon de commande ou du contrat
        Mandate               = 'BC-2026-0457'
        StartDate             = '2026-11-16'
        EndDate               = '2026-12-18'
        # Standard : compte sans privilège, audit et simulation uniquement.
        # Privileged : compte admin du domaine, sur autorisation écrite du client.
        ExecutionProfile      = 'Standard'
        # Référence de l'autorisation écrite du client pour le profil Privilégié
        # (exemple : 'Courriel RSSI du 2026-11-12, réf. SEC-2026-118')
        PrivilegedApproval    = $null
        # Référence de l'autorisation distincte pour l'audit des mots de passe (DSInternals)
        PasswordAuditApproval = $null
        Scope                 = @{
            Domains = @('corp.exemple.fr')
            # DN des OU qui limitent le périmètre ; liste vide = tout le domaine
            OUs     = @()
        }
        # Conservation des données de mission après la date de fin, en jours
        RetentionDays         = 90
    }

    Domain         = @{
        Fqdn        = 'corp.exemple.fr'
        # Contrôleur de domaine à utiliser ; $null = découverte automatique
        PreferredDC = $null
    }

    # Seuils proposés par ADSF (valeurs de travail, pas des exigences officielles)
    Thresholds     = @{
        InactiveDays             = 90
        KrbtgtPasswordMaxAgeDays = 180
        AdminPasswordMaxAgeDays  = 365
    }

    # Surcharge des conventions de nommage par défaut (voir Get-ADSFNamingConvention)
    Naming         = @{
        OuNames = @{
            Workstations = 'Postes'
        }
    }

    # Fichier des dérogations, relatif à ce profil ; $null = aucune dérogation
    ExceptionsPath = '..\Exceptions.Example.psd1'
}
