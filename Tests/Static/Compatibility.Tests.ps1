#Requires -Version 5.1
# Compatibilité Windows PowerShell 5.1 : le code doit s'analyser sans erreur et n'utiliser ni
# syntaxe, ni paramètre, ni API .NET propres à PowerShell 7 / .NET Core.
# Sous PowerShell 7, l'analyseur accepte la syntaxe 7 : les tests ci-dessous la recherchent
# explicitement dans l'AST. Sous 5.1, une telle syntaxe produit déjà une erreur d'analyse.

BeforeDiscovery {
    Import-Module -Name (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Helpers/ADSF.TestHelpers.psm1') -Force
    $script:Files = @(Get-ADSFTestSourceFile -Scope All | ForEach-Object -Process {
            @{ Path = $_.FullName; Name = (Get-ADSFTestRelativePath -Path $_.FullName) }
        })
    $script:ProductFiles = @(Get-ADSFTestSourceFile -Scope Product -Extension '.ps1', '.psm1' | ForEach-Object -Process {
            @{ Path = $_.FullName; Name = (Get-ADSFTestRelativePath -Path $_.FullName) }
        })
}

BeforeAll {
    Import-Module -Name (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Helpers/ADSF.TestHelpers.psm1') -Force

    # Paramètres de cmdlets absents de Windows PowerShell 5.1.
    $script:ForbiddenParameters = @{
        'ForEach-Object'           = @('Parallel', 'ThrottleLimit', 'AsJob', 'UseNewRunspace')
        'Join-Path'                = @('AdditionalChildPath', 'Extension')
        'Split-Path'               = @('LeafBase', 'Extension')
        'ConvertFrom-Json'         = @('AsHashtable', 'Depth', 'NoEnumerate', 'DateKind')
        'ConvertTo-Json'           = @('EnumsAsStrings', 'AsArray', 'EscapeHandling')
        'Get-Date'                 = @('AsUTC', 'UnixTimeSeconds')
        'Where-Object'             = @('Not')
        'Out-String'               = @('NoNewline')
        'Get-Content'              = @('AsByteStream')
        'Set-Content'              = @('AsByteStream')
        'Add-Content'              = @('AsByteStream')
        'Import-PowerShellDataFile' = @('SkipLimitCheck')
        'Invoke-RestMethod'        = @('SkipCertificateCheck', 'Authentication', 'StatusCodeVariable')
        'Invoke-WebRequest'        = @('SkipCertificateCheck', 'Authentication')
        'Test-Connection'          = @('TargetName', 'TcpPort')
        'Select-String'            = @('Raw', 'NoEmphasis')
        'Start-Process'            = @('Environment')
        'Get-ChildItem'            = @('FollowSymlink')
    }

    # Commandes absentes de Windows PowerShell 5.1.
    $script:ForbiddenCommands = @('Test-Json', 'Join-String', 'Get-Error', 'Get-Uptime', 'Start-ThreadJob',
        'ConvertFrom-Markdown', 'Show-Markdown', 'Remove-Alias', 'Remove-Service', 'Get-ExperimentalFeature',
        'Enable-ExperimentalFeature', 'Disable-ExperimentalFeature', 'ConvertTo-CliXml', 'ConvertFrom-CliXml')

    # Membres statiques .NET Core / .NET 5+ absents du .NET Framework 4.x.
    $script:ForbiddenStaticMembers = @(
        'System.IO.Path::GetRelativePath', 'System.IO.Path::Join', 'System.IO.Path::TrimEndingDirectorySeparator',
        'System.IO.Path::EndsInDirectorySeparator', 'System.IO.Path::IsPathFullyQualified',
        'System.Convert::ToHexString', 'System.Convert::FromHexString', 'System.Convert::ToHexStringLower',
        'System.Security.Cryptography.SHA256::HashData', 'System.Security.Cryptography.SHA1::HashData',
        'System.Security.Cryptography.MD5::HashData', 'System.Security.Cryptography.RandomNumberGenerator::GetInt32',
        'System.Security.Cryptography.RandomNumberGenerator::Fill', 'System.Security.Cryptography.RandomNumberGenerator::GetBytes',
        'System.Random::Shared', 'System.Guid::CreateVersion7', 'System.DateTime::UnixEpoch', 'System.DateTimeOffset::UnixEpoch',
        'System.Environment::ProcessId', 'System.Environment::ProcessPath', 'System.OperatingSystem::IsWindows',
        'System.OperatingSystem::IsLinux', 'System.OperatingSystem::IsMacOS', 'System.Text.Encoding::Latin1',
        'System.IO.Directory::CreateTempSubdirectory', 'System.String::Create', 'System.Math::Clamp',
        'System.Array::Fill'
    )
    $script:TypeAliases = @{
        'string' = 'System.String'; 'int' = 'System.Int32'; 'long' = 'System.Int64'; 'datetime' = 'System.DateTime'
        'guid' = 'System.Guid'; 'array' = 'System.Array'; 'random' = 'System.Random'; 'math' = 'System.Math'
        'convert' = 'System.Convert'; 'environment' = 'System.Environment'; 'datetimeoffset' = 'System.DateTimeOffset'
    }

    # Types propres à PowerShell 6+ / .NET Core.
    $script:ForbiddenTypes = @('System.Management.Automation.SemanticVersion', 'semver', 'System.Text.Json.JsonSerializer',
        'System.HashCode', 'System.Range', 'System.Index', 'System.Half', 'System.DateOnly', 'System.TimeOnly')

    # Variables automatiques apparues avec PowerShell 6.
    $script:ForbiddenVariables = @('IsWindows', 'IsLinux', 'IsMacOS', 'IsCoreCLR', 'PSStyle', 'EnabledExperimentalFeatures')

    function script:Resolve-StaticTypeName {
        param([string]$TypeName)
        $name = $TypeName.Trim()
        if ($script:TypeAliases.ContainsKey($name.ToLowerInvariant())) {
            return $script:TypeAliases[$name.ToLowerInvariant()]
        }
        if ($name -notmatch '^System\.') {
            return 'System.' + $name
        }
        return $name
    }
}

Describe 'Compatibilité Windows PowerShell 5.1' {
    It '<Name> s''analyse sans erreur' -ForEach $script:Files {
        $parsed = Get-ADSFTestAst -Path $Path
        @($parsed.Errors | ForEach-Object -Process { '{0}: {1}' -f $_.Extent.StartLineNumber, $_.Message }) | Should -BeNullOrEmpty
    }

    It '<Name> n''utilise aucune syntaxe propre à PowerShell 7' -ForEach $script:Files {
        $parsed = Get-ADSFTestAst -Path $Path
        $findings = [System.Collections.Generic.List[string]]::new()
        $nodes = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { $true }
        foreach ($node in $nodes) {
            $typeName = $node.GetType().Name
            $line = $node.Extent.StartLineNumber
            switch ($typeName) {
                'TernaryExpressionAst' { $findings.Add(('{0}: opérateur ternaire' -f $line)) }
                'PipelineChainAst' { $findings.Add(('{0}: chaîne de pipelines && / ||' -f $line)) }
                'BinaryExpressionAst' {
                    if ([string]$node.Operator -eq 'QuestionQuestion') {
                        $findings.Add(('{0}: opérateur ??' -f $line))
                    }
                }
                'AssignmentStatementAst' {
                    if ([string]$node.Operator -eq 'QuestionQuestionEquals') {
                        $findings.Add(('{0}: opérateur ??=' -f $line))
                    }
                }
                'MemberExpressionAst' {
                    $property = $node.GetType().GetProperty('NullConditional')
                    if ($null -ne $property -and [bool]$property.GetValue($node)) {
                        $findings.Add(('{0}: accès conditionnel ?. / ?[]' -f $line))
                    }
                }
                'InvokeMemberExpressionAst' {
                    $property = $node.GetType().GetProperty('NullConditional')
                    if ($null -ne $property -and [bool]$property.GetValue($node)) {
                        $findings.Add(('{0}: appel conditionnel ?.' -f $line))
                    }
                }
                'IndexExpressionAst' {
                    $property = $node.GetType().GetProperty('NullConditional')
                    if ($null -ne $property -and [bool]$property.GetValue($node)) {
                        $findings.Add(('{0}: index conditionnel ?[]' -f $line))
                    }
                }
                'PipelineAst' {
                    $property = $node.GetType().GetProperty('Background')
                    if ($null -ne $property -and [bool]$property.GetValue($node)) {
                        $findings.Add(('{0}: opérateur d''arrière-plan &' -f $line))
                    }
                }
                'NamedBlockAst' {
                    if ([string]$node.BlockKind -eq 'Clean') {
                        $findings.Add(('{0}: bloc clean' -f $line))
                    }
                }
            }
        }
        $findings | Should -BeNullOrEmpty
    }

    It '<Name> n''utilise aucune commande ni aucun paramètre propres à PowerShell 7' -ForEach $script:Files {
        $parsed = Get-ADSFTestAst -Path $Path
        $findings = [System.Collections.Generic.List[string]]::new()
        $commands = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.CommandAst] }
        foreach ($command in $commands) {
            $name = $command.GetCommandName()
            if ([string]::IsNullOrEmpty($name)) {
                continue
            }
            if ($script:ForbiddenCommands -contains $name) {
                $findings.Add(('{0}: commande {1}' -f $command.Extent.StartLineNumber, $name))
                continue
            }
            $key = @($script:ForbiddenParameters.Keys | Where-Object -FilterScript { $_ -eq $name })
            if ($key.Count -eq 0) {
                continue
            }
            $forbidden = $script:ForbiddenParameters[$key[0]]
            $positional = 0
            foreach ($element in $command.CommandElements | Select-Object -Skip 1) {
                if ($element -is [System.Management.Automation.Language.CommandParameterAst]) {
                    foreach ($parameterName in $forbidden) {
                        if ($parameterName.StartsWith($element.ParameterName, [System.StringComparison]::OrdinalIgnoreCase) -and $element.ParameterName.Length -ge 3) {
                            $findings.Add(('{0}: {1} -{2}' -f $command.Extent.StartLineNumber, $name, $element.ParameterName))
                        }
                    }
                }
                else {
                    $positional++
                }
            }
            if ($name -eq 'Join-Path' -and $positional -gt 2) {
                $findings.Add(('{0}: Join-Path avec plus de deux chemins' -f $command.Extent.StartLineNumber))
            }
        }
        $findings | Should -BeNullOrEmpty
    }

    It '<Name> n''utilise aucune API .NET Core ni variable PowerShell 6+' -ForEach $script:Files {
        $parsed = Get-ADSFTestAst -Path $Path
        $findings = [System.Collections.Generic.List[string]]::new()
        $members = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.MemberExpressionAst] -and $n.Static }
        foreach ($member in $members) {
            if ($member.Expression -isnot [System.Management.Automation.Language.TypeExpressionAst]) {
                continue
            }
            $memberName = [string]$member.Member.Extent.Text
            $fullName = '{0}::{1}' -f (Resolve-StaticTypeName -TypeName $member.Expression.TypeName.FullName), $memberName
            foreach ($forbidden in $script:ForbiddenStaticMembers) {
                if ($fullName -ieq $forbidden) {
                    $findings.Add(('{0}: {1}' -f $member.Extent.StartLineNumber, $fullName))
                }
            }
            if ($fullName -ieq 'System.IO.Path::GetFullPath' -and $member -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and @($member.Arguments).Count -gt 1) {
                $findings.Add(('{0}: GetFullPath avec chemin de base (.NET Core)' -f $member.Extent.StartLineNumber))
            }
        }
        $types = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.TypeExpressionAst] -or $n -is [System.Management.Automation.Language.TypeConstraintAst] }
        foreach ($type in $types) {
            foreach ($forbidden in $script:ForbiddenTypes) {
                if ($type.TypeName.FullName -ieq $forbidden) {
                    $findings.Add(('{0}: type {1}' -f $type.Extent.StartLineNumber, $forbidden))
                }
            }
        }
        # String.Split(string) n'existe pas en .NET Framework : PowerShell 5.1 convertit la
        # chaîne en tableau de caractères et découpe sur chacun d'eux.
        $invocations = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and -not $n.Static }
        foreach ($invocation in $invocations) {
            $memberName = [string]$invocation.Member.Extent.Text
            if ($memberName -ieq 'Split' -and @($invocation.Arguments).Count -ge 1) {
                $first = @($invocation.Arguments)[0]
                if ($first -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $first.Value.Length -gt 1) {
                    $findings.Add(('{0}: .Split(''{1}'') découpe caractère par caractère sous 5.1' -f $invocation.Extent.StartLineNumber, $first.Value))
                }
            }
            if (@('Contains', 'StartsWith', 'EndsWith', 'IndexOf', 'Replace') -contains $memberName -and @($invocation.Arguments).Count -ge 2) {
                $last = @($invocation.Arguments)[-1]
                if ($last.Extent.Text -match 'StringComparison' -and $memberName -ieq 'Contains') {
                    $findings.Add(('{0}: String.Contains(string, StringComparison) (.NET Core)' -f $invocation.Extent.StartLineNumber))
                }
                if ($last.Extent.Text -match 'StringComparison' -and $memberName -ieq 'Replace') {
                    $findings.Add(('{0}: String.Replace(string, string, StringComparison) (.NET Core)' -f $invocation.Extent.StartLineNumber))
                }
            }
        }
        $variables = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] }
        foreach ($variable in $variables) {
            if ($script:ForbiddenVariables -contains $variable.VariablePath.UserPath) {
                $findings.Add(('{0}: variable ${1}' -f $variable.Extent.StartLineNumber, $variable.VariablePath.UserPath))
            }
        }
        $findings | Should -BeNullOrEmpty
    }

    # Sous Windows PowerShell 5.1, Get-ChildItem ignore -Include et -Exclude quand le chemin est
    # donné par -LiteralPath : tous les fichiers sont renvoyés. Filtrer avec Where-Object.
    It '<Name> n''associe pas -LiteralPath et -Include ou -Exclude dans Get-ChildItem' -ForEach $script:Files {
        $parsed = Get-ADSFTestAst -Path $Path
        $commands = Find-ADSFTestAst -Ast $parsed.Ast -Predicate {
            param($n)
            $n -is [System.Management.Automation.Language.CommandAst] -and @('Get-ChildItem') -contains [string]$n.GetCommandName()
        }
        $findings = [System.Collections.Generic.List[string]]::new()
        foreach ($command in $commands) {
            $names = @($command.CommandElements | Where-Object -FilterScript { $_ -is [System.Management.Automation.Language.CommandParameterAst] } |
                    ForEach-Object -Process { $_.ParameterName.ToLowerInvariant() })
            $literal = @($names | Where-Object -FilterScript { $_.Length -ge 2 -and 'literalpath'.StartsWith($_) -or $_ -eq 'lp' -or $_ -eq 'pspath' })
            $filter = @($names | Where-Object -FilterScript { $_.Length -ge 3 -and ('include'.StartsWith($_) -or 'exclude'.StartsWith($_)) })
            if ($literal.Count -gt 0 -and $filter.Count -gt 0) {
                $findings.Add(('{0}: Get-ChildItem -LiteralPath avec -Include ou -Exclude' -f $command.Extent.StartLineNumber))
            }
        }
        $findings | Should -BeNullOrEmpty
    }

    # L'encodage par défaut de ces cmdlets diffère entre 5.1 (ANSI, UTF-8 avec BOM) et 7
    # (UTF-8 sans BOM) : le code livré lit et écrit avec [System.IO.File] et un encodage explicite.
    It '<Name> n''utilise pas de cmdlet de fichier texte à l''encodage variable' -ForEach $script:ProductFiles {
        $parsed = Get-ADSFTestAst -Path $Path
        $variable = @('Get-Content', 'Set-Content', 'Add-Content', 'Out-File', 'Export-Csv', 'Import-Csv', 'Tee-Object')
        $commands = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.CommandAst] }
        $findings = @($commands | Where-Object -FilterScript { $variable -contains $_.GetCommandName() } |
                ForEach-Object -Process { '{0}: {1}' -f $_.Extent.StartLineNumber, $_.GetCommandName() })
        $findings | Should -BeNullOrEmpty
    }
}
