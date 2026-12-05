#Requires -Version 5.1
# Les identités bien connues se résolvent par SID ou RID, jamais par leur nom : le nom dépend
# de la langue d'installation (« Admins du domaine » / « Domain Admins ») et peut être renommé.
# Les fichiers de chaînes localisées (fr-FR, en-US) et les fiches du catalogue de règles
# (Rules/Catalog) sont exclus : ils portent des libellés d'affichage, jamais des critères de
# recherche. Seule exception admise, listée ci-dessous : DnsAdmins, dont le RID n'est pas fixe et
# dont Windows ne traduit pas le nom.

BeforeDiscovery {
    Import-Module -Name (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Helpers/ADSF.TestHelpers.psm1') -Force
    $script:Files = @(Get-ADSFTestSourceFile -Scope Product | Where-Object -FilterScript {
            $_.Name -notmatch '\.Strings\.psd1$' -and $_.FullName -notmatch '[\\/]Config[\\/]' -and $_.FullName -notmatch '[\\/]Rules[\\/]Catalog[\\/]'
        } | ForEach-Object -Process {
            @{ Path = $_.FullName; Name = (Get-ADSFTestRelativePath -Path $_.FullName) }
        })
}

BeforeAll {
    Import-Module -Name (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Helpers/ADSF.TestHelpers.psm1') -Force
    $script:LocalizedNames = @(
        'Domain Admins', 'Admins du domaine', 'Enterprise Admins', 'Administrateurs de l''entreprise',
        'Schema Admins', 'Administrateurs du schéma', 'Account Operators', 'Opérateurs de compte',
        'Backup Operators', 'Opérateurs de sauvegarde', 'Server Operators', 'Opérateurs de serveur',
        'Print Operators', 'Opérateurs d''impression', 'Group Policy Creator Owners',
        'Propriétaires créateurs de la stratégie de groupe', 'Domain Controllers', 'Contrôleurs de domaine',
        'Read-only Domain Controllers', 'Contrôleurs de domaine en lecture seule', 'Protected Users',
        'Utilisateurs protégés', 'Key Admins', 'Administrateurs clés', 'Enterprise Key Admins',
        'Administrateurs clés Enterprise', 'Cert Publishers', 'Éditeurs de certificats', 'Domain Users',
        'Utilisateurs du domaine', 'Domain Computers', 'Ordinateurs du domaine', 'Authenticated Users',
        'Utilisateurs authentifiés', 'Everyone', 'Tout le monde', 'BUILTIN\Administrators',
        'BUILTIN\Administrateurs', 'Administrateur', 'Administrator', 'Administrateurs', 'Administrators',
        'Invité', 'Guest', 'DnsAdmins', 'Remote Desktop Users', 'Utilisateurs du Bureau à distance'
    )
    # Exceptions justifiées : fichier -> noms admis.
    $script:Allowed = @{ 'Rules/Detections/PRIV.ps1' = @('DnsAdmins') }
}

Describe 'Absence de noms d''identités localisés' {
    It '<Name> ne recherche aucune identité par son nom' -ForEach $script:Files {
        $parsed = Get-ADSFTestAst -Path $Path
        $strings = Find-ADSFTestAst -Ast $parsed.Ast -Predicate {
            param($n)
            $n -is [System.Management.Automation.Language.StringConstantExpressionAst] -or
            $n -is [System.Management.Automation.Language.ExpandableStringExpressionAst]
        }
        $findings = [System.Collections.Generic.List[string]]::new()
        foreach ($node in $strings) {
            $text = [string]$node.Value
            foreach ($identity in $script:LocalizedNames) {
                if ($script:Allowed.ContainsKey($Name) -and $script:Allowed[$Name] -contains $identity) {
                    continue
                }
                $pattern = '(?i)(^|[^\p{L}\p{N}])' + [regex]::Escape($identity) + '($|[^\p{L}\p{N}])'
                if ([regex]::IsMatch($text, $pattern)) {
                    $findings.Add(('{0}: « {1} »' -f $node.Extent.StartLineNumber, $identity))
                }
            }
        }
        $findings | Should -BeNullOrEmpty
    }
}
