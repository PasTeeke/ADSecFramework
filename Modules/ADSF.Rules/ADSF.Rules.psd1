@{
    RootModule           = 'ADSF.Rules.psm1'
    ModuleVersion        = '0.4.1'
    GUID                 = '2c7d9e41-5b8a-4f36-9d0e-7a1b3c5e8f20'
    Author               = 'ADSecFramework'
    CompanyName          = 'ADSecFramework'
    Copyright            = '(c) ADSecFramework. Tous droits réservés.'
    Description          = 'ADSecFramework - catalogue de règles d''audit, évaluation sur un snapshot, dérogations et scores. Lecture seule : les règles ne lisent que le snapshot.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    FunctionsToExport    = @(
        'Export-ADSFRuleDocumentation'
        'Get-ADSFControlPath'
        'Get-ADSFRule'
        'Invoke-ADSFRuleEvaluation'
        'Measure-ADSFScore'
        'Test-ADSFRuleCatalog'
    )
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
    PrivateData          = @{
        PSData = @{
            Tags = @('ActiveDirectory', 'Security', 'Audit', 'Rules')
        }
    }
}
