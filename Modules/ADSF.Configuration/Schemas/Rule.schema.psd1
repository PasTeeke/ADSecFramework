@{
    SchemaName    = 'Rule'
    SchemaVersion = '1.0'
    Description   = 'Fiche de règle d''audit (Rules/Catalog/<CAT>/ADSF-<CAT>-<NNN>.psd1) : métadonnées, références, détection, remédiation. Le statut de conformité n''y figure pas : il est calculé à chaque audit.'
    Root          = @{
        Type             = 'Hashtable'
        AllowUnknownKeys = $false
        Keys             = @{
            Id                = @{ Type = 'String'; Required = $true; Pattern = '^ADSF-[A-Z]+-\d{3}$' }
            Version           = @{ Type = 'String'; Required = $true; Pattern = '^\d+\.\d+$' }
            Name              = @{ Type = 'String'; Required = $true; MinLength = 5; MaxLength = 160 }
            Category          = @{ Type = 'String'; Required = $true; AllowedValues = @('PRIV', 'ACC', 'KRB', 'NTLM', 'LDAP', 'SMB', 'DC', 'GPO', 'ACL', 'TRUST', 'PKI', 'INFRA', 'AUDIT', 'LAPS', 'TIER', 'HYB', 'COMP', 'SVC', 'REC') }
            Severity          = @{ Type = 'String'; Required = $true; AllowedValues = @('Critical', 'High', 'Medium', 'Low', 'Info') }
            Points            = @{ Type = 'Int'; Required = $true; Min = 0; Max = 100 }
            Description       = @{ Type = 'String'; Required = $true; MinLength = 20; MaxLength = 2000 }
            References        = @{
                Type     = 'Array'
                Required = $true
                Items    = @{
                    Type             = 'Hashtable'
                    AllowUnknownKeys = $false
                    Keys             = @{
                        Source    = @{ Type = 'String'; Required = $true; MinLength = 2; MaxLength = 120 }
                        Id        = @{ Type = 'String'; Required = $true; MinLength = 1; MaxLength = 200 }
                        Title     = @{ Type = 'String'; Nullable = $true; MaxLength = 400 }
                        Nature    = @{ Type = 'String'; Required = $true; AllowedValues = @('Recommandation', 'PointDeControle', 'AvisEditeur', 'BonnePratique', 'ExigenceReglementaire') }
                        Level     = @{ Type = 'Int'; Nullable = $true; Min = 1; Max = 5 }
                        Url       = @{ Type = 'String'; Nullable = $true; Pattern = '^https://' }
                        Consulted = @{ Type = 'Date'; Nullable = $true }
                    }
                }
            }
            Mitre             = @{ Type = 'StringArray'; Required = $true; ItemPattern = '^T\d{4}(\.\d{3})?$' }
            Applicability     = @{
                Type             = 'Hashtable'
                Required         = $true
                AllowUnknownKeys = $false
                Keys             = @{
                    MinDomainLevel = @{ Type = 'String'; Nullable = $true; Pattern = '^\d{4}(R2)?$' }
                    Modes          = @{ Type = 'StringArray'; Required = $true; MinCount = 1 }
                }
            }
            Detection         = @{
                Type             = 'Hashtable'
                Required         = $true
                AllowUnknownKeys = $false
                Keys             = @{
                    Level    = @{ Type = 'String'; Required = $true; AllowedValues = @('Directory', 'Host') }
                    Function = @{ Type = 'String'; Nullable = $true; Pattern = '^Test-ADSF[A-Za-z0-9]+$' }
                }
            }
            Collections       = @{ Type = 'StringArray'; Required = $true; ItemPattern = '^(topology|trusts|passwordpolicies|ous|users|computers|groups|serviceaccounts|gpos|gpolinks|sysvol|acls|permissions|tier0hints)$' }
            Parameters        = @{ Type = 'Hashtable'; Required = $true; AllowUnknownKeys = $true }
            Remediation       = @{
                Type             = 'Hashtable'
                Required         = $true
                AllowUnknownKeys = $false
                Keys             = @{
                    Type     = @{ Type = 'String'; Required = $true; AllowedValues = @('Manual', 'Plan') }
                    Function = @{ Type = 'String'; Nullable = $true }
                    Manual   = @{ Type = 'String'; Required = $true; MinLength = 10; MaxLength = 2000 }
                }
            }
            Risks             = @{ Type = 'String'; Required = $true; MinLength = 5; MaxLength = 2000 }
            Prerequisites     = @{ Type = 'String'; Required = $true; MinLength = 5; MaxLength = 2000 }
            ExceptionsAllowed = @{ Type = 'Bool'; Required = $true }
            Deprecated        = @{ Type = 'Bool' }
        }
    }
}
