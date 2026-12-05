function Test-ADSFRuleCatalog {
    <#
    .SYNOPSIS
        Vérifie le catalogue de règles et calcule son empreinte.
    .DESCRIPTION
        Contrôle chaque fiche : conformité au schéma Rule, nom de fichier égal à l'Id, dossier
        égal à la catégorie, Id unique, fonction de détection présente pour une règle de niveau
        annuaire. Calcule l'empreinte SHA-256 du catalogue (fiches et fonctions de détection),
        reprise dans chaque résultat d'audit.
    .PARAMETER Path
        Dossier Rules à vérifier ; par défaut, celui du framework.
    .EXAMPLE
        Test-ADSFRuleCatalog | Format-List Status, Message, Data
    .OUTPUTS
        ADSF.ValidationResult. Data contient RuleCount et CatalogSha256.
    #>
    [CmdletBinding()]
    [OutputType('ADSF.ValidationResult')]
    param(
        [string]$Path = $script:RulesRoot
    )

    $errors = [System.Collections.Generic.List[object]]::new()
    $code = 'ADSF.RULE.001'
    $catalog = Join-Path -Path $Path -ChildPath 'Catalog'
    $seen = @{}
    $count = 0
    foreach ($file in Read-ADSFRuleFile -CatalogPath $catalog) {
        $count++
        if ($null -eq $file.Data) {
            foreach ($issue in @($file.Validation.Errors)) {
                $errors.Add((New-ADSFValidationIssue -Path ('{0}:{1}' -f $file.FileName, $issue.Path) -Message $issue.Message -Code $code))
            }
            continue
        }
        $id = [string]$file.Data['Id']
        if ($file.FileName -ne $id) {
            $errors.Add((New-ADSFValidationIssue -Path $file.FileName -Message ($script:Strings.CatalogFileName -f $file.FileName, $id) -Code $code))
        }
        if ($file.Folder -ne [string]$file.Data['Category']) {
            $errors.Add((New-ADSFValidationIssue -Path $file.FileName -Message ($script:Strings.CatalogFolder -f $file.Folder, $file.Data['Category']) -Code $code))
        }
        if ($seen.ContainsKey($id)) {
            $errors.Add((New-ADSFValidationIssue -Path $file.FileName -Message ($script:Strings.CatalogDuplicate -f $id) -Code $code))
        }
        $seen[$id] = $true
        $detection = $file.Data['Detection']
        $function = [string]$detection['Function']
        if ([string]$detection['Level'] -eq 'Directory' -and [string]::IsNullOrEmpty($function)) {
            $errors.Add((New-ADSFValidationIssue -Path $file.FileName -Message ($script:Strings.CatalogNoFunction -f $id) -Code $code))
        }
        elseif (-not [string]::IsNullOrEmpty($function) -and $null -eq (Get-Command -Name $function -CommandType Function -ErrorAction SilentlyContinue)) {
            $errors.Add((New-ADSFValidationIssue -Path $file.FileName -Message ($script:Strings.CatalogMissingFunction -f $id, $function) -Code $code))
        }
    }
    $sha = $null
    if (Test-Path -LiteralPath $Path -PathType Container) {
        $sha = Get-ADSFCatalogSha256 -RulesRoot $Path
    }
    $data = [ordered]@{ RuleCount = $count; CatalogSha256 = $sha }
    if ($count -eq 0) {
        $errors.Add((New-ADSFValidationIssue -Path $catalog -Message $script:Strings.CatalogEmpty -Code $code))
    }
    if ($errors.Count -gt 0) {
        return (New-ADSFValidationResult -Name 'RuleCatalog' -Message ($script:Strings.CatalogInvalid -f $errors.Count) -Target $Path -Errors $errors.ToArray() -Code $code -Data $data)
    }
    return (New-ADSFValidationResult -Name 'RuleCatalog' -Message ($script:Strings.CatalogValid -f $count, $sha) -Target $Path -Data $data)
}
