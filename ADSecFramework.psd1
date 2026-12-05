@{
    RootModule           = 'ADSecFramework.psm1'
    ModuleVersion        = '0.3.0'
    GUID                 = '7c1e5f0a-3b2d-4e8a-9f61-2d8c4b7a1e35'
    Author               = 'ADSecFramework'
    CompanyName          = 'ADSecFramework'
    Copyright            = '(c) ADSecFramework. Tous droits réservés.'
    Description          = 'ADSecFramework - framework de sécurisation, de tiering et d''audit Active Directory. Méta-module : charge les modules ADSF.* dans l''ordre des couches.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    # Fonctions des modules ADSF.*, listées pour le chargement automatique : taper
    # Invoke-ADSFAudit dans une nouvelle console charge le framework.
    FunctionsToExport    = @(
        'Add-ADSFPlanOperation'
        'Enter-ADSFMission'
        'Exit-ADSFMission'
        'Export-ADSFPlan'
        'Export-ADSFReport'
        'Export-ADSFRuleDocumentation'
        'Get-ADSFAuditResult'
        'Get-ADSFClientProfile'
        'Get-ADSFCollection'
        'Get-ADSFContext'
        'Get-ADSFControlPath'
        'Get-ADSFExecutionHost'
        'Get-ADSFLog'
        'Get-ADSFNamingConvention'
        'Get-ADSFPlanHash'
        'Get-ADSFRule'
        'Get-ADSFSetting'
        'Get-ADSFTopology'
        'Import-ADSFPlan'
        'Import-ADSFSnapshot'
        'Invoke-ADSFAudit'
        'Invoke-ADSFRuleEvaluation'
        'Measure-ADSFScore'
        'New-ADSFClientProfile'
        'New-ADSFErrorRecord'
        'New-ADSFPlan'
        'New-ADSFSnapshot'
        'New-ADSFValidationIssue'
        'New-ADSFValidationResult'
        'Remove-ADSFMissionData'
        'Resolve-ADSFWellKnownPrincipal'
        'Start-ADSFLogSession'
        'Stop-ADSFLogSession'
        'Test-ADSFConfiguration'
        'Test-ADSFIntegrity'
        'Test-ADSFLogIntegrity'
        'Test-ADSFPrerequisite'
        'Test-ADSFRuleCatalog'
        'Test-ADSFSnapshot'
        'Test-ADSFTopologyLevel'
        'Write-ADSFLog'
    )
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
    PrivateData          = @{
        PSData = @{
            Tags         = @('ActiveDirectory', 'Security', 'Tiering', 'Audit', 'ANSSI')
            ReleaseNotes = 'Lot 2 - audit : ADSF.Rules (42 règles), ADSF.Reporting (rapport HTML et CSV), ADSF.Audit (Invoke-ADSFAudit, audit en une commande). Lot 1 - connaissance : ADSF.Discovery (topologie) et ADSF.Inventory (snapshot de l''annuaire et du SYSVOL). Lot 0 - fondations : ADSF.Logging, ADSF.Configuration, ADSF.Core.'
        }
    }
}
