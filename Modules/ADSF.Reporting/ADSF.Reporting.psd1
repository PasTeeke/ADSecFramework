@{
    RootModule           = 'ADSF.Reporting.psm1'
    ModuleVersion        = '0.4.0'
    GUID                 = '8e4b1f27-3c9d-4a65-b0e2-5d7f1a9c3e46'
    Author               = 'ADSecFramework'
    CompanyName          = 'ADSecFramework'
    Copyright            = '(c) ADSecFramework. Tous droits réservés.'
    Description          = 'ADSecFramework - rapports d''audit : page HTML autonome et export CSV des constats.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    FunctionsToExport    = @(
        'Export-ADSFReport'
    )
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
    PrivateData          = @{
        PSData = @{
            Tags = @('ActiveDirectory', 'Security', 'Audit', 'Report')
        }
    }
}
