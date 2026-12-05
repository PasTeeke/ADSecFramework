function Export-ADSFRuleDocumentation {
    <#
    .SYNOPSIS
        Génère une fiche Markdown par règle du catalogue, et un index.
    .DESCRIPTION
        Écrit, dans le dossier indiqué, <Id>.md pour chaque règle (description, gravité,
        points, références, techniques MITRE ATT&CK, détection, remédiation, risques,
        prérequis d'observation) et README.md, l'index du catalogue par catégorie. Le contenu
        ne dépend que du catalogue : deux générations successives donnent les mêmes fichiers.
    .PARAMETER Path
        Dossier de destination (créé s'il n'existe pas).
    .EXAMPLE
        Export-ADSFRuleDocumentation -Path .\Docs\Rules
    .OUTPUTS
        System.IO.FileInfo
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType([System.IO.FileInfo])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    $directory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    if (-not $PSCmdlet.ShouldProcess($directory, $script:Strings.ShouldProcessDocumentation)) {
        return
    }
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) {
        $null = New-Item -Path $directory -ItemType Directory -Force -WhatIf:$false -Confirm:$false
    }
    $rules = @(Get-ADSFRule | Sort-Object -Property Id)
    $natures = @{ Recommandation = 'Recommandation'; PointDeControle = 'Point de contrôle'; AvisEditeur = 'Avis éditeur'; BonnePratique = 'Bonne pratique ADSF'; ExigenceReglementaire = 'Exigence réglementaire' }
    foreach ($rule in $rules) {
        $lines = [System.Collections.Generic.List[string]]::new()
        $lines.Add(('# {0} : {1}' -f $rule.Id, $rule.Name))
        $lines.Add('')
        $lines.Add('| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |')
        $lines.Add('| --- | --- | --- | --- | --- | --- |')
        $exceptions = 'non'
        if ($rule.ExceptionsAllowed) { $exceptions = 'oui' }
        $lines.Add(('| {0} | {1} | {2} | {3} | {4} | {5} |' -f $rule.Category, $rule.Severity, $rule.Points, $rule.Version, $rule.Detection.Level, $exceptions))
        $lines.Add('')
        $lines.Add($rule.Description)
        $lines.Add('')
        $lines.Add('## Références')
        $lines.Add('')
        if (@($rule.References).Count -eq 0) {
            $lines.Add('Aucune source officielle : règle de bonne pratique propre à ADSF.')
        }
        foreach ($reference in @($rule.References)) {
            $text = '- {0}, {1}' -f $reference.Source, $reference.Id
            if ($null -ne $reference.PSObject.Properties['Title'] -and -not [string]::IsNullOrEmpty([string]$reference.Title)) {
                $text += (' : « {0} »' -f $reference.Title)
            }
            $nature = [string]$reference.Nature
            if ($natures.ContainsKey($nature)) { $nature = $natures[$nature] }
            $text += (' ({0}' -f $nature)
            if ($null -ne $reference.PSObject.Properties['Level'] -and $null -ne $reference.Level) {
                $text += (', niveau {0}' -f $reference.Level)
            }
            $text += ')'
            if ($null -ne $reference.PSObject.Properties['Url'] -and -not [string]::IsNullOrEmpty([string]$reference.Url)) {
                $text += (' : {0}' -f $reference.Url)
            }
            if ($null -ne $reference.PSObject.Properties['Consulted'] -and -not [string]::IsNullOrEmpty([string]$reference.Consulted)) {
                $text += (', consulté le {0}' -f $reference.Consulted)
            }
            $lines.Add($text)
        }
        if (@($rule.Mitre).Count -gt 0) {
            $lines.Add('')
            $lines.Add(('Techniques MITRE ATT&CK : {0}.' -f (@($rule.Mitre) -join ', ')))
        }
        $lines.Add('')
        $lines.Add('## Détection')
        $lines.Add('')
        if ([string]$rule.Detection.Level -eq 'Host') {
            $lines.Add('Niveau hôte : nécessite la collecte sur les DC (profil Privilégié). Non évaluée tant que cette collecte n''existe pas.')
        }
        else {
            $lines.Add(('Fonction `{0}`, sur les collections du snapshot : {1}.' -f $rule.Detection.Function, (@($rule.Collections) -join ', ')))
        }
        $keys = @(Get-ADSFSortedList -InputObject @($rule.Parameters.Keys))
        if ($keys.Count -gt 0) {
            $lines.Add('')
            $lines.Add(('Paramètres par défaut : {0}.' -f ((@($keys | ForEach-Object -Process { '{0} = {1}' -f $_, (@($rule.Parameters[$_]) -join ', ') })) -join ' ; ')))
        }
        $lines.Add('')
        $lines.Add('## Remédiation')
        $lines.Add('')
        $lines.Add($rule.Remediation.Manual)
        $lines.Add('')
        $lines.Add(('Risques : {0}' -f $rule.Risks))
        $lines.Add('')
        $lines.Add(('Prérequis d''observation : {0}' -f $rule.Prerequisites))
        $file = Join-Path -Path $directory -ChildPath ('{0}.md' -f $rule.Id)
        [System.IO.File]::WriteAllText($file, (($lines.ToArray() -join "`n") + "`n"), $script:Utf8Bom)
        Get-Item -LiteralPath $file
    }
    $index = [System.Collections.Generic.List[string]]::new()
    $index.Add('# Catalogue des règles ADSecFramework')
    $index.Add('')
    $index.Add('Fiches générées par Export-ADSFRuleDocumentation à partir de Rules/Catalog : ne pas les modifier à la main.')
    foreach ($category in @($rules | ForEach-Object -Process { $_.Category } | Select-Object -Unique)) {
        $index.Add('')
        $index.Add(('## {0}' -f $category))
        $index.Add('')
        $index.Add('| Règle | Intitulé | Gravité |')
        $index.Add('| --- | --- | --- |')
        foreach ($rule in @($rules | Where-Object -FilterScript { $_.Category -eq $category })) {
            $index.Add(('| [{0}]({0}.md) | {1} | {2} |' -f $rule.Id, $rule.Name, $rule.Severity))
        }
    }
    $indexFile = Join-Path -Path $directory -ChildPath 'README.md'
    [System.IO.File]::WriteAllText($indexFile, (($index.ToArray() -join "`n") + "`n"), $script:Utf8Bom)
    Get-Item -LiteralPath $indexFile
}
