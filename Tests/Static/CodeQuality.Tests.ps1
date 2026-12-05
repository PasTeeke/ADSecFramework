#Requires -Version 5.1
# Règles de qualité vérifiées sans PSScriptAnalyzer, pour qu'elles s'appliquent sur toute
# machine de test. Elles reprennent les règles par défaut de PSScriptAnalyzer de niveau
# Warning ou Error les plus utiles ; le build exécute aussi PSScriptAnalyzer quand il est
# installé (Build\Build-ADSF.ps1 -Task Analyze).

BeforeDiscovery {
    Import-Module -Name (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Helpers/ADSF.TestHelpers.psm1') -Force
    $script:Files = @(Get-ADSFTestSourceFile -Scope All -Extension '.ps1', '.psm1' | Where-Object -FilterScript {
            $_.FullName -notmatch '[\\/]Tests[\\/]'
        } | ForEach-Object -Process {
            @{ Path = $_.FullName; Name = (Get-ADSFTestRelativePath -Path $_.FullName) }
        })
}

BeforeAll {
    Import-Module -Name (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Helpers/ADSF.TestHelpers.psm1') -Force
    $script:StateChangingVerbs = @('New', 'Set', 'Remove', 'Start', 'Stop', 'Restart', 'Reset', 'Update')
    $script:ComparisonOperators = @('Ieq', 'Ine', 'Ceq', 'Cne', 'Equals')
    # Variables de préférence : leur affectation agit sans lecture explicite (exclues aussi
    # par PSScriptAnalyzer).
    $script:PreferenceVariables = @('ConfirmPreference', 'WhatIfPreference', 'VerbosePreference', 'DebugPreference',
        'ErrorActionPreference', 'WarningPreference', 'InformationPreference', 'ProgressPreference', 'OFS',
        'PSDefaultParameterValues', 'PSModuleAutoLoadingPreference', 'FormatEnumerationLimit')
    $script:AutomaticVariables = @('_', 'args', 'ConsoleFileName', 'error', 'Event', 'EventArgs', 'EventSubscriber',
        'ExecutionContext', 'false', 'foreach', 'HOME', 'Host', 'input', 'IsCoreCLR', 'IsLinux', 'IsMacOS', 'IsWindows',
        'LASTEXITCODE', 'Matches', 'MyInvocation', 'NestedPromptLevel', 'null', 'PID', 'PROFILE', 'PSBoundParameters',
        'PSCmdlet', 'PSCommandPath', 'PSCulture', 'PSDebugContext', 'PSHOME', 'PSItem', 'PSScriptRoot', 'PSSenderInfo',
        'PSUICulture', 'PSVersionTable', 'PWD', 'Sender', 'ShellId', 'StackTrace', 'switch', 'this', 'true')

    function script:Get-AttributeArgument {
        param($ParamBlock, [string]$AttributeName, [string]$ArgumentName)
        if ($null -eq $ParamBlock) {
            return $null
        }
        foreach ($attribute in $ParamBlock.Attributes) {
            if ($attribute.TypeName.Name -ne $AttributeName) {
                continue
            }
            foreach ($named in $attribute.NamedArguments) {
                if ($named.ArgumentName -eq $ArgumentName) {
                    if ($named.ExpressionOmitted) {
                        return $true
                    }
                    return $named.Argument.SafeGetValue()
                }
            }
        }
        return $null
    }

    function script:Get-Suppression {
        param($ParamBlock)
        $rules = [System.Collections.Generic.List[string]]::new()
        if ($null -eq $ParamBlock) {
            return $rules.ToArray()
        }
        foreach ($attribute in $ParamBlock.Attributes) {
            if ($attribute.TypeName.Name -match 'SuppressMessage') {
                $rules.Add([string]$attribute.PositionalArguments[0].SafeGetValue())
            }
        }
        return $rules.ToArray()
    }

    function script:Get-Function {
        param([string]$Path)
        $parsed = Get-ADSFTestAst -Path $Path
        return @(Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] })
    }
}

