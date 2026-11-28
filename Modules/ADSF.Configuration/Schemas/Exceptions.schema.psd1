@{
    SchemaName    = 'Exceptions'
    SchemaVersion = '1.0'
    Description   = 'Dérogations aux règles de sécurité : périmètre, justification, propriétaire, approbateur et date d''expiration (12 mois au plus).'
    Root          = @{
        Type             = 'Hashtable'
        AllowUnknownKeys = $false
        Keys             = @{
            SchemaVersion = @{ Type = 'String'; Required = $true; Pattern = '^1\.\d+$' }
            Exceptions    = @{
                Type     = 'Array'
                Required = $true
                Items    = @{
                    Type             = 'Hashtable'
                    AllowUnknownKeys = $false
                    Keys             = @{
                        RuleId        = @{ Type = 'String'; Required = $true; Pattern = '^ADSF-[A-Z]+-\d{3}$' }
                        Scope         = @{ Type = 'String'; Required = $true; MinLength = 1; MaxLength = 512 }
                        Justification = @{ Type = 'String'; Required = $true; MinLength = 10; MaxLength = 2000 }
                        Owner         = @{ Type = 'String'; Required = $true; MinLength = 1; MaxLength = 256 }
                        ApprovedBy    = @{ Type = 'String'; Required = $true; MinLength = 1; MaxLength = 256 }
                        ExpiresOn     = @{ Type = 'Date'; Required = $true }
                    }
                }
            }
        }
    }
}
