#Requires -Version 5.1
# Cohérence des manifestes : version unique, GUID distincts, fonctions exportées égales aux
# fichiers Public\*.ps1, un fichier par fonction, verbes approuvés et préfixe ADSF.

BeforeDiscovery {
    Import-Module -Name (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Helpers/ADSF.TestHelpers.psm1') -Force
    $root = Get-ADSFTestRepositoryRoot
    $script:Modules = @(Get-ChildItem -LiteralPath (Join-Path -Path $root -ChildPath 'Modules') -Directory | ForEach-Object -Process {
            @{ Name = $_.Name; Folder = $_.FullName; Manifest = (Join-Path -Path $_.FullName -ChildPath ('{0}.psd1' -f $_.Name)) }
        })
    $script:FunctionFiles = @(Get-ChildItem -LiteralPath (Join-Path -Path $root -ChildPath 'Modules') -Recurse -File -Filter '*.ps1' |
            Where-Object -FilterScript { $_.Directory.Name -eq 'Public' } |
            ForEach-Object -Process { @{ Path = $_.FullName; Name = (Get-ADSFTestRelativePath -Path $_.FullName); BaseName = $_.BaseName } })
}

BeforeAll {
    Import-Module -Name (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Helpers/ADSF.TestHelpers.psm1') -Force
    $script:Root = Get-ADSFTestRepositoryRoot
    $script:MetaManifest = Import-PowerShellDataFile -LiteralPath (Join-Path -Path $script:Root -ChildPath 'ADSecFramework.psd1')
    $script:ApprovedVerbs = @(Get-Verb | ForEach-Object -Process { $_.Verb })
}

Describe 'Méta-module ADSecFramework' {
    It 'a un manifeste valide' {
        { Test-ModuleManifest -Path (Join-Path -Path $script:Root -ChildPath 'ADSecFramework.psd1') -ErrorAction Stop } | Should -Not -Throw
    }

    It 'cible PowerShell 5.1 et les deux éditions' {
        $script:MetaManifest.PowerShellVersion | Should -Be '5.1'
        @($script:MetaManifest.CompatiblePSEditions) | Should -Be @('Desktop', 'Core')
    }

    It 'charge tous les modules présents dans Modules' {
        $text = [System.IO.File]::ReadAllText((Join-Path -Path $script:Root -ChildPath 'ADSecFramework.psm1'))
        foreach ($folder in Get-ChildItem -LiteralPath (Join-Path -Path $script:Root -ChildPath 'Modules') -Directory) {
            $text | Should -Match ("'{0}'" -f [regex]::Escape($folder.Name))
        }
    }

    It 'a une version au format x.y.z' {
        $script:MetaManifest.ModuleVersion | Should -Match '^\d+\.\d+\.\d+$'
    }
}

Describe 'Manifeste du module <Name>' -ForEach $script:Modules {
    BeforeAll {
        $script:Data = Import-PowerShellDataFile -LiteralPath $Manifest
        $script:PublicNames = @(Get-ChildItem -LiteralPath (Join-Path -Path $Folder -ChildPath 'Public') -Filter '*.ps1' -File -ErrorAction SilentlyContinue |
                ForEach-Object -Process { $_.BaseName } | Sort-Object)
    }

    It 'est un manifeste valide' {
        { Test-ModuleManifest -Path $Manifest -ErrorAction Stop } | Should -Not -Throw
    }

    It 'porte la version du méta-module' {
        $script:Data.ModuleVersion | Should -Be $script:MetaManifest.ModuleVersion
    }

    It 'a un GUID propre' {
        $script:Data.GUID | Should -Not -Be $script:MetaManifest.GUID
        $others = @(Get-ChildItem -LiteralPath (Join-Path -Path $script:Root -ChildPath 'Modules') -Directory |
                Where-Object -FilterScript { $_.Name -ne $Name } |
                ForEach-Object -Process { (Import-PowerShellDataFile -LiteralPath (Join-Path -Path $_.FullName -ChildPath ('{0}.psd1' -f $_.Name))).GUID })
        $others | Should -Not -Contain $script:Data.GUID
    }

    It 'cible PowerShell 5.1 et les deux éditions' {
        $script:Data.PowerShellVersion | Should -Be '5.1'
        @($script:Data.CompatiblePSEditions) | Should -Be @('Desktop', 'Core')
    }

    It 'exporte exactement les fonctions de Public' {
        @($script:Data.FunctionsToExport | Sort-Object) | Should -Be $script:PublicNames
    }

    It 'n''exporte ni cmdlet, ni variable, ni alias, ni caractère générique' {
        @($script:Data.CmdletsToExport).Count | Should -Be 0
        @($script:Data.VariablesToExport).Count | Should -Be 0
        @($script:Data.AliasesToExport).Count | Should -Be 0
        @($script:Data.FunctionsToExport) | Should -Not -Contain '*'
    }

    It 'a une description' {
        $script:Data.Description | Should -Not -BeNullOrEmpty
    }
}

Describe 'Fichier de fonction <Name>' -ForEach $script:FunctionFiles {
    BeforeAll {
        $parsed = Get-ADSFTestAst -Path $Path
        $script:TopFunctions = @($parsed.Ast.EndBlock.Statements | Where-Object -FilterScript {
                $_ -is [System.Management.Automation.Language.FunctionDefinitionAst]
            })
        $script:OtherStatements = @($parsed.Ast.EndBlock.Statements | Where-Object -FilterScript {
                $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst]
            })
    }

    It 'définit une seule fonction, du nom du fichier' {
        $script:TopFunctions.Count | Should -Be 1
        $script:TopFunctions[0].Name | Should -BeExactly $BaseName
    }

    It 'ne contient aucune instruction hors de la fonction' {
        $script:OtherStatements.Count | Should -Be 0
    }

    It 'utilise un verbe approuvé et le préfixe ADSF' {
        $verb, $noun = $BaseName -split '-', 2
        $script:ApprovedVerbs | Should -Contain $verb
        $noun | Should -Match '^ADSF[A-Z]'
    }
}
