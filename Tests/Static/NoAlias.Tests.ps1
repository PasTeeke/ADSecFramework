#Requires -Version 5.1
# Pas d'alias dans le code : un alias peut manquer (ls, curl et sort n'existent pas sous
# Linux) ou désigner autre chose selon la machine. Équivalent de PSAvoidUsingCmdletAliases.

BeforeDiscovery {
    Import-Module -Name (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Helpers/ADSF.TestHelpers.psm1') -Force
    $script:Files = @(Get-ADSFTestSourceFile -Scope All -Extension '.ps1', '.psm1' | ForEach-Object -Process {
            @{ Path = $_.FullName; Name = (Get-ADSFTestRelativePath -Path $_.FullName) }
        })
}

BeforeAll {
    Import-Module -Name (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Helpers/ADSF.TestHelpers.psm1') -Force
    # Alias de Windows PowerShell 5.1, dont ceux qui n'existent pas sous Linux.
    $windowsAliases = @('%', '?', 'ac', 'asnp', 'cat', 'cd', 'chdir', 'clc', 'clear', 'clhy', 'cli', 'clp', 'cls',
        'clv', 'cnsn', 'compare', 'copy', 'cp', 'cpi', 'cpp', 'curl', 'cvpa', 'dbp', 'del', 'diff', 'dir', 'dnsn',
        'ebp', 'echo', 'epal', 'epcsv', 'epsn', 'erase', 'etsn', 'exsn', 'fc', 'fhx', 'fl', 'foreach', 'ft', 'fw',
        'gal', 'gbp', 'gc', 'gcb', 'gci', 'gcm', 'gcs', 'gdr', 'ghy', 'gi', 'gjb', 'gl', 'gm', 'gmo', 'gp', 'gps',
        'gpv', 'group', 'gsn', 'gsnp', 'gsv', 'gu', 'gv', 'gwmi', 'h', 'history', 'icm', 'iex', 'ihy', 'ii', 'ipal',
        'ipcsv', 'ipmo', 'ipsn', 'irm', 'ise', 'iwmi', 'iwr', 'kill', 'lp', 'ls', 'man', 'md', 'measure', 'mi',
        'mount', 'move', 'mp', 'mv', 'nal', 'ndr', 'ni', 'nmo', 'npssc', 'nsn', 'nv', 'ogv', 'oh', 'popd', 'ps',
        'pushd', 'pwd', 'r', 'rbp', 'rcjb', 'rcsn', 'rd', 'rdr', 'ren', 'ri', 'rjb', 'rm', 'rmdir', 'rmo', 'rni',
        'rnp', 'rp', 'rsn', 'rsnp', 'rujb', 'rv', 'rvpa', 'rwmi', 'sajb', 'sal', 'saps', 'sasv', 'sbp', 'sc',
        'scb', 'select', 'set', 'shcm', 'si', 'sl', 'sleep', 'sls', 'sort', 'sp', 'spjb', 'spps', 'spsv', 'start',
        'sujb', 'sv', 'swmi', 'tee', 'trcm', 'type', 'wget', 'where', 'wjb', 'write')
    $script:Aliases = @{}
    foreach ($alias in $windowsAliases) {
        $script:Aliases[$alias] = $true
    }
    foreach ($alias in Get-Alias) {
        $script:Aliases[$alias.Name.ToLowerInvariant()] = $true
    }
}

Describe 'Absence d''alias' {
    It '<Name> appelle les commandes par leur nom complet' -ForEach $script:Files {
        $parsed = Get-ADSFTestAst -Path $Path
        $commands = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.CommandAst] }
        $findings = [System.Collections.Generic.List[string]]::new()
        foreach ($command in $commands) {
            $name = $command.GetCommandName()
            if ([string]::IsNullOrEmpty($name) -or $command.InvocationOperator -ne [System.Management.Automation.Language.TokenKind]::Unknown) {
                continue
            }
            if ($script:Aliases.ContainsKey($name.ToLowerInvariant())) {
                $findings.Add(('{0}: {1}' -f $command.Extent.StartLineNumber, $name))
            }
        }
        $findings | Should -BeNullOrEmpty
    }
}
