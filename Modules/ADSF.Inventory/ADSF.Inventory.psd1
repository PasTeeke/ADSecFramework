@{
    RootModule           = 'ADSF.Inventory.psm1'
    ModuleVersion        = '0.3.0'
    GUID                 = 'e47a2c9d-81f3-4b6e-a0d5-6c19f8b3e274'
    Author               = 'ADSecFramework'
    CompanyName          = 'ADSecFramework'
    Copyright            = '(c) ADSecFramework. Tous droits réservés.'
    Description          = 'ADSecFramework - collecte en lecture seule des objets, ACL, GPO et SYSVOL ; écriture, contrôle et relecture du snapshot (un fichier NDJSON par collection, manifeste haché). Dépend d''ADSF.Logging, d''ADSF.Configuration, d''ADSF.Core et d''ADSF.Discovery.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    FunctionsToExport    = @(
        'Get-ADSFCollection'
        'Import-ADSFSnapshot'
        'New-ADSFSnapshot'
        'Test-ADSFSnapshot'
    )
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
    PrivateData          = @{
        PSData = @{
            Tags = @('ActiveDirectory', 'Security', 'Audit', 'Inventory', 'Snapshot')
        }
    }
}
