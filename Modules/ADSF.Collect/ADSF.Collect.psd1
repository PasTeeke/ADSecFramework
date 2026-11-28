@{
    RootModule           = 'ADSF.Collect.psm1'
    ModuleVersion        = '0.2.0'
    GUID                 = 'b3e9d4a1-6c2f-4e7b-8a15-3f0c9d2e6b48'
    Author               = 'ADSecFramework'
    CompanyName          = 'ADSecFramework'
    Copyright            = '(c) ADSecFramework. Tous droits réservés.'
    Description          = 'ADSecFramework - collecte en lecture seule de l''annuaire : instantané de la forêt, du domaine, des contrôleurs, des approbations, des OU, comptes, groupes, GPO, sites et ACL des objets sensibles, avec empreinte SHA-256. Dépend d''ADSF.Logging, d''ADSF.Configuration et d''ADSF.Core.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    FunctionsToExport    = @(
        'Get-ADSFCollector'
        'Get-ADSFSnapshot'
        'Invoke-ADSFCollection'
        'Test-ADSFSnapshotIntegrity'
    )
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
    PrivateData          = @{
        PSData = @{
            Tags = @('ActiveDirectory', 'Security', 'Audit', 'Inventory')
        }
    }
}
