@{
    SchemaName    = 'Settings'
    SchemaVersion = '1.0'
    Description   = 'Paramètres globaux d''ADSecFramework (ADSF.Settings.psd1). Toutes les clés sauf SchemaVersion sont facultatives : les valeurs absentes reprennent les valeurs par défaut.'
    Root          = @{
        Type             = 'Hashtable'
        AllowUnknownKeys = $false
        Keys             = @{
            SchemaVersion   = @{ Type = 'String'; Required = $true; Pattern = '^1\.\d+$' }
            OutputRoot      = @{ Type = 'String'; MinLength = 1; MaxLength = 240 }
            ProfilesPath    = @{ Type = 'String'; MinLength = 1; MaxLength = 240 }
            Logging         = @{
                Type             = 'Hashtable'
                AllowUnknownKeys = $false
                Keys             = @{
                    MinimumLevel   = @{ Type = 'String'; AllowedValues = @('Debug', 'Info', 'Warning', 'Error') }
                    EnableEventLog = @{ Type = 'Bool' }
                }
            }
            Reporting       = @{
                Type             = 'Hashtable'
                AllowUnknownKeys = $false
                Keys             = @{
                    Language = @{ Type = 'String'; AllowedValues = @('fr-FR', 'en-US') }
                }
            }
            OptionalModules = @{
                Type             = 'Hashtable'
                AllowUnknownKeys = $false
                Keys             = @{
                    DSInternals = @{ Type = 'Bool' }
                    ImportExcel = @{ Type = 'Bool' }
                }
            }
            Security        = @{
                Type             = 'Hashtable'
                AllowUnknownKeys = $false
                Keys             = @{
                    RequireIntegrityForWrite = @{ Type = 'Bool' }
                    PawEnforcement           = @{ Type = 'String'; AllowedValues = @('Warn', 'Block') }
                }
            }
        }
    }
}
