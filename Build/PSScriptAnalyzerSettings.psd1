@{
    # Paramètres PSScriptAnalyzer d'ADSecFramework, utilisés par Build-ADSF.ps1 -Task Analyze.
    # Le build échoue sur tout résultat de niveau Error ou Warning ; les résultats Information
    # sont listés dans out\Analyzer.csv sans bloquer.
    Severity            = @('Error', 'Warning', 'Information')
    IncludeDefaultRules = $true
    ExcludeRules        = @()
    Rules               = @{
        # Syntaxe compatible avec Windows PowerShell 5.1 et PowerShell 7.
        PSUseCompatibleSyntax     = @{
            Enable         = $true
            TargetVersions = @('5.1', '7.0')
        }
        PSAvoidUsingCmdletAliases = @{
            AllowList = @()
        }
        PSUseSingularNouns        = @{
            Enable        = $true
            NounAllowList = @('Data')
        }
    }
}
