#Requires -Version 5.1
# Tests unitaires d'ADSF.Logging : erreurs typées, résultats de validation, journal chaîné.

BeforeAll {
    $repositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'ADSecFramework.psd1') -Force
    $script:Catalog = Import-PowerShellDataFile -LiteralPath (Join-Path -Path $repositoryRoot -ChildPath 'Modules/ADSF.Logging/Data/ErrorCodes.psd1')
    $script:Utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false

    function script:New-TestLog {
        param([string]$Name = 'test', [string]$MinimumLevel = 'Debug')
        $path = Join-Path -Path $TestDrive -ChildPath ('{0}-{1}.jsonl' -f $Name, [guid]::NewGuid().ToString('N').Substring(0, 8))
        $null = Start-ADSFLogSession -RunId 'RUN-20261121-100000-abcd' -Path $path -Client 'ClientA' -Mission 'M-2026-014' -MinimumLevel $MinimumLevel -Confirm:$false
        return $path
    }
}

AfterAll {
    Remove-Module -Name 'ADSecFramework' -Force -ErrorAction SilentlyContinue
}

Describe 'Catalogue des codes d''erreur' {
    It 'chaque code a le format ADSF.MODULE.NNN' {
        foreach ($code in $script:Catalog.Keys) {
            $code | Should -Match '^ADSF\.[A-Z]+\.\d{3}$'
        }
    }

    It 'chaque code a un message et une catégorie ErrorCategory valide' {
        foreach ($code in $script:Catalog.Keys) {
            $entry = $script:Catalog[$code]
            $entry.Message | Should -Not -BeNullOrEmpty
            { [System.Enum]::Parse([System.Management.Automation.ErrorCategory], $entry.Category) } | Should -Not -Throw
        }
    }
}

Describe 'New-ADSFErrorRecord' {
    It 'produit un ErrorRecord dont l''identifiant est le code' {
        $record = New-ADSFErrorRecord -Code 'ADSF.LOG.003' -MessageData @('/tmp/absent.jsonl') -TargetObject 'cible'
        $record | Should -BeOfType ([System.Management.Automation.ErrorRecord])
        $record.FullyQualifiedErrorId | Should -Be 'ADSF.LOG.003'
        $record.Exception.Message | Should -BeLike '`[ADSF.LOG.003`] *'
        $record.Exception.Message | Should -BeLike '*/tmp/absent.jsonl*'
        $record.TargetObject | Should -Be 'cible'
        [string]$record.CategoryInfo.Category | Should -Be $script:Catalog['ADSF.LOG.003'].Category
    }

    It 'conserve l''exception d''origine' {
        $inner = New-Object -TypeName System.IO.IOException -ArgumentList 'disque plein'
        $record = New-ADSFErrorRecord -Code 'ADSF.LOG.002' -MessageData @('x', 'y') -Exception $inner
        $record.Exception.InnerException | Should -Be $inner
    }

    It 'accepte une catégorie explicite' {
        $record = New-ADSFErrorRecord -Code 'ADSF.LOG.003' -MessageData @('x') -Category 'PermissionDenied'
        [string]$record.CategoryInfo.Category | Should -Be 'PermissionDenied'
    }

    It 'signale un code inconnu sans échouer' {
        $record = New-ADSFErrorRecord -Code 'ADSF.TEST.999'
        $record.Exception.Message | Should -BeLike '*ADSF.TEST.999*'
        [string]$record.CategoryInfo.Category | Should -Be 'NotSpecified'
    }

    It 'refuse un code mal formé' {
        { New-ADSFErrorRecord -Code 'LOG-3' } | Should -Throw
    }
}

Describe 'New-ADSFValidationResult' {
    It 'déduit Fail des erreurs' {
        $issue = New-ADSFValidationIssue -Path 'A.B' -Message 'manquant' -Code 'ADSF.CFG.007'
        $result = New-ADSFValidationResult -Name 'Test' -Errors @($issue)
        $result.Status | Should -Be 'Fail'
        $result.Valid | Should -BeFalse
        @($result.Errors).Count | Should -Be 1
        $result.Errors[0].Path | Should -Be 'A.B'
    }

    It 'déduit Warn des avertissements seuls' {
        $issue = New-ADSFValidationIssue -Path 'A' -Message 'attention'
        $result = New-ADSFValidationResult -Name 'Test' -Warnings @($issue)
        $result.Status | Should -Be 'Warn'
        $result.Valid | Should -BeTrue
    }

    It 'déduit Pass sans erreur ni avertissement' {
        $result = New-ADSFValidationResult -Name 'Test'
        $result.Status | Should -Be 'Pass'
        $result.Valid | Should -BeTrue
        @($result.Errors).Count | Should -Be 0
    }

    It 'respecte un statut explicite' {
        (New-ADSFValidationResult -Name 'Test' -Status 'Fail' -Message 'non').Status | Should -Be 'Fail'
    }
}

