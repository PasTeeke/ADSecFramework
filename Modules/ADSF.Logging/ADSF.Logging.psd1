@{
    RootModule           = 'ADSF.Logging.psm1'
    ModuleVersion        = '0.1.0'
    GUID                 = '3a9d2c71-8e4f-4b06-a5d3-61f0e2b8c947'
    Author               = 'ADSecFramework'
    CompanyName          = 'ADSecFramework'
    Copyright            = '(c) ADSecFramework. Tous droits réservés.'
    Description          = 'ADSecFramework - journal chaîné, erreurs typées et résultats de validation. Module de fondation sans dépendance.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    FunctionsToExport    = @(
        'Get-ADSFLog'
        'New-ADSFErrorRecord'
        'New-ADSFValidationIssue'
        'New-ADSFValidationResult'
        'Start-ADSFLogSession'
        'Stop-ADSFLogSession'
        'Test-ADSFLogIntegrity'
        'Write-ADSFLog'
    )
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
    PrivateData          = @{
        PSData = @{
            Tags = @('ActiveDirectory', 'Security', 'Logging')
        }
    }
}
