@{
    SchemaName    = 'ClientProfile'
    SchemaVersion = '1.0'
    Description   = 'Profil client et fiche de mission (<Client>.psd1).'
    Root          = @{
        Type             = 'Hashtable'
        AllowUnknownKeys = $false
        Keys             = @{
            SchemaVersion  = @{ Type = 'String'; Required = $true; Pattern = '^1\.\d+$' }
            Client         = @{ Type = 'String'; Required = $true; Pattern = '^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$' }
            Mission        = @{
                Type             = 'Hashtable'
                Required         = $true
                AllowUnknownKeys = $false
                Keys             = @{
                    Reference             = @{ Type = 'String'; Required = $true; Pattern = '^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$' }
                    Mandate               = @{ Type = 'String'; Nullable = $true; MaxLength = 128 }
                    StartDate             = @{ Type = 'Date'; Required = $true }
                    EndDate               = @{ Type = 'Date'; Required = $true }
                    ExecutionProfile      = @{ Type = 'String'; Required = $true; AllowedValues = @('Standard', 'Privileged') }
                    PrivilegedApproval    = @{ Type = 'String'; Nullable = $true; MaxLength = 256 }
                    PasswordAuditApproval = @{ Type = 'String'; Nullable = $true; MaxLength = 256 }
                    Scope                 = @{
                        Type             = 'Hashtable'
                        Required         = $true
                        AllowUnknownKeys = $false
                        Keys             = @{
                            Domains = @{
                                Type     = 'StringArray'
                                Required = $true
                                MinCount = 1
                                ItemPattern = '^(?=.{1,253}$)([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z][A-Za-z0-9-]{0,62}$'
                            }
                            OUs     = @{
                                Type        = 'StringArray'
                                ItemPattern = '^(?i)OU=[^,]+(,(OU|CN)=[^,]+)*(,DC=[^,]+)+$'
                            }
                        }
                    }
                    RetentionDays         = @{ Type = 'Int'; Min = 0; Max = 3650 }
                }
            }
            Domain         = @{
                Type             = 'Hashtable'
                Required         = $true
                AllowUnknownKeys = $false
                Keys             = @{
                    Fqdn        = @{ Type = 'String'; Required = $true; Pattern = '^(?=.{1,253}$)([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z][A-Za-z0-9-]{0,62}$' }
                    PreferredDC = @{ Type = 'String'; Nullable = $true; Pattern = '^[A-Za-z0-9]([A-Za-z0-9.-]{0,252})$' }
                }
            }
            Thresholds     = @{
                Type             = 'Hashtable'
                AllowUnknownKeys = $false
                Keys             = @{
                    InactiveDays             = @{ Type = 'Int'; Min = 1; Max = 3650 }
                    KrbtgtPasswordMaxAgeDays = @{ Type = 'Int'; Min = 1; Max = 3650 }
                    AdminPasswordMaxAgeDays  = @{ Type = 'Int'; Min = 1; Max = 3650 }
                    MaxDomainAdmins          = @{ Type = 'Int'; Min = 1; Max = 1000 }
                    MinPasswordLength        = @{ Type = 'Int'; Min = 1; Max = 128 }
                }
            }
            Naming         = @{
                Type             = 'Hashtable'
                AllowUnknownKeys = $false
                Keys             = @{
                    GroupPattern        = @{ Type = 'String'; MinLength = 1; MaxLength = 64 }
                    AdminAccountPattern = @{ Type = 'String'; MinLength = 1; MaxLength = 64 }
                    GpoPattern          = @{ Type = 'String'; MinLength = 1; MaxLength = 128 }
                    GmsaPattern         = @{ Type = 'String'; MinLength = 1; MaxLength = 64 }
                    GmsaMaxLength       = @{ Type = 'Int'; Min = 1; Max = 15 }
                    OuNames             = @{
                        Type             = 'Hashtable'
                        AllowUnknownKeys = $false
                        Keys             = @{
                            Tier0             = @{ Type = 'String'; Pattern = '^[^,=+<>#;\\"]{1,64}$' }
                            Tier1             = @{ Type = 'String'; Pattern = '^[^,=+<>#;\\"]{1,64}$' }
                            Tier2             = @{ Type = 'String'; Pattern = '^[^,=+<>#;\\"]{1,64}$' }
                            Accounts          = @{ Type = 'String'; Pattern = '^[^,=+<>#;\\"]{1,64}$' }
                            Groups            = @{ Type = 'String'; Pattern = '^[^,=+<>#;\\"]{1,64}$' }
                            ServiceAccounts   = @{ Type = 'String'; Pattern = '^[^,=+<>#;\\"]{1,64}$' }
                            TechnicalAccounts = @{ Type = 'String'; Pattern = '^[^,=+<>#;\\"]{1,64}$' }
                            Servers           = @{ Type = 'String'; Pattern = '^[^,=+<>#;\\"]{1,64}$' }
                            Workstations      = @{ Type = 'String'; Pattern = '^[^,=+<>#;\\"]{1,64}$' }
                            Paw               = @{ Type = 'String'; Pattern = '^[^,=+<>#;\\"]{1,64}$' }
                            JumpServers       = @{ Type = 'String'; Pattern = '^[^,=+<>#;\\"]{1,64}$' }
                            UsersRoot         = @{ Type = 'String'; Pattern = '^[^,=+<>#;\\"]{1,64}$' }
                            GroupsRoot        = @{ Type = 'String'; Pattern = '^[^,=+<>#;\\"]{1,64}$' }
                            BusinessGroups    = @{ Type = 'String'; Pattern = '^[^,=+<>#;\\"]{1,64}$' }
                            Quarantine        = @{ Type = 'String'; Pattern = '^[^,=+<>#;\\"]{1,64}$' }
                        }
                    }
                }
            }
            ExceptionsPath = @{ Type = 'String'; Nullable = $true; MinLength = 1; MaxLength = 240 }
            Tier0AssetsPath = @{ Type = 'String'; Nullable = $true; MinLength = 1; MaxLength = 240 }
        }
    }
}