Describe 'Journal chaîné' {
    AfterEach {
        $null = Stop-ADSFLogSession -Confirm:$false -WarningAction SilentlyContinue
    }

    It 'écrit des lignes chaînées et vérifiables' {
        $path = New-TestLog
        Write-ADSFLog -Message 'premier' -Module 'ADSF.Test' -Action 'Test.One'
        Write-ADSFLog -Message 'deuxième' -Level 'Warning' -Module 'ADSF.Test' -Target 'CN=x' -RuleId 'ADSF-TEST-001'
        $session = Stop-ADSFLogSession -Confirm:$false
        $session.Closed | Should -BeTrue
        $lines = [System.IO.File]::ReadAllLines($path, $script:Utf8NoBom)
        $lines.Count | Should -Be 4
        $first = $lines[0] | ConvertFrom-Json
        $first.Seq | Should -Be 1
        $first.PrevHash | Should -Be ('0' * 64)
        $second = $lines[1] | ConvertFrom-Json
        $second.PrevHash | Should -Be $first.Hash
        foreach ($line in $lines) {
            $line | Should -Match ',"Hash":"[0-9a-f]{64}"\}$'
        }
        Test-Path -LiteralPath ($path + '.final.json') | Should -BeTrue
        $result = Test-ADSFLogIntegrity -Path $path
        $result.Status | Should -Be 'Pass'
    }

    It 'détecte une ligne modifiée' {
        $path = New-TestLog
        Write-ADSFLog -Message 'original' -Module 'ADSF.Test'
        $null = Stop-ADSFLogSession -Confirm:$false
        $text = [System.IO.File]::ReadAllText($path, $script:Utf8NoBom).Replace('original', 'modifie')
        [System.IO.File]::WriteAllText($path, $text, $script:Utf8NoBom)
        (Test-ADSFLogIntegrity -Path $path).Status | Should -Be 'Fail'
    }

    It 'détecte une ligne supprimée' {
        $path = New-TestLog
        Write-ADSFLog -Message 'a' -Module 'ADSF.Test'
        Write-ADSFLog -Message 'b' -Module 'ADSF.Test'
        $null = Stop-ADSFLogSession -Confirm:$false
        $lines = [System.Collections.Generic.List[string]]::new([string[]][System.IO.File]::ReadAllLines($path, $script:Utf8NoBom))
        $lines.RemoveAt(1)
        [System.IO.File]::WriteAllText($path, (($lines.ToArray() -join "`n") + "`n"), $script:Utf8NoBom)
        (Test-ADSFLogIntegrity -Path $path).Status | Should -Be 'Fail'
    }

    It 'détecte une troncature en fin de journal grâce au fichier de clôture' {
        $path = New-TestLog
        Write-ADSFLog -Message 'a' -Module 'ADSF.Test'
        Write-ADSFLog -Message 'b' -Module 'ADSF.Test'
        $null = Stop-ADSFLogSession -Confirm:$false
        $lines = [System.IO.File]::ReadAllLines($path, $script:Utf8NoBom)
        [System.IO.File]::WriteAllText($path, ((($lines | Select-Object -First ($lines.Count - 1)) -join "`n") + "`n"), $script:Utf8NoBom)
        (Test-ADSFLogIntegrity -Path $path).Status | Should -Be 'Fail'
    }

    It 'reprend un journal existant en continuant la chaîne' {
        $path = New-TestLog
        Write-ADSFLog -Message 'avant' -Module 'ADSF.Test'
        $null = Stop-ADSFLogSession -Confirm:$false
        $null = Start-ADSFLogSession -RunId 'RUN-20261121-100000-abcd' -Path $path -Client 'ClientA' -Mission 'M-2026-014' -Confirm:$false
        Test-Path -LiteralPath ($path + '.final.json') | Should -BeFalse
        Write-ADSFLog -Message 'après' -Module 'ADSF.Test'
        $null = Stop-ADSFLogSession -Confirm:$false
        $entries = @(Get-ADSFLog -Path $path)
        $entries.Count | Should -Be 6
        $entries[-1].Seq | Should -Be 6
        (Test-ADSFLogIntegrity -Path $path).Status | Should -Be 'Pass'
        ($entries | Where-Object -FilterScript { $_.Action -eq 'Session.Start' } | Select-Object -Last 1).Data.Resumed | Should -BeTrue
    }

    It 'refuse d''ouvrir une deuxième session' {
        $null = New-TestLog
        { Start-ADSFLogSession -RunId 'RUN-20261121-100000-abce' -Path (Join-Path -Path $TestDrive -ChildPath 'autre.jsonl') -Client 'ClientA' -Mission 'M-2026-014' -Confirm:$false } |
            Should -Throw -ErrorId 'ADSF.LOG.004*'
    }

    It 'masque les secrets mais pas les attributs autorisés' {
        $path = New-TestLog
        $secure = New-Object -TypeName System.Security.SecureString
        $credential = New-Object -TypeName System.Management.Automation.PSCredential -ArgumentList 'CORP\audit', $secure
        $entry = Write-ADSFLog -Message 'secrets' -Module 'ADSF.Test' -PassThru -Data ([ordered]@{
                Password     = 'P@ssw0rd!'
                ApiToken     = 'abc'
                Nested       = @{ clientSecret = 'xyz'; Name = 'visible' }
                Cred         = $credential
                Secure       = $secure
                tokenGroups  = 'S-1-5-32-544'
                RegistryKey  = 'HKLM\SOFTWARE'
            })
        $entry.Data['Password'] | Should -Be '***'
        $entry.Data['ApiToken'] | Should -Be '***'
        $entry.Data['Nested']['clientSecret'] | Should -Be '***'
        $entry.Data['Nested']['Name'] | Should -Be 'visible'
        $entry.Data['Cred'] | Should -Be '***'
        $entry.Data['Secure'] | Should -Be '***'
        $entry.Data['tokenGroups'] | Should -Be 'S-1-5-32-544'
        $entry.Data['RegistryKey'] | Should -Be 'HKLM\SOFTWARE'
        $null = Stop-ADSFLogSession -Confirm:$false
        [System.IO.File]::ReadAllText($path, $script:Utf8NoBom) | Should -Not -Match 'P@ssw0rd|xyz'
    }

    It 'normalise dates et GUID' {
        $null = New-TestLog
        $date = New-Object -TypeName System.DateTime -ArgumentList 2026, 11, 21, 10, 30, 0, ([System.DateTimeKind]::Utc)
        $guid = [guid]'0f8fad5b-d9cb-469f-a165-70867728950e'
        $entry = Write-ADSFLog -Message 'types' -Module 'ADSF.Test' -PassThru -Data ([ordered]@{ When = $date; Id = $guid })
        $entry.Data['When'] | Should -Be '2026-11-21T10:30:00.000Z'
        $entry.Data['Id'] | Should -Be '0f8fad5b-d9cb-469f-a165-70867728950e'
    }

    # SecurityIdentifier n'existe que sous Windows.
    It 'normalise les SID' -Skip:([System.Environment]::OSVersion.Platform -ne [System.PlatformID]::Win32NT) {
        $null = New-TestLog
        $sid = New-Object -TypeName System.Security.Principal.SecurityIdentifier -ArgumentList 'S-1-5-32-544'
        $entry = Write-ADSFLog -Message 'sid' -Module 'ADSF.Test' -PassThru -Data ([ordered]@{ Sid = $sid })
        $entry.Data['Sid'] | Should -Be 'S-1-5-32-544'
    }

    It 'ignore les entrées sous le niveau minimal' {
        $path = New-TestLog -MinimumLevel 'Warning'
        Write-ADSFLog -Message 'info' -Module 'ADSF.Test'
        Write-ADSFLog -Message 'debug' -Level 'Debug' -Module 'ADSF.Test'
        Write-ADSFLog -Message 'warn' -Level 'Warning' -Module 'ADSF.Test'
        $null = Stop-ADSFLogSession -Confirm:$false
        $messages = @(Get-ADSFLog -Path $path | ForEach-Object -Process { $_.Message })
        $messages | Should -Contain 'warn'
        $messages | Should -Not -Contain 'info'
        $messages | Should -Not -Contain 'debug'
    }

    It 'filtre la lecture par niveau, module et règle' {
        $path = New-TestLog
        Write-ADSFLog -Message 'a' -Module 'ADSF.Alpha' -RuleId 'ADSF-TEST-001'
        Write-ADSFLog -Message 'b' -Level 'Error' -Module 'ADSF.Beta'
        $null = Stop-ADSFLogSession -Confirm:$false
        @(Get-ADSFLog -Path $path -Level 'Error').Message | Should -Be @('b')
        @(Get-ADSFLog -Path $path -Module 'ADSF.Alpha').Message | Should -Be @('a')
        @(Get-ADSFLog -Path $path -RuleId 'ADSF-TEST-001').Message | Should -Be @('a')
    }

    It 'retombe sur le journal fichier seul quand la source du journal Windows est indisponible' {
        Mock -ModuleName 'ADSF.Logging' -CommandName 'Test-ADSFWindowsPlatform' -MockWith { $true }
        Mock -ModuleName 'ADSF.Logging' -CommandName 'Register-ADSFEventLogSource' -MockWith { throw 'Accès refusé.' }
        Mock -ModuleName 'ADSF.Logging' -CommandName 'Write-ADSFEventLogEntry' -MockWith { }
        $path = Join-Path -Path $TestDrive -ChildPath 'eventlog.jsonl'
        $session = Start-ADSFLogSession -RunId 'RUN-20261121-100000-abcd' -Path $path -Client 'ClientA' -Mission 'M-2026-014' -EnableEventLog -Confirm:$false -WarningVariable eventWarnings -WarningAction SilentlyContinue
        $session.EventLogEnabled | Should -BeFalse
        @($eventWarnings).Count | Should -BeGreaterThan 0
        Write-ADSFLog -Message 'fichier seul' -Module 'ADSF.Test'
        Should -Invoke -ModuleName 'ADSF.Logging' -CommandName 'Write-ADSFEventLogEntry' -Times 0 -Exactly -Scope It
        $null = Stop-ADSFLogSession -Confirm:$false
        (Test-ADSFLogIntegrity -Path $path).Status | Should -Be 'Pass'
    }

    It 'copie les événements dans le journal Windows quand la source est disponible' {
        Mock -ModuleName 'ADSF.Logging' -CommandName 'Test-ADSFWindowsPlatform' -MockWith { $true }
        Mock -ModuleName 'ADSF.Logging' -CommandName 'Register-ADSFEventLogSource' -MockWith { }
        Mock -ModuleName 'ADSF.Logging' -CommandName 'Write-ADSFEventLogEntry' -MockWith { }
        $path = Join-Path -Path $TestDrive -ChildPath 'eventlog-ok.jsonl'
        $session = Start-ADSFLogSession -RunId 'RUN-20261121-100000-abcd' -Path $path -Client 'ClientA' -Mission 'M-2026-014' -EnableEventLog -Confirm:$false
        $session.EventLogEnabled | Should -BeTrue
        Write-ADSFLog -Message 'copie' -Level 'Warning' -Module 'ADSF.Test'
        Write-ADSFLog -Message 'détail' -Level 'Debug' -Module 'ADSF.Test'
        Should -Invoke -ModuleName 'ADSF.Logging' -CommandName 'Write-ADSFEventLogEntry' -ParameterFilter { $Level -eq 'Warning' } -Times 1 -Exactly -Scope It
        Should -Invoke -ModuleName 'ADSF.Logging' -CommandName 'Write-ADSFEventLogEntry' -ParameterFilter { $Level -eq 'Debug' } -Times 0 -Exactly -Scope It
    }

    It 'n''écrit rien sans session ouverte' {
        { Write-ADSFLog -Message 'sans session' -Module 'ADSF.Test' } | Should -Not -Throw
        Write-ADSFLog -Message 'sans session' -Module 'ADSF.Test' -PassThru | Should -BeNullOrEmpty
    }

    It 'signale un journal absent' {
        { Test-ADSFLogIntegrity -Path (Join-Path -Path $TestDrive -ChildPath 'absent.jsonl') } | Should -Throw -ErrorId 'ADSF.LOG.003*'
    }
}
