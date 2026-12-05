#Requires -Version 5.1
# Tests unitaires d'ADSF.Reporting : encodage HTML, protection du CSV contre les formules.

BeforeAll {
    $repositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'ADSecFramework.psd1') -Force
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'Tests/Helpers/ADSF.TestHelpers.psm1') -Force
    Disable-ADSFTestWarning
    $script:Findings = @(
        [ordered]@{
            RuleId = 'ADSF-ACC-005'; RuleVersion = '1.0'; Name = 'Préauthentification Kerberos désactivée'; Category = 'ACC'; Severity = 'High'; Status = 'NonCompliant'
            Cause = $null; Points = 15; MaxPoints = 15; AffectedCount = 2
            Affected = @(
                [ordered]@{ Name = '<script>alert(1)</script>'; DistinguishedName = 'CN=x,DC=t'; Sid = 'S-1-5-21-1-2-3-1100'; ObjectGuid = $null; Detail = 'a & b' }
                [ordered]@{ Name = '=HYPERLINK("http://exemple")'; DistinguishedName = 'CN=y,DC=t'; Sid = $null; ObjectGuid = $null; Detail = '+cmd' }
            )
            ExceptionCount = 0; Exceptions = @(); ExpiredExceptions = @()
        }
        [ordered]@{
            RuleId = 'ADSF-ACC-003'; RuleVersion = '1.0'; Name = 'Comptes sans mot de passe obligatoire'; Category = 'ACC'; Severity = 'Medium'; Status = 'Compliant'
            Cause = $null; Points = 0; MaxPoints = 5; AffectedCount = 0; Affected = @(); ExceptionCount = 0; Exceptions = @(); ExpiredExceptions = @()
        }
    )
    $script:Score = $script:Findings | ForEach-Object -Process { [pscustomobject]$_ } | Measure-ADSFScore
    $script:Files = @(Export-ADSFReport -Finding $script:Findings -Score $script:Score -Metadata ([ordered]@{ Client = 'ClientA'; Domain = 'lab.test' }) -Rule @(Get-ADSFRule) -Path (Join-Path -Path $TestDrive -ChildPath 'rapport') -Confirm:$false)
    $script:Html = [System.IO.File]::ReadAllText((Join-Path -Path $TestDrive -ChildPath 'rapport/report.html'))
    $script:CsvBytes = [System.IO.File]::ReadAllBytes((Join-Path -Path $TestDrive -ChildPath 'rapport/findings.csv'))
    $script:Csv = [System.IO.File]::ReadAllText((Join-Path -Path $TestDrive -ChildPath 'rapport/findings.csv'))
}

AfterAll {
    Enable-ADSFTestWarning
    Remove-Module -Name 'ADSecFramework', 'ADSF.TestHelpers' -Force -ErrorAction SilentlyContinue
}

Describe 'Export-ADSFReport' {
    It 'écrit report.html et findings.csv' {
        @($script:Files.Name | Sort-Object) | Should -Be @('findings.csv', 'report.html')
    }

    It 'encode les valeurs venant de l''annuaire dans la page HTML' {
        $script:Html | Should -Not -Match '<script>'
        $script:Html | Should -Match '&lt;script&gt;alert\(1\)&lt;/script&gt;'
        $script:Html | Should -Match 'a &amp; b'
    }

    It 'n''utilise aucune ressource externe et interdit les scripts' {
        $script:Html | Should -Not -Match '<script'
        $script:Html | Should -Not -Match '(src|href)="https?://'
        $script:Html | Should -Match 'Content-Security-Policy'
    }

    It 'reprend la remédiation de la règle et la mention d''estimation ANSSI' {
        $script:Html | Should -Match 'Retirer l''indicateur|Retirer l&#39;indicateur'
        $script:Html | Should -Match 'estimation|Estimation'
    }

    It 'écrit le CSV en UTF-8 avec BOM, une ligne par objet en écart' {
        @($script:CsvBytes[0..2]) | Should -Be @(0xEF, 0xBB, 0xBF)
        ($script:Csv -split "`r`n" | Where-Object -FilterScript { $_ -ne '' }).Count | Should -Be 4
    }

    It 'neutralise les valeurs qu''un tableur exécuterait comme formules' {
        $script:Csv | Should -Match ([regex]::Escape('"''=HYPERLINK('))
        $script:Csv | Should -Match ([regex]::Escape('"''+cmd"'))
    }

    It 'n''écrit rien avec -WhatIf' {
        $null = Export-ADSFReport -Finding $script:Findings -Path (Join-Path -Path $TestDrive -ChildPath 'simulation') -WhatIf
        Test-Path -LiteralPath (Join-Path -Path $TestDrive -ChildPath 'simulation') | Should -BeFalse
    }
}

Describe 'Export-ADSFReport -ControlGraph' {
    BeforeAll {
        $step = [pscustomobject]@{ Kind = 'GenericAll'; Detail = $null; To = 'Domain Admins' }
        $paths = foreach ($i in 1..201) {
            [pscustomobject]@{
                Principal = ('<b>u{0:000}' -f $i); PrincipalType = 'User'; DistinguishedName = ('CN=u{0},DC=t' -f $i); Sid = $null; MemberCount = $null
                FirstRight = 'GenericAll'; Target = 'Domain Admins'; TargetReason = 'Groupe'; Hops = 1; Path = ('=u{0}' -f $i); Explanation = 'texte'; Steps = @($step)
            }
        }
        $graph = [pscustomobject]@{
            Paths  = @($paths)
            Assets = @([pscustomobject]@{ Name = 'HV-01'; Source = 'Declared'; Role = 'Déclaré'; Resolved = $false })
        }
        $folder = Join-Path -Path $TestDrive -ChildPath 'graphe'
        $script:GraphFiles = @(Export-ADSFReport -Finding @() -ControlGraph $graph -Path $folder -Confirm:$false)
        $script:GraphHtml = [System.IO.File]::ReadAllText((Join-Path -Path $folder -ChildPath 'report.html'))
        $script:PathsCsv = @([System.IO.File]::ReadAllLines((Join-Path -Path $folder -ChildPath 'paths.csv')))
    }

    It 'écrit aussi paths.csv, une ligne par chemin, protégé contre les formules' {
        @($script:GraphFiles.Name | Sort-Object) | Should -Be @('findings.csv', 'paths.csv', 'report.html')
        $script:PathsCsv.Count | Should -Be 202
        $script:PathsCsv[1] | Should -Match '"''=u1"'
    }

    It 'limite la page aux 200 premiers chemins et renvoie au CSV' {
        ([regex]::Matches($script:GraphHtml, '<li class="cp">')).Count | Should -Be 200
        $script:GraphHtml | Should -Match '200 chemins les plus courts sur 201'
    }

    It 'encode les noms et signale les actifs introuvables' {
        $script:GraphHtml | Should -Not -Match '<b>u001'
        $script:GraphHtml | Should -Match '&lt;b&gt;u001'
        $script:GraphHtml | Should -Match 'HV-01'
        $script:GraphHtml | Should -Match 'Introuvable'
    }
}
