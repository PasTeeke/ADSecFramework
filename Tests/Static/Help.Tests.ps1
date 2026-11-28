#Requires -Version 5.1
# Aide intégrée : chaque fonction publique documente son objet, sa description, chacun de
# ses paramètres et au moins un exemple ; chaque fonction privée a au moins un synopsis.

BeforeDiscovery {
    Import-Module -Name (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Helpers/ADSF.TestHelpers.psm1') -Force
    $script:Functions = [System.Collections.Generic.List[hashtable]]::new()
    foreach ($file in Get-ADSFTestSourceFile -Scope Product -Extension '.ps1', '.psm1') {
        $parsed = Get-ADSFTestAst -Path $file.FullName
        $definitions = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }
        foreach ($definition in $definitions) {
            $script:Functions.Add(@{
                    Name     = $definition.Name
                    File     = (Get-ADSFTestRelativePath -Path $file.FullName)
                    Path     = $file.FullName
                    IsPublic = ($file.Directory.Name -eq 'Public')
                })
        }
    }
    $script:PublicFunctions = @($script:Functions | Where-Object -FilterScript { $_.IsPublic })
}

BeforeAll {
    Import-Module -Name (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Helpers/ADSF.TestHelpers.psm1') -Force

    function script:Get-FunctionDefinition {
        param([string]$Path, [string]$Name)
        $parsed = Get-ADSFTestAst -Path $Path
        return @(Find-ADSFTestAst -Ast $parsed.Ast -Predicate {
                param($n)
                $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $Name
            })[0]
    }
}

Describe 'Aide des fonctions' {
    It '<Name> (<File>) a un synopsis' -ForEach $script:Functions {
        $definition = Get-FunctionDefinition -Path $Path -Name $Name
        $help = $definition.GetHelpContent()
        $help | Should -Not -BeNullOrEmpty
        $help.Synopsis | Should -Not -BeNullOrEmpty
    }

    It '<Name> a une description et au moins un exemple' -ForEach $script:PublicFunctions {
        $help = (Get-FunctionDefinition -Path $Path -Name $Name).GetHelpContent()
        $help.Description | Should -Not -BeNullOrEmpty
        @($help.Examples).Count | Should -BeGreaterThan 0
    }

    It '<Name> documente chacun de ses paramètres' -ForEach $script:PublicFunctions {
        $definition = Get-FunctionDefinition -Path $Path -Name $Name
        $help = $definition.GetHelpContent()
        $documented = @($help.Parameters.Keys | ForEach-Object -Process { $_.ToUpperInvariant() })
        $declared = @()
        if ($null -ne $definition.Body.ParamBlock) {
            $declared = @($definition.Body.ParamBlock.Parameters | ForEach-Object -Process { $_.Name.VariablePath.UserPath })
        }
        $missing = @($declared | Where-Object -FilterScript { $documented -notcontains $_.ToUpperInvariant() })
        $missing | Should -BeNullOrEmpty
        $declaredUpper = @($declared | ForEach-Object -Process { $_.ToUpperInvariant() })
        $extra = @($documented | Where-Object -FilterScript { $declaredUpper -notcontains $_ })
        $extra | Should -BeNullOrEmpty
    }

    It '<Name> déclare CmdletBinding et OutputType' -ForEach $script:PublicFunctions {
        $definition = Get-FunctionDefinition -Path $Path -Name $Name
        $attributes = @($definition.Body.ParamBlock.Attributes | ForEach-Object -Process { $_.TypeName.Name })
        $attributes | Should -Contain 'CmdletBinding'
        $attributes | Should -Contain 'OutputType'
    }
}
