@{
    SchemaName    = 'Tier0Assets'
    SchemaVersion = '1.0'
    Description   = 'Actifs Tier 0 hors Active Directory déclarés pour une mission (hyperviseurs des DC, sauvegarde, supervision, EDR, coffre de mots de passe...) : ils deviennent des cibles du graphe des chemins de contrôle.'
    Root          = @{
        Type             = 'Hashtable'
        AllowUnknownKeys = $false
        Keys             = @{
            SchemaVersion = @{ Type = 'String'; Required = $true; Pattern = '^1\.\d+$' }
            Assets        = @{
                Type     = 'Array'
                Required = $true
                Items    = @{
                    Type             = 'Hashtable'
                    AllowUnknownKeys = $false
                    Keys             = @{
                        Name          = @{ Type = 'String'; Required = $true; MinLength = 1; MaxLength = 128 }
                        Identity      = @{ Type = 'String'; Required = $true; MinLength = 3; MaxLength = 512 }
                        Role          = @{ Type = 'String'; Required = $true; AllowedValues = @('Hyperviseur', 'Sauvegarde', 'Supervision', 'EDR', 'CoffreMotsDePasse', 'PKI', 'Federation', 'Synchronisation', 'Deploiement', 'Autre') }
                        Justification = @{ Type = 'String'; Required = $true; MinLength = 10; MaxLength = 2000 }
                    }
                }
            }
        }
    }
}
