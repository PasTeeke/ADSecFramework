@{
    # Conventions de nommage par défaut. Un profil client peut surcharger chaque clé
    # dans sa section Naming. Les jetons entre accolades sont remplacés à l'usage.
    GroupPattern        = 'T{Tier}-{Type}-{Name}'
    AdminAccountPattern = 't{Tier}-{Identifier}'
    GpoPattern          = 'ADSF-{Target}-{Name}'
    GmsaPattern         = 'g{Tier}{Service}'
    GmsaMaxLength       = 15

    # Noms des unités d'organisation, sans accent ni espace par défaut.
    OuNames             = @{
        Tier0             = 'Tier0'
        Tier1             = 'Tier1'
        Tier2             = 'Tier2'
        Accounts          = 'Comptes'
        Groups            = 'Groupes'
        ServiceAccounts   = 'ComptesService'
        TechnicalAccounts = 'ComptesTechniques'
        Servers           = 'Serveurs'
        Workstations      = 'Postes'
        Paw               = 'PAW'
        JumpServers       = 'Rebond'
        UsersRoot         = 'Utilisateurs'
        GroupsRoot        = 'Groupes'
        BusinessGroups    = 'Metier'
        Quarantine        = 'Quarantaine'
    }
}
