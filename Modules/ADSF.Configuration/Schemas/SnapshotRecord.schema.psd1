@{
    SchemaName    = 'SnapshotRecord'
    SchemaVersion = '1.0'
    Description   = 'Enregistrement d''un snapshot (une ligne d''un fichier NDJSON) : enveloppe Type, Id, Forest, Domain, Data, puis champs de Data propres à chaque type (Types). Les nombres sont de type Any : la relecture JSON donne un entier ou un décimal selon la version de PowerShell.'
    Root          = @{
        Type             = 'Hashtable'
        AllowUnknownKeys = $false
        Keys             = @{
            Type   = @{ Type = 'String'; Required = $true; AllowedValues = @('Forest', 'Domain', 'DomainController', 'Site', 'Trust', 'PasswordPolicy', 'OrganizationalUnit', 'User', 'Computer', 'ServiceAccount', 'Group', 'GroupPolicy', 'GpoLink', 'SysvolPolicy', 'Acl', 'PermissionFilter', 'ClassDefault', 'Permission', 'Tier0Hint') }
            Id     = @{ Type = 'String'; Required = $true; MinLength = 1 }
            Forest = @{ Type = 'String'; Required = $true; MinLength = 1 }
            Domain = @{ Type = 'String'; Required = $true; MinLength = 1 }
            Data   = @{ Type = 'Hashtable'; Required = $true; AllowUnknownKeys = $true }
        }
    }
    Types         = @{
        Forest = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                Name                       = @{ Type = 'String'; Nullable = $true; Required = $true }
                RootDomain                 = @{ Type = 'String'; Nullable = $true; Required = $true }
                ForestMode                 = @{ Type = 'String'; Nullable = $true; Required = $true }
                ForestFunctionality        = @{ Type = 'Any'; Nullable = $true; Required = $true }
                Domains                    = @{ Type = 'StringArray'; Required = $true }
                Sites                      = @{ Type = 'StringArray'; Required = $true }
                GlobalCatalogs             = @{ Type = 'StringArray'; Required = $true }
                SchemaMaster               = @{ Type = 'String'; Nullable = $true; Required = $true }
                DomainNamingMaster         = @{ Type = 'String'; Nullable = $true; Required = $true }
                UpnSuffixes                = @{ Type = 'StringArray'; Required = $true }
                SpnSuffixes                = @{ Type = 'StringArray'; Required = $true }
                ConfigurationNamingContext = @{ Type = 'String'; Nullable = $true; Required = $true }
                SchemaNamingContext        = @{ Type = 'String'; Nullable = $true; Required = $true }
                SchemaVersion              = @{ Type = 'Any'; Nullable = $true; Required = $true }
                DSHeuristics               = @{ Type = 'String'; Nullable = $true; Required = $true }
                TombstoneLifetimeDays      = @{ Type = 'Any'; Nullable = $true; Required = $true }
                DeletedObjectLifetimeDays  = @{ Type = 'Any'; Nullable = $true; Required = $true }
                OptionalFeatures           = @{ Type = 'Array'; Items = @{ Type = 'Hashtable'; AllowUnknownKeys = $false; Keys = @{ Name = @{ Type = 'String'; Nullable = $true }; FeatureGuid = @{ Type = 'String'; Nullable = $true }; Enabled = @{ Type = 'Bool' }; EnabledIn = @{ Type = 'StringArray' } } }; Required = $true }
                SchemaOptionalAttributes   = @{ Type = 'StringArray'; Required = $true }
            }
        }
        Domain = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                DnsRoot                    = @{ Type = 'String'; Nullable = $true; Required = $true }
                NetBIOSName                = @{ Type = 'String'; Nullable = $true; Required = $true }
                DistinguishedName          = @{ Type = 'String'; Nullable = $true; Required = $true }
                Sid                        = @{ Type = 'String'; Nullable = $true; Required = $true }
                ObjectGuid                 = @{ Type = 'String'; Nullable = $true; Required = $true }
                DomainMode                 = @{ Type = 'String'; Nullable = $true; Required = $true }
                DomainFunctionality        = @{ Type = 'Any'; Nullable = $true; Required = $true }
                ParentDomain               = @{ Type = 'String'; Nullable = $true; Required = $true }
                ChildDomains               = @{ Type = 'StringArray'; Required = $true }
                PdcEmulator                = @{ Type = 'String'; Nullable = $true; Required = $true }
                RidMaster                  = @{ Type = 'String'; Nullable = $true; Required = $true }
                InfrastructureMaster       = @{ Type = 'String'; Nullable = $true; Required = $true }
                DomainControllersContainer = @{ Type = 'String'; Nullable = $true; Required = $true }
                MachineAccountQuota        = @{ Type = 'Any'; Nullable = $true; Required = $true }
                GpLinkCount                = @{ Type = 'Any'; Nullable = $true; Required = $true }
                BlockInheritance           = @{ Type = 'Bool'; Nullable = $true; Required = $true }
                WhenCreated                = @{ Type = 'String'; Nullable = $true; Required = $true }
            }
        }
        DomainController = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                Name                   = @{ Type = 'String'; Nullable = $true; Required = $true }
                HostName               = @{ Type = 'String'; Nullable = $true; Required = $true }
                Site                   = @{ Type = 'String'; Nullable = $true; Required = $true }
                OperatingSystem        = @{ Type = 'String'; Nullable = $true; Required = $true }
                OperatingSystemVersion = @{ Type = 'String'; Nullable = $true; Required = $true }
                OperatingSystemBuild   = @{ Type = 'Any'; Nullable = $true; Required = $true }
                WindowsServerVersion   = @{ Type = 'String'; Nullable = $true; Required = $true }
                IsGlobalCatalog        = @{ Type = 'Bool'; Nullable = $true; Required = $true }
                IsReadOnly             = @{ Type = 'Bool'; Nullable = $true; Required = $true }
                Enabled                = @{ Type = 'Bool'; Nullable = $true; Required = $true }
                OperationMasterRoles   = @{ Type = 'StringArray'; Required = $true }
                IPv4Address            = @{ Type = 'String'; Nullable = $true; Required = $true }
                IPv6Address            = @{ Type = 'String'; Nullable = $true; Required = $true }
                ComputerObjectDN       = @{ Type = 'String'; Nullable = $true; Required = $true }
            }
        }
        Site = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                Name              = @{ Type = 'String'; Nullable = $true; Required = $true }
                DistinguishedName = @{ Type = 'String'; Nullable = $true; Required = $true }
                Subnets           = @{ Type = 'StringArray'; Required = $true }
                GpLinkCount       = @{ Type = 'Any'; Nullable = $true; Required = $true }
                WhenCreated       = @{ Type = 'String'; Nullable = $true; Required = $true }
            }
        }
        Trust = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                TrustPartner             = @{ Type = 'String'; Nullable = $true; Required = $true }
                FlatName                 = @{ Type = 'String'; Nullable = $true; Required = $true }
                DistinguishedName        = @{ Type = 'String'; Nullable = $true; Required = $true }
                Sid                      = @{ Type = 'String'; Nullable = $true; Required = $true }
                TrustDirection           = @{ Type = 'Any'; Nullable = $true; Required = $true }
                Direction                = @{ Type = 'String'; Nullable = $true; Required = $true }
                TrustType                = @{ Type = 'Any'; Nullable = $true; Required = $true }
                Type                     = @{ Type = 'String'; Nullable = $true; Required = $true }
                TrustAttributes          = @{ Type = 'Any'; Nullable = $true; Required = $true }
                AttributeFlags           = @{ Type = 'StringArray'; Required = $true }
                SupportedEncryptionTypes = @{ Type = 'Any'; Nullable = $true; Required = $true }
                EncryptionTypes          = @{ Type = 'StringArray'; Required = $true }
                WhenCreated              = @{ Type = 'String'; Nullable = $true; Required = $true }
                WhenChanged              = @{ Type = 'String'; Nullable = $true; Required = $true }
            }
        }
        PasswordPolicy = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                Kind                            = @{ Type = 'String'; AllowedValues = @('Default', 'FineGrained'); Required = $true }
                Name                            = @{ Type = 'String'; Nullable = $true; Required = $true }
                DistinguishedName               = @{ Type = 'String'; Nullable = $true; Required = $true }
                Precedence                      = @{ Type = 'Any'; Nullable = $true; Required = $true }
                MinPasswordLength               = @{ Type = 'Any'; Nullable = $true; Required = $true }
                PasswordHistoryLength           = @{ Type = 'Any'; Nullable = $true; Required = $true }
                ComplexityEnabled               = @{ Type = 'Bool'; Nullable = $true; Required = $true }
                ReversibleEncryptionEnabled     = @{ Type = 'Bool'; Nullable = $true; Required = $true }
                MaxPasswordAgeDays              = @{ Type = 'Any'; Nullable = $true; Required = $true }
                MinPasswordAgeDays              = @{ Type = 'Any'; Nullable = $true; Required = $true }
                LockoutThreshold                = @{ Type = 'Any'; Nullable = $true; Required = $true }
                LockoutDurationMinutes          = @{ Type = 'Any'; Nullable = $true; Required = $true }
                LockoutObservationWindowMinutes = @{ Type = 'Any'; Nullable = $true; Required = $true }
                AppliesTo                       = @{ Type = 'StringArray'; Required = $true }
            }
        }
        OrganizationalUnit = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                Name                         = @{ Type = 'String'; Nullable = $true; Required = $true }
                DistinguishedName            = @{ Type = 'String'; Nullable = $true; Required = $true }
                ObjectGuid                   = @{ Type = 'String'; Nullable = $true; Required = $true }
                GpLinkCount                  = @{ Type = 'Any'; Nullable = $true; Required = $true }
                BlockInheritance             = @{ Type = 'Bool'; Nullable = $true; Required = $true }
                IsDomainControllersContainer = @{ Type = 'Bool'; Nullable = $true; Required = $true }
                WhenCreated                  = @{ Type = 'String'; Nullable = $true; Required = $true }
                WhenChanged                  = @{ Type = 'String'; Nullable = $true; Required = $true }
            }
        }
        User = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                SamAccountName           = @{ Type = 'String'; Nullable = $true; Required = $true }
                DistinguishedName        = @{ Type = 'String'; Nullable = $true; Required = $true }
                Sid                      = @{ Type = 'String'; Nullable = $true; Required = $true }
                ObjectGuid               = @{ Type = 'String'; Nullable = $true; Required = $true }
                WellKnown                = @{ Type = 'String'; Nullable = $true; Required = $true }
                Enabled                  = @{ Type = 'Bool'; Nullable = $true; Required = $true }
                UserAccountControl       = @{ Type = 'Any'; Nullable = $true; Required = $true }
                UacFlags                 = @{ Type = 'StringArray'; Required = $true }
                AdminCount               = @{ Type = 'Any'; Nullable = $true; Required = $true }
                PrimaryGroupId           = @{ Type = 'Any'; Nullable = $true; Required = $true }
                ServicePrincipalNames    = @{ Type = 'StringArray'; Required = $true }
                AllowedToDelegateTo      = @{ Type = 'StringArray'; Required = $true }
                SupportedEncryptionTypes = @{ Type = 'Any'; Nullable = $true; Required = $true }
                EncryptionTypes          = @{ Type = 'StringArray'; Required = $true }
                SidHistory               = @{ Type = 'StringArray'; Required = $true }
                KeyCredentialCount       = @{ Type = 'Any'; Nullable = $true; Required = $true }
                LastLogonTimestamp       = @{ Type = 'String'; Nullable = $true; Required = $true }
                PasswordLastSet          = @{ Type = 'String'; Nullable = $true; Required = $true }
                WhenCreated              = @{ Type = 'String'; Nullable = $true; Required = $true }
                WhenChanged              = @{ Type = 'String'; Nullable = $true; Required = $true }
                UserPrincipalName        = @{ Type = 'String'; Nullable = $true; Required = $true }
                AccountExpires           = @{ Type = 'String'; Nullable = $true; Required = $true }
            }
        }
        Computer = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                SamAccountName           = @{ Type = 'String'; Nullable = $true; Required = $true }
                DistinguishedName        = @{ Type = 'String'; Nullable = $true; Required = $true }
                Sid                      = @{ Type = 'String'; Nullable = $true; Required = $true }
                ObjectGuid               = @{ Type = 'String'; Nullable = $true; Required = $true }
                WellKnown                = @{ Type = 'String'; Nullable = $true; Required = $true }
                Enabled                  = @{ Type = 'Bool'; Nullable = $true; Required = $true }
                UserAccountControl       = @{ Type = 'Any'; Nullable = $true; Required = $true }
                UacFlags                 = @{ Type = 'StringArray'; Required = $true }
                AdminCount               = @{ Type = 'Any'; Nullable = $true; Required = $true }
                PrimaryGroupId           = @{ Type = 'Any'; Nullable = $true; Required = $true }
                ServicePrincipalNames    = @{ Type = 'StringArray'; Required = $true }
                AllowedToDelegateTo      = @{ Type = 'StringArray'; Required = $true }
                SupportedEncryptionTypes = @{ Type = 'Any'; Nullable = $true; Required = $true }
                EncryptionTypes          = @{ Type = 'StringArray'; Required = $true }
                SidHistory               = @{ Type = 'StringArray'; Required = $true }
                KeyCredentialCount       = @{ Type = 'Any'; Nullable = $true; Required = $true }
                LastLogonTimestamp       = @{ Type = 'String'; Nullable = $true; Required = $true }
                PasswordLastSet          = @{ Type = 'String'; Nullable = $true; Required = $true }
                WhenCreated              = @{ Type = 'String'; Nullable = $true; Required = $true }
                WhenChanged              = @{ Type = 'String'; Nullable = $true; Required = $true }
                DnsHostName              = @{ Type = 'String'; Nullable = $true; Required = $true }
                OperatingSystem          = @{ Type = 'String'; Nullable = $true; Required = $true }
                OperatingSystemVersion   = @{ Type = 'String'; Nullable = $true; Required = $true }
                AllowedToActOnBehalfSddl = @{ Type = 'String'; Nullable = $true; Required = $true }
                LegacyLapsExpiration     = @{ Type = 'String'; Nullable = $true; Required = $true }
                WindowsLapsExpiration    = @{ Type = 'String'; Nullable = $true; Required = $true }
            }
        }
        ServiceAccount = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                SamAccountName              = @{ Type = 'String'; Nullable = $true; Required = $true }
                DistinguishedName           = @{ Type = 'String'; Nullable = $true; Required = $true }
                Sid                         = @{ Type = 'String'; Nullable = $true; Required = $true }
                ObjectGuid                  = @{ Type = 'String'; Nullable = $true; Required = $true }
                WellKnown                   = @{ Type = 'String'; Nullable = $true; Required = $true }
                Enabled                     = @{ Type = 'Bool'; Nullable = $true; Required = $true }
                UserAccountControl          = @{ Type = 'Any'; Nullable = $true; Required = $true }
                UacFlags                    = @{ Type = 'StringArray'; Required = $true }
                AdminCount                  = @{ Type = 'Any'; Nullable = $true; Required = $true }
                PrimaryGroupId              = @{ Type = 'Any'; Nullable = $true; Required = $true }
                ServicePrincipalNames       = @{ Type = 'StringArray'; Required = $true }
                AllowedToDelegateTo         = @{ Type = 'StringArray'; Required = $true }
                SupportedEncryptionTypes    = @{ Type = 'Any'; Nullable = $true; Required = $true }
                EncryptionTypes             = @{ Type = 'StringArray'; Required = $true }
                SidHistory                  = @{ Type = 'StringArray'; Required = $true }
                KeyCredentialCount          = @{ Type = 'Any'; Nullable = $true; Required = $true }
                LastLogonTimestamp          = @{ Type = 'String'; Nullable = $true; Required = $true }
                PasswordLastSet             = @{ Type = 'String'; Nullable = $true; Required = $true }
                WhenCreated                 = @{ Type = 'String'; Nullable = $true; Required = $true }
                WhenChanged                 = @{ Type = 'String'; Nullable = $true; Required = $true }
                Kind                        = @{ Type = 'String'; AllowedValues = @('GroupManagedServiceAccount', 'StandaloneManagedServiceAccount'); Required = $true }
                DnsHostName                 = @{ Type = 'String'; Nullable = $true; Required = $true }
                ManagedPasswordIntervalDays = @{ Type = 'Any'; Nullable = $true; Required = $true }
                PasswordReadersSddl         = @{ Type = 'String'; Nullable = $true; Required = $true }
            }
        }
        Group = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                SamAccountName    = @{ Type = 'String'; Nullable = $true; Required = $true }
                DistinguishedName = @{ Type = 'String'; Nullable = $true; Required = $true }
                Sid               = @{ Type = 'String'; Nullable = $true; Required = $true }
                ObjectGuid        = @{ Type = 'String'; Nullable = $true; Required = $true }
                WellKnown         = @{ Type = 'String'; Nullable = $true; Required = $true }
                GroupType         = @{ Type = 'Any'; Nullable = $true; Required = $true }
                GroupScope        = @{ Type = 'String'; Nullable = $true; Required = $true }
                GroupCategory     = @{ Type = 'String'; Nullable = $true; Required = $true }
                AdminCount        = @{ Type = 'Any'; Nullable = $true; Required = $true }
                ManagedBy         = @{ Type = 'String'; Nullable = $true; Required = $true }
                MemberCount       = @{ Type = 'Any'; Nullable = $true; Required = $true }
                MembersComplete   = @{ Type = 'Bool'; Required = $true }
                MembersSource     = @{ Type = 'String'; AllowedValues = @('member', 'memberOf'); Required = $true }
                Members           = @{ Type = 'StringArray'; Required = $true }
                SidHistory        = @{ Type = 'StringArray'; Required = $true }
                WhenCreated       = @{ Type = 'String'; Nullable = $true; Required = $true }
                WhenChanged       = @{ Type = 'String'; Nullable = $true; Required = $true }
            }
        }
        GroupPolicy = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                Guid                  = @{ Type = 'String'; Nullable = $true; Required = $true }
                DisplayName           = @{ Type = 'String'; Nullable = $true; Required = $true }
                DistinguishedName     = @{ Type = 'String'; Nullable = $true; Required = $true }
                ObjectGuid            = @{ Type = 'String'; Nullable = $true; Required = $true }
                FileSysPath           = @{ Type = 'String'; Nullable = $true; Required = $true }
                Flags                 = @{ Type = 'Any'; Nullable = $true; Required = $true }
                Status                = @{ Type = 'String'; Nullable = $true; Required = $true }
                UserVersion           = @{ Type = 'Any'; Nullable = $true; Required = $true }
                ComputerVersion       = @{ Type = 'Any'; Nullable = $true; Required = $true }
                MachineExtensionNames = @{ Type = 'String'; Nullable = $true; Required = $true }
                UserExtensionNames    = @{ Type = 'String'; Nullable = $true; Required = $true }
                WmiFilter             = @{ Type = 'String'; Nullable = $true; Required = $true }
                WhenCreated           = @{ Type = 'String'; Nullable = $true; Required = $true }
                WhenChanged           = @{ Type = 'String'; Nullable = $true; Required = $true }
            }
        }
        GpoLink = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                ContainerDistinguishedName = @{ Type = 'String'; Nullable = $true; Required = $true }
                ContainerType              = @{ Type = 'String'; AllowedValues = @('Domain', 'OrganizationalUnit', 'Site'); Required = $true }
                GpoGuid                    = @{ Type = 'String'; Nullable = $true; Required = $true }
                GpoDistinguishedName       = @{ Type = 'String'; Nullable = $true; Required = $true }
                Enabled                    = @{ Type = 'Bool'; Required = $true }
                Enforced                   = @{ Type = 'Bool'; Required = $true }
                LinkOrder                  = @{ Type = 'Any'; Nullable = $true; Required = $true }
            }
        }
        SysvolPolicy = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                Guid                    = @{ Type = 'String'; Nullable = $true; Required = $true }
                Path                    = @{ Type = 'String'; Nullable = $true; Required = $true }
                FolderExists            = @{ Type = 'Bool'; Required = $true }
                HasGroupPolicyContainer = @{ Type = 'Bool'; Required = $true }
                FileCount               = @{ Type = 'Any'; Nullable = $true; Required = $true }
                GptVersion              = @{ Type = 'Any'; Nullable = $true; Required = $true }
                UserVersion             = @{ Type = 'Any'; Nullable = $true; Required = $true }
                ComputerVersion         = @{ Type = 'Any'; Nullable = $true; Required = $true }
                SecurityTemplate        = @{ Type = 'Any'; Nullable = $true; Required = $true }
                Preferences             = @{ Type = 'Array'; Items = @{ Type = 'Hashtable'; AllowUnknownKeys = $false; Keys = @{ File = @{ Type = 'String' }; Kind = @{ Type = 'String' }; Size = @{ Type = 'Any' }; Sha256 = @{ Type = 'String'; Pattern = '^[0-9a-f]{64}$' }; HasCpassword = @{ Type = 'Bool' } } }; Required = $true }
                Scripts                 = @{ Type = 'Array'; Items = @{ Type = 'Hashtable'; AllowUnknownKeys = $false; Keys = @{ Scope = @{ Type = 'String'; AllowedValues = @('Machine', 'User') }; Kind = @{ Type = 'String' }; Order = @{ Type = 'Any' }; Command = @{ Type = 'String'; Nullable = $true } } }; Required = $true }
                ReadErrors              = @{ Type = 'StringArray'; Required = $true }
            }
        }
        Acl = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                DistinguishedName = @{ Type = 'String'; Nullable = $true; Required = $true }
                ObjectGuid        = @{ Type = 'String'; Nullable = $true; Required = $true }
                ObjectClass       = @{ Type = 'String'; Nullable = $true; Required = $true }
                Reason            = @{ Type = 'String'; Nullable = $true; Required = $true }
                Owner             = @{ Type = 'String'; Nullable = $true; Required = $true }
                Sddl              = @{ Type = 'String'; Nullable = $true; Required = $true }
            }
        }
        PermissionFilter = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                Version        = @{ Type = 'String'; Required = $true }
                SkippedSids    = @{ Type = 'StringArray'; Required = $true }
                Attributes     = @{ Type = 'StringArray'; Required = $true }
                ExtendedRights = @{ Type = 'StringArray'; Required = $true }
                Confidential   = @{ Type = 'StringArray'; Required = $true }
                Guids          = @{ Type = 'StringArray'; Required = $true }
            }
        }
        ClassDefault = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                Class = @{ Type = 'String'; Required = $true }
                Guid  = @{ Type = 'String'; Nullable = $true; Required = $true }
                Aces  = @{ Type = 'Array'; Items = @{ Type = 'Hashtable'; AllowUnknownKeys = $false; Keys = @{ Kind = @{ Type = 'String'; AllowedValues = @('Allow', 'Deny') }; Sid = @{ Type = 'String' }; Mask = @{ Type = 'Any' }; Rights = @{ Type = 'StringArray' }; ObjectType = @{ Type = 'String'; Nullable = $true }; ObjectTypeName = @{ Type = 'String'; Nullable = $true }; InheritedObjectType = @{ Type = 'String'; Nullable = $true }; InheritedObjectTypeName = @{ Type = 'String'; Nullable = $true }; Inherited = @{ Type = 'Bool' }; InheritOnly = @{ Type = 'Bool' }; Inheritable = @{ Type = 'Bool' } } }; Required = $true }
            }
        }
        Permission = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                DistinguishedName = @{ Type = 'String'; Nullable = $true; Required = $true }
                ObjectGuid        = @{ Type = 'String'; Nullable = $true; Required = $true }
                Sid               = @{ Type = 'String'; Nullable = $true; Required = $true }
                ObjectClass       = @{ Type = 'String'; Nullable = $true; Required = $true }
                Owner             = @{ Type = 'String'; Nullable = $true; Required = $true }
                DaclProtected     = @{ Type = 'Bool'; Required = $true }
                AceCount          = @{ Type = 'Any'; Required = $true }
                Aces              = @{ Type = 'Array'; Items = @{ Type = 'Hashtable'; AllowUnknownKeys = $false; Keys = @{ Kind = @{ Type = 'String'; AllowedValues = @('Allow', 'Deny') }; Sid = @{ Type = 'String' }; Mask = @{ Type = 'Any' }; Rights = @{ Type = 'StringArray' }; ObjectType = @{ Type = 'String'; Nullable = $true }; ObjectTypeName = @{ Type = 'String'; Nullable = $true }; InheritedObjectType = @{ Type = 'String'; Nullable = $true }; InheritedObjectTypeName = @{ Type = 'String'; Nullable = $true }; Inherited = @{ Type = 'Bool' }; InheritOnly = @{ Type = 'Bool' }; Inheritable = @{ Type = 'Bool' } } }; Required = $true }
            }
        }
        Tier0Hint = @{
            Type             = 'Hashtable'
            AllowUnknownKeys = $false
            Keys             = @{
                Kind              = @{ Type = 'String'; Required = $true; AllowedValues = @('CertificationAuthority', 'EntraConnectAccount', 'EntraSsoAccount', 'CloudSyncAccount', 'AdfsContainer', 'ConfigMgrContainer', 'ExchangeGroup') }
                Name              = @{ Type = 'String'; Nullable = $true; Required = $true }
                DistinguishedName = @{ Type = 'String'; Nullable = $true; Required = $true }
                ObjectGuid        = @{ Type = 'String'; Nullable = $true; Required = $true }
                Sid               = @{ Type = 'String'; Nullable = $true; Required = $true }
                ServerName        = @{ Type = 'String'; Nullable = $true; Required = $true }
                PasswordLastSet   = @{ Type = 'String'; Nullable = $true; Required = $true }
            }
        }
    }
}
