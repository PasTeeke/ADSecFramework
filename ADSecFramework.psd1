@{
    RootModule           = 'ADSecFramework.psm1'
    ModuleVersion        = '0.2.0'
    GUID                 = '7c1e5f0a-3b2d-4e8a-9f61-2d8c4b7a1e35'
    Author               = 'ADSecFramework'
    CompanyName          = 'ADSecFramework'
    Copyright            = '(c) ADSecFramework. Tous droits réservés.'
    Description          = 'ADSecFramework - framework de sécurisation, de tiering et d''audit Active Directory. Méta-module : charge les modules ADSF.* dans l''ordre des couches.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    FunctionsToExport    = @()
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
    PrivateData          = @{
        PSData = @{
            Tags         = @('ActiveDirectory', 'Security', 'Tiering', 'Audit', 'ANSSI')
            ReleaseNotes = 'Lot 1 - connaissance : ADSF.Discovery (topologie) et ADSF.Inventory (snapshot de l''annuaire et du SYSVOL). Lot 0 - fondations : ADSF.Logging, ADSF.Configuration, ADSF.Core.'
        }
    }
}
