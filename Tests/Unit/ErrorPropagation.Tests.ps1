#Requires -Version 5.1
# Propagation des erreurs comme dans une console : chaque appel tourne dans un runspace neuf,
# hors de tout bloc try. Dans une console, une erreur levée par une fonction appelée ne termine
# que l'instruction appelante ; la fonction publique doit la relancer, sinon elle continue avec
# des valeurs nulles et produit des erreurs en cascade. Pester exécute chaque test dans un try,
# qui masque ce comportement : d'où ce runspace séparé.

BeforeAll {
    $script:RepositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    $script:Manifest = Join-Path -Path $script:RepositoryRoot -ChildPath 'ADSecFramework.psd1'

    function script:Invoke-IsolatedCommand {
        param([string]$Command)
        $shell = [powershell]::Create()
        try {
            $script = "Set-StrictMode -Version Latest`n`$ErrorActionPreference = 'Continue'`n`$WarningPreference = 'SilentlyContinue'`nImport-Module -Name '{0}' -Force`n{1}" -f $script:Manifest.Replace("'", "''"), $Command
            $null = $shell.AddScript($script)
            $errors = [System.Collections.Generic.List[object]]::new()
            try {
                $null = $shell.Invoke()
            }
            catch {
                $errors.Add($_.Exception.InnerException.ErrorRecord)
            }
            foreach ($item in $shell.Streams.Error) {
                $errors.Add($item)
            }
            return , $errors.ToArray()
        }
        finally {
            $shell.Dispose()
        }
    }
}

Describe 'Une seule erreur, sans cascade, hors bloc try' {
    It '<Command> lève seulement <Code>' -ForEach @(
        @{ Command = 'Get-ADSFTopology'; Code = 'ADSF.CORE.003' }
        @{ Command = 'Test-ADSFTopologyLevel'; Code = 'ADSF.CORE.003' }
        @{ Command = 'New-ADSFSnapshot'; Code = 'ADSF.CORE.003' }
        @{ Command = "Test-ADSFSnapshot -Path '{0}'"; Code = 'ADSF.INV.002' }
        @{ Command = "Import-ADSFSnapshot -Path '{0}'"; Code = 'ADSF.INV.002' }
        @{ Command = "Import-ADSFSnapshot -Path '{1}'"; Code = 'ADSF.INV.004' }
        @{ Command = "Test-ADSFSnapshot -Path '{2}' -LogPath '{0}'"; Code = 'ADSF.LOG.003' }
        @{ Command = "Test-ADSFLogIntegrity -Path '{0}'"; Code = 'ADSF.LOG.003' }
        @{ Command = "Import-ADSFPlan -Path '{0}'"; Code = 'ADSF.CFG.001' }
    ) {
        $absent = Join-Path -Path $TestDrive -ChildPath 'absent'
        $broken = Join-Path -Path $TestDrive -ChildPath 'illisible'
        $null = New-Item -Path $broken -ItemType Directory -Force
        [System.IO.File]::WriteAllText((Join-Path -Path $broken -ChildPath 'manifest.json'), '{ pas du JSON')
        $fixture = Join-Path -Path $script:RepositoryRoot -ChildPath 'Tests/Fixtures/Snapshots/corp.exemple.fr'
        $errors = Invoke-IsolatedCommand -Command ($Command -f $absent, $broken, $fixture)
        @($errors | ForEach-Object -Process { $_.FullyQualifiedErrorId }) | Should -HaveCount 1
        $errors[0].FullyQualifiedErrorId | Should -BeLike ('{0}*' -f $Code)
    }
}
