@{
    RootModule           = 'ADSF.Core.psm1'
    ModuleVersion        = '0.2.0'
    GUID                 = '5f2c8a93-1d7e-4f4b-b6a2-9e3d0c8f7a21'
    Author               = 'ADSecFramework'
    CompanyName          = 'ADSecFramework'
    Copyright            = '(c) ADSecFramework. Tous droits réservés.'
    Description          = 'ADSecFramework - sessions de mission, contrôles avant opération, résolution des identités par SID, machine d''exécution, intégrité du framework, modèle de plan et purge des données de mission. Dépend d''ADSF.Logging et d''ADSF.Configuration.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    FunctionsToExport    = @(
        'Add-ADSFPlanOperation'
        'Enter-ADSFMission'
        'Exit-ADSFMission'
        'Export-ADSFPlan'
        'Get-ADSFContext'
        'Get-ADSFExecutionHost'
        'Get-ADSFPlanHash'
        'Import-ADSFPlan'
        'New-ADSFPlan'
        'Remove-ADSFMissionData'
        'Resolve-ADSFWellKnownPrincipal'
        'Test-ADSFIntegrity'
        'Test-ADSFPrerequisite'
    )
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
    PrivateData          = @{
        PSData = @{
            Tags = @('ActiveDirectory', 'Security', 'Tiering')
        }
    }
}
