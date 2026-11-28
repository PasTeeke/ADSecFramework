@{
    RootModule           = 'ADSF.Discovery.psm1'
    ModuleVersion        = '0.2.0'
    GUID                 = 'b3e9d4a1-6c2f-4e7b-8a15-3f0c9d2e6b48'
    Author               = 'ADSecFramework'
    CompanyName          = 'ADSecFramework'
    Copyright            = '(c) ADSecFramework. Tous droits réservés.'
    Description          = 'ADSecFramework - topologie en lecture seule : forêt, domaine, DC, niveaux fonctionnels, FSMO, sites, approbations et schéma. Dépend d''ADSF.Logging, d''ADSF.Configuration et d''ADSF.Core.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    FunctionsToExport    = @(
        'Get-ADSFTopology'
        'Test-ADSFTopologyLevel'
    )
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
    PrivateData          = @{
        PSData = @{
            Tags = @('ActiveDirectory', 'Security', 'Audit', 'Topology')
        }
    }
}
