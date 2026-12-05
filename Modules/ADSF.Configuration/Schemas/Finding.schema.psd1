@{
    SchemaName    = 'Finding'
    SchemaVersion = '1.0'
    Description   = 'Constat d''audit : résultat d''une règle sur un snapshot (findings.json, un élément par règle).'
    Root          = @{
        Type             = 'Hashtable'
        AllowUnknownKeys = $false
        Keys             = @{
            RuleId            = @{ Type = 'String'; Required = $true; Pattern = '^ADSF-[A-Z]+-\d{3}$' }
            RuleVersion       = @{ Type = 'String'; Required = $true }
            Name              = @{ Type = 'String'; Required = $true }
            Category          = @{ Type = 'String'; Required = $true }
            Severity          = @{ Type = 'String'; Required = $true; AllowedValues = @('Critical', 'High', 'Medium', 'Low', 'Info') }
            Status            = @{ Type = 'String'; Required = $true; AllowedValues = @('Compliant', 'NonCompliant', 'NotApplicable', 'NotEvaluated', 'Exception') }
            Cause             = @{ Type = 'String'; Required = $true; Nullable = $true }
            Points            = @{ Type = 'Int'; Required = $true; Min = 0; Max = 100 }
            MaxPoints         = @{ Type = 'Int'; Required = $true; Min = 0; Max = 100 }
            AffectedCount     = @{ Type = 'Int'; Required = $true; Min = 0 }
            Affected          = @{
                Type     = 'Array'
                Required = $true
                Items    = @{
                    Type             = 'Hashtable'
                    AllowUnknownKeys = $false
                    Keys             = @{
                        Name              = @{ Type = 'String'; Required = $true; Nullable = $true }
                        DistinguishedName = @{ Type = 'String'; Required = $true; Nullable = $true }
                        Sid               = @{ Type = 'String'; Required = $true; Nullable = $true }
                        ObjectGuid        = @{ Type = 'String'; Required = $true; Nullable = $true }
                        Detail            = @{ Type = 'String'; Required = $true; Nullable = $true }
                    }
                }
            }
            ExceptionCount    = @{ Type = 'Int'; Required = $true; Min = 0 }
            Exceptions        = @{ Type = 'Array'; Required = $true; Items = @{ Type = 'Hashtable'; AllowUnknownKeys = $true } }
            ExpiredExceptions = @{ Type = 'Array'; Required = $true; Items = @{ Type = 'Hashtable'; AllowUnknownKeys = $true } }
        }
    }
}
