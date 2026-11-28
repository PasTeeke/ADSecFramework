@{
    RootModule           = 'ADSF.Configuration.psm1'
    ModuleVersion        = '0.1.0'
    GUID                 = 'b4e81f2d-6c3a-49d7-8e15-0f7a2d9c3b68'
    Author               = 'ADSecFramework'
    CompanyName          = 'ADSecFramework'
    Copyright            = '(c) ADSecFramework. Tous droits réservés.'
    Description          = 'ADSecFramework - paramètres, profils clients, fiches de mission, schémas de validation et conventions de nommage. Dépend d''ADSF.Logging.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    FunctionsToExport    = @(
        'Get-ADSFClientProfile'
        'Get-ADSFNamingConvention'
        'Get-ADSFSetting'
        'New-ADSFClientProfile'
        'Test-ADSFConfiguration'
    )
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
    PrivateData          = @{
        PSData = @{
            Tags = @('ActiveDirectory', 'Security', 'Configuration')
        }
    }
}
