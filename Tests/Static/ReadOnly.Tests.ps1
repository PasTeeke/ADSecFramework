#Requires -Version 5.1
# Règle d'architecture : seul ADSF.Plan (lot ultérieur), à partir d'un plan approuvé, écrit
# dans l'annuaire ou dans les GPO. Les autres modules sont en lecture seule.
# Dans chaque module, les appels au module ActiveDirectory passent tous par
# Private/DirectoryAccess.ps1 : c'est ce qui permet de les simuler dans les tests.

BeforeDiscovery {
    Import-Module -Name (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Helpers/ADSF.TestHelpers.psm1') -Force
    $root = Get-ADSFTestRepositoryRoot
    $script:Files = [System.Collections.Generic.List[hashtable]]::new()
    foreach ($moduleName in Get-ADSFTestReadOnlyModule) {
        $modulePath = Join-Path -Path (Join-Path -Path $root -ChildPath 'Modules') -ChildPath $moduleName
        foreach ($file in Get-ChildItem -LiteralPath $modulePath -Recurse -File | Where-Object -FilterScript { @('.ps1', '.psm1') -contains $_.Extension.ToLowerInvariant() }) {
            $script:Files.Add(@{ Path = $file.FullName; Name = (Get-ADSFTestRelativePath -Path $file.FullName) })
        }
    }
    # Fonctions de détection des règles : chargées dans ADSF.Rules, elles ne lisent que le snapshot.
    foreach ($file in Get-ChildItem -LiteralPath (Join-Path -Path (Join-Path -Path $root -ChildPath 'Rules') -ChildPath 'Detections') -File -Filter '*.ps1') {
        $script:Files.Add(@{ Path = $file.FullName; Name = (Get-ADSFTestRelativePath -Path $file.FullName) })
    }
    $script:AccessFiles = @($script:Files | Where-Object -FilterScript { $_.Name -notlike '*/DirectoryAccess.ps1' })
}

BeforeAll {
    Import-Module -Name (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Helpers/ADSF.TestHelpers.psm1') -Force
    # Verbes qui modifient un objet, appliqués aux cmdlets ActiveDirectory et GroupPolicy.
    $script:WriteCommandPattern = '^(Set|New|Remove|Add|Move|Rename|Enable|Disable|Clear|Unlock|Reset|Restore|Grant|Revoke|Install|Uninstall|Import|Invoke|Lock|Restart|Start|Stop|Sync|Copy|Backup|Publish|Register|Unregister|Update|Undo|Redo)-(AD(?!SF)|GP|Gpo)'
    # Outils en ligne de commande qui écrivent dans l'annuaire.
    $script:WriteTools = @('dsadd', 'dsmod', 'dsmove', 'dsrm', 'dsacls', 'ntdsutil', 'netdom', 'setspn', 'ldifde', 'csvde', 'repadmin', 'gpupdate', 'auditpol', 'secedit', 'certutil', 'admod')
    # Méthodes ADSI ou System.DirectoryServices qui valident une écriture.
    $script:WriteMethods = @('CommitChanges', 'SetInfo', 'Put', 'PutEx', 'DeleteTree', 'Invoke', 'InvokeSet', 'MoveTo', 'Rename', 'SendRequest')
}

Describe 'Modules en lecture seule vis-à-vis de l''annuaire' {
    It '<Name> n''appelle aucune cmdlet AD ou GPO d''écriture' -ForEach $script:Files {
        $parsed = Get-ADSFTestAst -Path $Path
        $commands = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.CommandAst] }
        $findings = [System.Collections.Generic.List[string]]::new()
        foreach ($command in $commands) {
            $name = $command.GetCommandName()
            if ([string]::IsNullOrEmpty($name)) {
                continue
            }
            $baseName = [System.IO.Path]::GetFileNameWithoutExtension($name)
            if ($name -match $script:WriteCommandPattern -or $script:WriteTools -contains $baseName.ToLowerInvariant()) {
                $findings.Add(('{0}: {1}' -f $command.Extent.StartLineNumber, $name))
            }
        }
        $findings | Should -BeNullOrEmpty
    }

    It '<Name> ne valide aucune écriture ADSI' -ForEach $script:Files {
        $parsed = Get-ADSFTestAst -Path $Path
        $invocations = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }
        $findings = @($invocations | Where-Object -FilterScript { $script:WriteMethods -contains [string]$_.Member.Extent.Text } |
                ForEach-Object -Process { '{0}: .{1}()' -f $_.Extent.StartLineNumber, $_.Member.Extent.Text })
        $findings | Should -BeNullOrEmpty
    }

    It '<Name> n''utilise pas l''interface ADSI ni System.DirectoryServices' -ForEach $script:Files {
        $parsed = Get-ADSFTestAst -Path $Path
        $types = Find-ADSFTestAst -Ast $parsed.Ast -Predicate {
            param($n)
            ($n -is [System.Management.Automation.Language.TypeExpressionAst] -or $n -is [System.Management.Automation.Language.TypeConstraintAst]) -and
            $n.TypeName.FullName -match '^(adsi|adsisearcher|System\.DirectoryServices\..*|DirectoryServices\..*)$'
        }
        $created = Find-ADSFTestAst -Ast $parsed.Ast -Predicate {
            param($n)
            $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'New-Object' -and
            $n.Extent.Text -match 'DirectoryServices'
        }
        @($types).Count + @($created).Count | Should -Be 0
    }
}

Describe 'Accès à l''annuaire regroupés dans Private/DirectoryAccess.ps1' {
    It '<Name> n''appelle pas directement le module ActiveDirectory' -ForEach $script:AccessFiles {
        $parsed = Get-ADSFTestAst -Path $Path
        $commands = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.CommandAst] }
        $findings = @($commands | Where-Object -FilterScript { [string]$_.GetCommandName() -match '^[A-Za-z]+-AD(?!SF)' } |
                ForEach-Object -Process { '{0}: {1}' -f $_.Extent.StartLineNumber, $_.GetCommandName() })
        $findings | Should -BeNullOrEmpty
    }
}
