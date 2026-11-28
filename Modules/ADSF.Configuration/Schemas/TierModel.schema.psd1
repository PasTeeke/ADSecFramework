@{
    SchemaName    = 'TierModel'
    SchemaVersion = '1.0'
    Description   = 'Modèle de tiering (TierModel.<nom>.psd1). Schéma provisoire du lot 0 : seul l''en-tête est contrôlé ; la structure complète (OU, groupes, délégations, GPO, silos) est définie au lot 5.'
    Root          = @{
        Type             = 'Hashtable'
        AllowUnknownKeys = $true
        Keys             = @{
            SchemaVersion = @{ Type = 'String'; Required = $true; Pattern = '^1\.\d+$' }
            Name          = @{ Type = 'String'; Required = $true; Pattern = '^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$' }
            Description   = @{ Type = 'String'; Nullable = $true }
        }
    }
}
