# Moteur d'évaluation : chargement du catalogue, appel des fonctions de détection, dérogations,
# constats. Une fonction de détection reçoit l'index du snapshot et les paramètres de la règle ;
# elle renvoie les objets en écart, ou un marqueur NotApplicable / NotEvaluated avec sa cause.

function Read-ADSFRuleFile {
    <#
    .SYNOPSIS
        Lit les fiches du catalogue : table de la fiche, chemin, et résultat de la validation par schéma.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$CatalogPath
    )

    if (-not (Test-Path -LiteralPath $CatalogPath -PathType Container)) {
        return
    }
    $files = @(Get-ChildItem -LiteralPath $CatalogPath -Recurse -File | Where-Object -FilterScript { $_.Extension -eq '.psd1' } |
            Sort-Object -Property FullName)
    foreach ($file in $files) {
        $data = $null
        $validation = Test-ADSFConfiguration -Path $file.FullName -Kind 'Rule'
        if ($validation.Status -ne 'Fail') {
            $data = Import-PowerShellDataFile -LiteralPath $file.FullName
        }
        [pscustomobject]@{
            Path       = $file.FullName
            FileName   = $file.BaseName
            Folder     = $file.Directory.Name
            Data       = $data
            Validation = $validation
        }
    }
}

function ConvertTo-ADSFRuleObject {
    <#
    .SYNOPSIS
        Objet ADSF.Rule à partir d'une fiche validée.
    #>
    [CmdletBinding()]
    [OutputType('ADSF.Rule')]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Data,

        [Parameter(Mandatory)]
        [string]$Path
    )

    $deprecated = $false
    if ($Data.ContainsKey('Deprecated')) {
        $deprecated = [bool]$Data['Deprecated']
    }
    return [pscustomobject]@{
        PSTypeName        = 'ADSF.Rule'
        Id                = [string]$Data['Id']
        Version           = [string]$Data['Version']
        Name              = [string]$Data['Name']
        Category          = [string]$Data['Category']
        Severity          = [string]$Data['Severity']
        Points            = [int]$Data['Points']
        Description       = [string]$Data['Description']
        References        = @($Data['References'] | ForEach-Object -Process { [pscustomobject]$_ })
        Mitre             = @($Data['Mitre'])
        Applicability     = [pscustomobject]$Data['Applicability']
        Detection         = [pscustomobject]$Data['Detection']
        Collections       = @($Data['Collections'])
        Parameters        = $Data['Parameters']
        Remediation       = [pscustomobject]$Data['Remediation']
        Risks             = [string]$Data['Risks']
        Prerequisites     = [string]$Data['Prerequisites']
        ExceptionsAllowed = [bool]$Data['ExceptionsAllowed']
        Deprecated        = $deprecated
        Path              = $Path
    }
}

