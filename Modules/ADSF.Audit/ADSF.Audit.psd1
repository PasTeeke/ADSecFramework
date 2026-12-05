@{
    RootModule           = 'ADSF.Audit.psm1'
    ModuleVersion        = '0.4.0'
    GUID                 = '5a2f8c63-9e1b-4d07-8b4a-c6e3f2d1a958'
    Author               = 'ADSecFramework'
    CompanyName          = 'ADSecFramework'
    Copyright            = '(c) ADSecFramework. Tous droits réservés.'
    Description          = 'ADSecFramework - audit en une commande : session, snapshot, évaluation des règles, scores et rapport. Lecture seule.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    FunctionsToExport    = @(
        'Get-ADSFAuditResult'
        'Invoke-ADSFAudit'
    )
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
    PrivateData          = @{
        PSData = @{
            Tags = @('ActiveDirectory', 'Security', 'Audit')
        }
    }
}