Describe 'Qualité du code (règles PSScriptAnalyzer reproduites)' {
    It '<Name> : ShouldProcess déclaré et appelé ensemble (PSShouldProcess)' -ForEach $script:Files {
        $findings = [System.Collections.Generic.List[string]]::new()
        foreach ($function in Get-Function -Path $Path) {
            $declares = [bool](Get-AttributeArgument -ParamBlock $function.Body.ParamBlock -AttributeName 'CmdletBinding' -ArgumentName 'SupportsShouldProcess')
            $calls = $null -ne $function.Body.Find({
                    param($n)
                    $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and [string]$n.Member.Extent.Text -eq 'ShouldProcess'
                }, $false)
            if ($declares -ne $calls) {
                $findings.Add(('{0} : SupportsShouldProcess={1}, appel ShouldProcess={2}' -f $function.Name, $declares, $calls))
            }
        }
        $findings | Should -BeNullOrEmpty
    }

    It '<Name> : verbes à effet avec ShouldProcess ou exemption justifiée (PSUseShouldProcessForStateChangingFunctions)' -ForEach $script:Files {
        $findings = [System.Collections.Generic.List[string]]::new()
        foreach ($function in Get-Function -Path $Path) {
            $verb = ($function.Name -split '-', 2)[0]
            if ($script:StateChangingVerbs -notcontains $verb) {
                continue
            }
            $declares = [bool](Get-AttributeArgument -ParamBlock $function.Body.ParamBlock -AttributeName 'CmdletBinding' -ArgumentName 'SupportsShouldProcess')
            $suppressed = (Get-Suppression -ParamBlock $function.Body.ParamBlock) -contains 'PSUseShouldProcessForStateChangingFunctions'
            if (-not $declares -and -not $suppressed) {
                $findings.Add($function.Name)
            }
        }
        $findings | Should -BeNullOrEmpty
    }

    It '<Name> : $null à gauche des comparaisons (PSPossibleIncorrectComparisonWithNull)' -ForEach $script:Files {
        $parsed = Get-ADSFTestAst -Path $Path
        $nodes = Find-ADSFTestAst -Ast $parsed.Ast -Predicate {
            param($n)
            $n -is [System.Management.Automation.Language.BinaryExpressionAst] -and
            $script:ComparisonOperators -contains [string]$n.Operator -and
            $n.Right -is [System.Management.Automation.Language.VariableExpressionAst] -and
            $n.Right.VariablePath.UserPath -eq 'null'
        }
        @($nodes | ForEach-Object -Process { '{0}: {1}' -f $_.Extent.StartLineNumber, $_.Extent.Text }) | Should -BeNullOrEmpty
    }

    It '<Name> : aucun bloc catch vide (PSAvoidUsingEmptyCatchBlock)' -ForEach $script:Files {
        $parsed = Get-ADSFTestAst -Path $Path
        $nodes = Find-ADSFTestAst -Ast $parsed.Ast -Predicate {
            param($n)
            $n -is [System.Management.Automation.Language.CatchClauseAst] -and $n.Body.Statements.Count -eq 0
        }
        @($nodes | ForEach-Object -Process { $_.Extent.StartLineNumber }) | Should -BeNullOrEmpty
    }

    It '<Name> : chaque paramètre est utilisé (PSReviewUnusedParameter)' -ForEach $script:Files {
        $findings = [System.Collections.Generic.List[string]]::new()
        $parsed = Get-ADSFTestAst -Path $Path
        $blocks = Find-ADSFTestAst -Ast $parsed.Ast -Predicate {
            param($n)
            $n -is [System.Management.Automation.Language.ScriptBlockAst] -and $null -ne $n.ParamBlock -and $n.ParamBlock.Parameters.Count -gt 0
        }
        foreach ($block in $blocks) {
            $owner = 'script'
            if ($block.Parent -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
                $owner = $block.Parent.Name
            }
            # Comme PSScriptAnalyzer : une suppression explicite, justifiée, est respectée.
            if ((Get-Suppression -ParamBlock $block.ParamBlock) -contains 'PSReviewUnusedParameter') {
                continue
            }
            $variables = @($block.FindAll({ param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] }, $true))
            foreach ($parameter in $block.ParamBlock.Parameters) {
                $name = $parameter.Name.VariablePath.UserPath
                $uses = @($variables | Where-Object -FilterScript {
                        $_.VariablePath.UserPath -eq $name -and -not [object]::ReferenceEquals($_, $parameter.Name)
                    })
                if ($uses.Count -eq 0) {
                    $findings.Add(('{0} : -{1}' -f $owner, $name))
                }
            }
        }
        $findings | Should -BeNullOrEmpty
    }

    It '<Name> : chaque variable affectée est lue (PSUseDeclaredVarsMoreThanAssignments)' -ForEach $script:Files {
        $findings = [System.Collections.Generic.List[string]]::new()
        $parsed = Get-ADSFTestAst -Path $Path
        $blocks = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.ScriptBlockAst] }
        foreach ($block in $blocks) {
            $assignments = @($block.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }, $false))
            $targets = [System.Collections.Generic.List[object]]::new()
            foreach ($assignment in $assignments) {
                $left = $assignment.Left
                while ($left -is [System.Management.Automation.Language.ConvertExpressionAst] -or $left -is [System.Management.Automation.Language.AttributedExpressionAst]) {
                    $left = $left.Child
                }
                if ($left -is [System.Management.Automation.Language.VariableExpressionAst] -and $left.VariablePath.IsUnqualified -and
                    $left.VariablePath.UserPath -ne 'null' -and $script:PreferenceVariables -notcontains $left.VariablePath.UserPath) {
                    $targets.Add($left)
                }
                elseif ($left -is [System.Management.Automation.Language.ArrayLiteralAst]) {
                    foreach ($element in $left.Elements) {
                        if ($element -is [System.Management.Automation.Language.VariableExpressionAst] -and $element.VariablePath.IsUnqualified) {
                            $targets.Add($element)
                        }
                    }
                }
            }
            if ($targets.Count -eq 0) {
                continue
            }
            $variables = @($block.FindAll({ param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] }, $true))
            $reported = @{}
            foreach ($target in $targets) {
                $name = $target.VariablePath.UserPath
                if ($reported.ContainsKey($name)) {
                    continue
                }
                $reads = @($variables | Where-Object -FilterScript {
                        $_.VariablePath.UserPath -eq $name -and -not ($targets -contains $_)
                    })
                if ($reads.Count -eq 0) {
                    $reported[$name] = $true
                    $findings.Add(('{0}: ${1}' -f $target.Extent.StartLineNumber, $name))
                }
            }
        }
        $findings | Should -BeNullOrEmpty
    }

    It '<Name> : aucune affectation de variable automatique (PSAvoidAssignmentToAutomaticVariable)' -ForEach $script:Files {
        $parsed = Get-ADSFTestAst -Path $Path
        $findings = [System.Collections.Generic.List[string]]::new()
        $assignments = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }
        foreach ($assignment in $assignments) {
            $left = $assignment.Left
            while ($left -is [System.Management.Automation.Language.ConvertExpressionAst]) {
                $left = $left.Child
            }
            if ($left -is [System.Management.Automation.Language.VariableExpressionAst] -and $left.VariablePath.UserPath -ne 'null' -and
                $script:AutomaticVariables -contains $left.VariablePath.UserPath) {
                $findings.Add(('{0}: ${1}' -f $assignment.Extent.StartLineNumber, $left.VariablePath.UserPath))
            }
        }
        $parameters = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.ParameterAst] }
        foreach ($parameter in $parameters) {
            if ($script:AutomaticVariables -contains $parameter.Name.VariablePath.UserPath) {
                $findings.Add(('{0}: paramètre ${1}' -f $parameter.Extent.StartLineNumber, $parameter.Name.VariablePath.UserPath))
            }
        }
        $loops = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.ForEachStatementAst] }
        foreach ($loop in $loops) {
            if ($script:AutomaticVariables -contains $loop.Variable.VariablePath.UserPath) {
                $findings.Add(('{0}: boucle sur ${1}' -f $loop.Extent.StartLineNumber, $loop.Variable.VariablePath.UserPath))
            }
        }
        $findings | Should -BeNullOrEmpty
    }

    It '<Name> : aucune commande dangereuse ou hors convention' -ForEach $script:Files {
        $parsed = Get-ADSFTestAst -Path $Path
        $forbidden = @('Invoke-Expression', 'Get-WmiObject', 'Set-WmiInstance', 'Invoke-WmiMethod', 'Register-WmiEvent', 'Remove-WmiObject')
        $commands = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.CommandAst] }
        $findings = [System.Collections.Generic.List[string]]::new()
        foreach ($command in $commands) {
            $commandName = [string]$command.GetCommandName()
            if ($forbidden -contains $commandName) {
                $findings.Add(('{0}: {1}' -f $command.Extent.StartLineNumber, $commandName))
            }
            if ($commandName -eq 'Write-Host' -and $Name -notlike 'Build/*') {
                $findings.Add(('{0}: Write-Host hors du build' -f $command.Extent.StartLineNumber))
            }
            if ($commandName -eq 'ConvertTo-SecureString' -and $command.Extent.Text -match '-AsPlainText') {
                $findings.Add(('{0}: ConvertTo-SecureString -AsPlainText' -f $command.Extent.StartLineNumber))
            }
            foreach ($element in $command.CommandElements) {
                if ($element -is [System.Management.Automation.Language.CommandParameterAst] -and $element.ParameterName -eq 'ComputerName' -and
                    $null -ne $element.Argument -and $element.Argument -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
                    $findings.Add(('{0}: -ComputerName en dur' -f $command.Extent.StartLineNumber))
                }
            }
        }
        $globals = Find-ADSFTestAst -Ast $parsed.Ast -Predicate {
            param($n)
            $n -is [System.Management.Automation.Language.VariableExpressionAst] -and $n.VariablePath.IsGlobal
        }
        foreach ($variable in $globals) {
            $findings.Add(('{0}: variable globale ${1}' -f $variable.Extent.StartLineNumber, $variable.VariablePath.UserPath))
        }
        $findings | Should -BeNullOrEmpty
    }

    It '<Name> : paramètres de secret typés (PSAvoidUsingPlainTextForPassword, PSUsePSCredentialType)' -ForEach $script:Files {
        $parsed = Get-ADSFTestAst -Path $Path
        $findings = [System.Collections.Generic.List[string]]::new()
        $parameters = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.ParameterAst] }
        foreach ($parameter in $parameters) {
            $name = $parameter.Name.VariablePath.UserPath
            $typeName = ''
            $constraint = @($parameter.Attributes | Where-Object -FilterScript { $_ -is [System.Management.Automation.Language.TypeConstraintAst] })
            if ($constraint.Count -gt 0) {
                $typeName = $constraint[0].TypeName.FullName
            }
            if ($name -match '(?i)(password|passphrase|passwd|pwd)$' -and $typeName -notmatch '(?i)SecureString') {
                $findings.Add(('{0}: -{1} doit être un SecureString' -f $parameter.Extent.StartLineNumber, $name))
            }
            if ($name -eq 'Credential' -and $typeName -notmatch '(?i)^(pscredential|System\.Management\.Automation\.PSCredential)$') {
                $findings.Add(('{0}: -Credential doit être un PSCredential' -f $parameter.Extent.StartLineNumber))
            }
            if ($constraint.Count -gt 1) {
                $findings.Add(('{0}: -{1} a plusieurs types' -f $parameter.Extent.StartLineNumber, $name))
            }
            if ($typeName -match '(?i)^(switch|System\.Management\.Automation\.SwitchParameter)$' -and $null -ne $parameter.DefaultValue) {
                $findings.Add(('{0}: -{1} commutateur avec valeur par défaut' -f $parameter.Extent.StartLineNumber, $name))
            }
        }
        $findings | Should -BeNullOrEmpty
    }

    It '<Name> : pas d''affectation dans une condition ni de redirection > (PSPossibleIncorrectUsageOf*)' -ForEach $script:Files {
        $parsed = Get-ADSFTestAst -Path $Path
        $findings = [System.Collections.Generic.List[string]]::new()
        $ifs = Find-ADSFTestAst -Ast $parsed.Ast -Predicate { param($n) $n -is [System.Management.Automation.Language.IfStatementAst] }
        foreach ($if in $ifs) {
            foreach ($clause in $if.Clauses) {
                $condition = $clause.Item1
                if ($condition -is [System.Management.Automation.Language.AssignmentStatementAst]) {
                    $findings.Add(('{0}: affectation dans une condition' -f $condition.Extent.StartLineNumber))
                }
                if ($condition -is [System.Management.Automation.Language.PipelineAst]) {
                    foreach ($element in $condition.PipelineElements) {
                        if ($element -is [System.Management.Automation.Language.CommandExpressionAst] -and @($element.Redirections).Count -gt 0) {
                            $findings.Add(('{0}: redirection dans une condition' -f $element.Extent.StartLineNumber))
                        }
                    }
                }
            }
        }
        $findings | Should -BeNullOrEmpty
    }

    It '<Name> : pas d''accent grave de continuation suivi d''un espace (PSMisleadingBacktick)' -ForEach $script:Files {
        $lines = [System.IO.File]::ReadAllLines($Path)
        $findings = [System.Collections.Generic.List[string]]::new()
        for ($index = 0; $index -lt $lines.Length; $index++) {
            if ($lines[$index] -match '`\s+$') {
                $findings.Add([string]($index + 1))
            }
        }
        $findings | Should -BeNullOrEmpty
    }

    It '<Name> : fonctions de pipeline avec bloc process (PSUseProcessBlockForPipelineCommand)' -ForEach $script:Files {
        $findings = [System.Collections.Generic.List[string]]::new()
        foreach ($function in Get-Function -Path $Path) {
            if ($null -eq $function.Body.ParamBlock) {
                continue
            }
            $pipeline = $null -ne $function.Body.ParamBlock.Find({
                    param($n)
                    $n -is [System.Management.Automation.Language.NamedAttributeArgumentAst] -and $n.ArgumentName -match '^ValueFromPipeline'
                }, $false)
            if ($pipeline -and $null -eq $function.Body.ProcessBlock) {
                $findings.Add($function.Name)
            }
        }
        $findings | Should -BeNullOrEmpty
    }
}
