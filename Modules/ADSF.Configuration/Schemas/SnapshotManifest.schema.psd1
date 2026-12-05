@{
    SchemaName    = 'SnapshotManifest'
    SchemaVersion = '1.0'
    Description   = 'Manifeste d''un snapshot (manifest.json) : identifiants, origine de la collecte et, pour chaque collection, fichier, statut, cause, nombre d''objets et empreinte SHA-256.'
    Root          = @{
        Type             = 'Hashtable'
        AllowUnknownKeys = $false
        Keys             = @{
            SchemaVersion    = @{ Type = 'String'; Required = $true; Pattern = '^1\.\d+$' }
            SnapshotId       = @{ Type = 'String'; Required = $true; Pattern = '^SNP-\d{8}-\d{6}-[0-9a-f]{4}$' }
            RunId            = @{ Type = 'String'; Required = $true; Nullable = $true }
            Client           = @{ Type = 'String'; Required = $true; Nullable = $true }
            Mission          = @{ Type = 'String'; Required = $true; Nullable = $true }
            Forest           = @{ Type = 'String'; Required = $true; MinLength = 1 }
            Domain           = @{ Type = 'String'; Required = $true; MinLength = 1 }
            DomainSid        = @{ Type = 'String'; Required = $true; Pattern = '^S-1-5-21-\d+-\d+-\d+$' }
            Server           = @{ Type = 'String'; Required = $true; MinLength = 1 }
            Account          = @{ Type = 'String'; Required = $true; Nullable = $true }
            ExecutionProfile = @{ Type = 'String'; Required = $true; Nullable = $true }
            ScopeOUs         = @{ Type = 'StringArray'; Required = $true }
            FrameworkVersion = @{ Type = 'String'; Required = $true; Nullable = $true }
            StartedAt        = @{ Type = 'String'; Required = $true; Pattern = '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$' }
            CompletedAt      = @{ Type = 'String'; Required = $true; Pattern = '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$' }
            Status           = @{ Type = 'String'; Required = $true; AllowedValues = @('Complete', 'Partial') }
            Collections      = @{
                Type     = 'Array'
                Required = $true
                MinCount = 1
                Items    = @{
                    Type             = 'Hashtable'
                    AllowUnknownKeys = $false
                    Keys             = @{
                        Name        = @{ Type = 'String'; Required = $true; Pattern = '^[a-z][a-z0-9]*$' }
                        File        = @{ Type = 'String'; Required = $true; Nullable = $true; Pattern = '^[a-z][a-z0-9]*\.ndjson$' }
                        Status      = @{ Type = 'String'; Required = $true; AllowedValues = @('Collected', 'Partial', 'NotEvaluated', 'Skipped') }
                        Cause       = @{ Type = 'String'; Required = $true; Nullable = $true }
                        RecordCount = @{ Type = 'Int'; Required = $true; Min = 0 }
                        RecordTypes = @{ Type = 'Hashtable'; Required = $true; AllowUnknownKeys = $true }
                        DurationMs  = @{ Type = 'Int'; Required = $true; Min = 0 }
                        Sha256      = @{ Type = 'String'; Required = $true; Nullable = $true; Pattern = '^[0-9a-f]{64}$' }
                    }
                }
            }
        }
    }
}