function Get-ADSFCatalogSha256 {
    <#
    .SYNOPSIS
        Empreinte SHA-256 du catalogue : fiches et fonctions de détection, triées, chemin relatif et empreinte de chaque fichier.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$RulesRoot
    )

    $lines = [System.Collections.Generic.List[string]]::new()
    $root = $RulesRoot.TrimEnd([char[]]@('\', '/'))
    $entries = [System.Collections.Generic.List[string]]::new()
    foreach ($file in @(Get-ChildItem -LiteralPath $RulesRoot -Recurse -File | Where-Object -FilterScript { @('.psd1', '.ps1') -contains $_.Extension.ToLowerInvariant() })) {
        $relative = $file.FullName.Substring($root.Length + 1).Replace('\', '/')
        $entries.Add(('{0} {1}' -f $relative, (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()))
    }
    foreach ($entry in @(Get-ADSFSortedList -InputObject $entries.ToArray())) {
        $lines.Add($entry)
    }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $script:Utf8NoBom.GetBytes(($lines.ToArray() -join "`n"))
        return ([System.BitConverter]::ToString($sha.ComputeHash($bytes)) -replace '-', '').ToLowerInvariant()
    }
    finally {
        $sha.Dispose()
    }
}

function Read-ADSFExceptionFile {
    <#
    .SYNOPSIS
        Lit et valide le fichier de dérogations d'un client ; lève ADSF.RULE.004 s'il est absent ou non conforme.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    $validation = Test-ADSFConfiguration -Path $Path -Kind 'Exceptions'
    if ($validation.Status -eq 'Fail') {
        $details = @($validation.Errors | ForEach-Object -Process { '{0} : {1}' -f $_.Path, $_.Message }) -join ' ; '
        $record = New-ADSFErrorRecord -Code 'ADSF.RULE.004' -MessageData @($Path, $details) -TargetObject $validation
        $PSCmdlet.ThrowTerminatingError($record)
    }
    $data = Import-PowerShellDataFile -LiteralPath $Path
    return @($data['Exceptions'] | ForEach-Object -Process { [pscustomobject]$_ })
}

function Read-ADSFTier0AssetFile {
    <#
    .SYNOPSIS
        Lit et valide le fichier d'actifs Tier 0 d'un client ; renvoie les identités (DN, SID ou nom d'hôte). Lève ADSF.RULE.007 s'il est absent ou non conforme.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    $validation = Test-ADSFConfiguration -Path $Path -Kind 'Tier0Assets'
    if ($validation.Status -eq 'Fail') {
        $details = @($validation.Errors | ForEach-Object -Process { '{0} : {1}' -f $_.Path, $_.Message }) -join ' ; '
        $record = New-ADSFErrorRecord -Code 'ADSF.RULE.007' -MessageData @($Path, $details) -TargetObject $validation
        $PSCmdlet.ThrowTerminatingError($record)
    }
    $data = Import-PowerShellDataFile -LiteralPath $Path
    return @($data['Assets'] | ForEach-Object -Process { [string]$_['Identity'] })
}

function Test-ADSFExceptionScope {
    <#
    .SYNOPSIS
        Indique si un objet en écart entre dans le périmètre d'une dérogation : *, SID, objectGUID, DN ou nom.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string]$Scope,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Item
    )

    if ($Scope -eq '*') {
        return $true
    }
    foreach ($key in @('Sid', 'ObjectGuid', 'DistinguishedName', 'Name')) {
        $value = [string]$Item[$key]
        if (-not [string]::IsNullOrEmpty($value) -and [string]::Equals($value, $Scope, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }
    return $false
}

function Invoke-ADSFRuleDetection {
    <#
    .SYNOPSIS
        Évalue une règle sur l'index : collections disponibles, appel de la détection, dérogations ; renvoie le constat.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [object]$Rule,

        [Parameter(Mandatory)]
        [hashtable]$Index,

        [AllowNull()]
        [System.Collections.IDictionary]$Thresholds,

        [AllowEmptyCollection()]
        [object[]]$Exceptions = @(),

        [Parameter(Mandatory)]
        [datetime]$Today
    )

    $finding = [ordered]@{
        RuleId            = $Rule.Id
        RuleVersion       = $Rule.Version
        Name              = $Rule.Name
        Category          = $Rule.Category
        Severity          = $Rule.Severity
        Status            = 'NotEvaluated'
        Cause             = $null
        Points            = 0
        MaxPoints         = $Rule.Points
        AffectedCount     = 0
        Affected          = @()
        ExceptionCount    = 0
        Exceptions        = @()
        ExpiredExceptions = @()
    }

    if ([string]$Rule.Detection.Level -eq 'Host') {
        $finding.Cause = $script:Strings.CauseHostLevel
        return $finding
    }
    $notes = [System.Collections.Generic.List[string]]::new()
    foreach ($collection in @($Rule.Collections)) {
        $state = $null
        if ($Index.Collections.ContainsKey($collection)) {
            $state = $Index.Collections[$collection]
        }
        if ($null -eq $state -or @('Collected', 'Partial') -notcontains [string]$state.Status) {
            $status = 'absente'
            $cause = $null
            if ($null -ne $state) {
                $status = [string]$state.Status
                $cause = [string]$state.Cause
            }
            $finding.Cause = ($script:Strings.CauseCollectionMissing -f $collection, $status, $cause).Trim()
            return $finding
        }
        if ([string]$state.Status -eq 'Partial') {
            $notes.Add(($script:Strings.CauseCollectionPartial -f $collection, [string]$state.Cause))
        }
    }

    $parameters = @{}
    if ($Rule.Parameters -is [System.Collections.IDictionary]) {
        foreach ($key in $Rule.Parameters.Keys) {
            $parameters[[string]$key] = $Rule.Parameters[$key]
        }
    }
    if ($null -ne $Thresholds) {
        foreach ($key in @($parameters.Keys)) {
            if ($Thresholds.Contains($key) -and $null -ne $Thresholds[$key]) {
                $parameters[$key] = $Thresholds[$key]
            }
        }
    }

    try {
        $output = @(& $Rule.Detection.Function -Index $Index -Parameters $parameters)
    }
    catch {
        $finding.Cause = $script:Strings.CauseDetectionError -f $_.Exception.Message
        return $finding
    }
    foreach ($marker in $output) {
        if ($null -ne $marker -and $marker.PSObject.TypeNames -contains 'ADSF.RuleNotApplicable') {
            $finding.Status = 'NotApplicable'
            $finding.Cause = [string]$marker.Cause
            return $finding
        }
        if ($null -ne $marker -and $marker.PSObject.TypeNames -contains 'ADSF.RuleNotEvaluated') {
            $finding.Cause = [string]$marker.Cause
            return $finding
        }
    }
    $items = @($output | Where-Object -FilterScript { $null -ne $_ })

    $remaining = [System.Collections.Generic.List[object]]::new()
    $applied = [ordered]@{}
    $expired = [System.Collections.Generic.List[object]]::new()
    $ruleExceptions = @($Exceptions | Where-Object -FilterScript { [string]$_.RuleId -eq $Rule.Id })
    $active = [System.Collections.Generic.List[object]]::new()
    foreach ($exception in $ruleExceptions) {
        $expires = [datetime]::ParseExact([string]$exception.ExpiresOn, 'yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
        if ($expires.Date -lt $Today.Date) {
            $expired.Add([ordered]@{ Scope = [string]$exception.Scope; Owner = [string]$exception.Owner; ApprovedBy = [string]$exception.ApprovedBy; ExpiresOn = [string]$exception.ExpiresOn })
        }
        elseif ($Rule.ExceptionsAllowed) {
            $active.Add($exception)
        }
    }
    foreach ($item in $items) {
        $covered = $null
        foreach ($exception in $active) {
            if (Test-ADSFExceptionScope -Scope ([string]$exception.Scope) -Item $item) {
                $covered = $exception
                break
            }
        }
        if ($null -eq $covered) {
            $remaining.Add($item)
            continue
        }
        $key = [string]$covered.Scope
        if (-not $applied.Contains($key)) {
            $applied[$key] = [ordered]@{
                Scope         = [string]$covered.Scope
                Justification = [string]$covered.Justification
                Owner         = [string]$covered.Owner
                ApprovedBy    = [string]$covered.ApprovedBy
                ExpiresOn     = [string]$covered.ExpiresOn
                Objects       = 0
            }
        }
        $applied[$key].Objects++
    }

    $finding.Affected = $remaining.ToArray()
    $finding.AffectedCount = $remaining.Count
    $finding.Exceptions = @($applied.Values)
    $finding.ExceptionCount = $items.Count - $remaining.Count
    $finding.ExpiredExceptions = $expired.ToArray()
    if ($remaining.Count -gt 0) {
        $finding.Status = 'NonCompliant'
        $finding.Points = $Rule.Points
    }
    elseif ($items.Count -gt 0) {
        $finding.Status = 'Exception'
    }
    else {
        $finding.Status = 'Compliant'
    }
    if ($notes.Count -gt 0) {
        $finding.Cause = $notes.ToArray() -join ' ; '
    }
    return $finding
}
