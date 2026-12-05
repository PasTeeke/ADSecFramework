#Requires -Version 5.1
# Tests unitaires d'ADSF.Audit : audit d'un snapshot existant, audit en une commande sur un
# annuaire simulé (Tests/Helpers/ADSF.TestDirectory.ps1), contrôle des empreintes du résultat.

BeforeAll {
    $repositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'ADSecFramework.psd1') -Force
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'Tests/Helpers/ADSF.TestHelpers.psm1') -Force
    Disable-ADSFTestWarning
    . (Join-Path -Path $repositoryRoot -ChildPath 'Tests/Helpers/ADSF.TestDirectory.ps1')
    $script:FixturePath = Join-Path -Path $repositoryRoot -ChildPath 'Tests/Fixtures/Snapshots/corp.exemple.fr'
}

AfterAll {
    Enable-ADSFTestWarning
    Remove-Module -Name 'ADSecFramework', 'ADSF.TestHelpers' -Force -ErrorAction SilentlyContinue
}

Describe 'Invoke-ADSFAudit -SnapshotPath' {
    BeforeAll {
        $script:Run = Join-Path -Path $TestDrive -ChildPath 'RUN-TEST'
        $snapshot = Join-Path -Path $script:Run -ChildPath 'Snapshot/SNP-TEST'
        $null = New-Item -Path $snapshot -ItemType Directory -Force
        Copy-Item -Path (Join-Path -Path $script:FixturePath -ChildPath '*') -Destination $snapshot
        $script:Result = Invoke-ADSFAudit -SnapshotPath $snapshot -Confirm:$false 6>$null
    }

    It 'écrit le résultat dans le dossier de session du snapshot' {
        $script:Result.Path | Should -BeLike (Join-Path -Path $script:Run -ChildPath 'Audit/AUD-*')
        foreach ($name in @('report.html', 'findings.csv', 'findings.json', 'summary.json', 'manifest.json')) {
            Test-Path -LiteralPath (Join-Path -Path $script:Result.Path -ChildPath $name) | Should -BeTrue -Because $name
        }
    }

    It 'écrit le graphe et les chemins de contrôle, empreintes comprises' {
        $graph = [System.IO.File]::ReadAllText((Join-Path -Path $script:Result.Path -ChildPath 'graph.json')) | ConvertFrom-Json
        @($graph.Paths.Principal | Sort-Object) | Should -Be @('GG-Lyon', 'GG-Paris', 'j.martin')
        @($graph.Assets.Name) | Should -Contain 'SRV-SYNC$'
        $manifest = [System.IO.File]::ReadAllText((Join-Path -Path $script:Result.Path -ChildPath 'manifest.json')) | ConvertFrom-Json
        $manifest.Files.'graph.json' | Should -Not -BeNullOrEmpty
        $manifest.Files.'paths.csv' | Should -Not -BeNullOrEmpty
        $html = [System.IO.File]::ReadAllText((Join-Path -Path $script:Result.Path -ChildPath 'report.html'))
        $html | Should -Match 'id="chemins"'
        $html | Should -Match 'id="actifs"'
    }

    It 'refuse des chemins modifiés après l''audit (ADSF.AUD.004)' {
        $copy = Join-Path -Path $TestDrive -ChildPath 'chemins-alteres'
        Copy-Item -LiteralPath $script:Result.Path -Destination $copy -Recurse
        Add-Content -LiteralPath (Join-Path -Path $copy -ChildPath 'paths.csv') -Value 'ligne ajoutée'
        { Get-ADSFAuditResult -Path $copy } | Should -Throw -ErrorId 'ADSF.AUD.004*'
    }

    It 'évalue les 54 règles et calcule le score' {
        $script:Result.RuleCount | Should -Be 54
        $script:Result.Global | Should -Be 100
        $script:Result.NonCompliant | Should -BeGreaterThan 0
    }

    It 'relit le dernier audit d''une session et en vérifie les empreintes' {
        $read = Get-ADSFAuditResult -Path $script:Run
        $read.AuditId | Should -Be $script:Result.AuditId
        @($read.Findings).Count | Should -Be 54
    }

    It 'refuse un résultat modifié après l''audit (ADSF.AUD.004)' {
        $copy = Join-Path -Path $TestDrive -ChildPath 'altere'
        Copy-Item -LiteralPath $script:Result.Path -Destination $copy -Recurse
        Add-Content -LiteralPath (Join-Path -Path $copy -ChildPath 'findings.csv') -Value 'ligne ajoutée'
        { Get-ADSFAuditResult -Path $copy } | Should -Throw -ErrorId 'ADSF.AUD.004*'
    }

    It 'lève ADSF.AUD.003 pour un dossier sans audit' {
        { Get-ADSFAuditResult -Path $TestDrive } | Should -Throw -ErrorId 'ADSF.AUD.003*'
    }

    It 'n''écrit rien avec -WhatIf' {
        $before = @(Get-ChildItem -LiteralPath (Join-Path -Path $script:Run -ChildPath 'Audit')).Count
        $null = Invoke-ADSFAudit -SnapshotPath (Join-Path -Path $script:Run -ChildPath 'Snapshot/SNP-TEST') -WhatIf
        @(Get-ChildItem -LiteralPath (Join-Path -Path $script:Run -ChildPath 'Audit')).Count | Should -Be $before
    }
}

Describe 'Invoke-ADSFAudit -Client' {
    BeforeAll {
        Reset-TestDirectory
        Register-DirectoryMock
    }

    AfterEach {
        Close-TestMission
    }

    It 'réutilise la session ouverte pour le même client, sans la fermer' {
        $context = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'session')
        $result = Invoke-ADSFAudit -Client 'ClientA' -Confirm:$false 6>$null
        $result.Path | Should -BeLike (Join-Path -Path $context.OutputPath -ChildPath 'Audit/AUD-*')
        $result.RuleCount | Should -Be 54
        (Get-ADSFContext).RunId | Should -Be $context.RunId
    }

    It 'refuse d''auditer un autre client que celui de la session ouverte (ADSF.AUD.001)' {
        $null = Open-TestMission -Root (Join-Path -Path $TestDrive -ChildPath 'autre')
        { Invoke-ADSFAudit -Client 'ClientB' -Confirm:$false } | Should -Throw -ErrorId 'ADSF.AUD.001*'
    }

    It 'ouvre puis ferme la session quand aucune n''est ouverte' {
        $environment = New-ADSFTestEnvironment -Root (Join-Path -Path $TestDrive -ChildPath 'seule')
        $result = Invoke-ADSFAudit -Client 'ClientA' -Credential (New-ADSFTestCredential) -SettingsPath $environment.SettingsPath -Confirm:$false 6>$null
        $result.RuleCount | Should -Be 54
        Test-Path -LiteralPath $result.ReportPath | Should -BeTrue
        Get-ADSFContext -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
    }
}
