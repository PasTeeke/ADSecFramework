#Requires -Version 5.1
# Minimisation de la collecte : aucun module ne demande à l'annuaire un attribut qui porte un
# secret (mot de passe, condensat, mot de passe LAPS ou gMSA, clé de récupération BitLocker,
# secret d'approbation). Les dates d'expiration LAPS restent autorisées : elles mesurent la
# couverture sans exposer le mot de passe.

BeforeDiscovery {
    Import-Module -Name (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Helpers/ADSF.TestHelpers.psm1') -Force
    $script:Files = @(Get-ADSFTestSourceFile -Scope Product -Extension '.ps1', '.psm1' | ForEach-Object -Process {
            @{ Path = $_.FullName; Name = (Get-ADSFTestRelativePath -Path $_.FullName) }
        })
}

BeforeAll {
    Import-Module -Name (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Helpers/ADSF.TestHelpers.psm1') -Force
    $script:SecretAttributes = @('unicodePwd', 'dBCSPwd', 'ntPwdHistory', 'lmPwdHistory', 'supplementalCredentials', 'userPassword',
        'unixUserPassword', 'ms-Mcs-AdmPwd', 'msLAPS-Password', 'msLAPS-EncryptedPassword', 'msLAPS-EncryptedPasswordHistory',
        'msLAPS-EncryptedDSRMPassword', 'msLAPS-EncryptedDSRMPasswordHistory', 'msDS-ManagedPassword', 'msFVE-RecoveryPassword',
        'msFVE-KeyPackage', 'msTPM-OwnerInformation', 'msTPM-OwnerInformationTemp', 'currentValue', 'priorValue',
        'trustAuthIncoming', 'trustAuthOutgoing', 'initialAuthIncoming', 'initialAuthOutgoing')
}

Describe 'Absence d''attributs de secret dans les requêtes' {
    It '<Name> ne nomme aucun attribut de secret' -ForEach $script:Files {
        $parsed = Get-ADSFTestAst -Path $Path
        $strings = Find-ADSFTestAst -Ast $parsed.Ast -Predicate {
            param($n)
            $n -is [System.Management.Automation.Language.StringConstantExpressionAst] -or
            $n -is [System.Management.Automation.Language.ExpandableStringExpressionAst]
        }
        $findings = [System.Collections.Generic.List[string]]::new()
        foreach ($node in $strings) {
            $text = [string]$node.Value
            foreach ($attribute in $script:SecretAttributes) {
                $pattern = '(?i)(^|[^A-Za-z0-9-])' + [regex]::Escape($attribute) + '($|[^A-Za-z0-9-])'
                if ([regex]::IsMatch($text, $pattern)) {
                    $findings.Add(('{0}: {1}' -f $node.Extent.StartLineNumber, $attribute))
                }
            }
        }
        $findings | Should -BeNullOrEmpty
    }

    It '<Name> ne demande pas tous les attributs (« * ») à Get-ADObject, Get-ADUser, Get-ADComputer ou Get-ADGroup' -ForEach $script:Files {
        $parsed = Get-ADSFTestAst -Path $Path
        $commands = Find-ADSFTestAst -Ast $parsed.Ast -Predicate {
            param($n)
            $n -is [System.Management.Automation.Language.CommandAst] -and [string]$n.GetCommandName() -match '^Get-AD(Object|User|Computer|Group|ServiceAccount)$'
        }
        $findings = [System.Collections.Generic.List[string]]::new()
        foreach ($command in $commands) {
            $elements = @($command.CommandElements)
            for ($index = 0; $index -lt $elements.Count; $index++) {
                $element = $elements[$index]
                if ($element -is [System.Management.Automation.Language.CommandParameterAst] -and $element.ParameterName -match '^(?i)Prop') {
                    $argument = $element.Argument
                    if ($null -eq $argument -and $index + 1 -lt $elements.Count) {
                        $argument = $elements[$index + 1]
                    }
                    if ($null -ne $argument -and $argument.Extent.Text -match "^['""]?\*['""]?$") {
                        $findings.Add(('{0}: {1} -Properties *' -f $command.Extent.StartLineNumber, $command.GetCommandName()))
                    }
                }
            }
        }
        $findings | Should -BeNullOrEmpty
    }
}
