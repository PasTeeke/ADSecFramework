# Fonctions internes du modèle de plan.

function ConvertTo-ADSFJsonString {
    <#
    .SYNOPSIS
        Chaîne JSON échappée de façon déterministe (indépendante de la version de PowerShell).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Value
    )

    $builder = New-Object -TypeName System.Text.StringBuilder
    $null = $builder.Append('"')
    foreach ($character in $Value.ToCharArray()) {
        $code = [int]$character
        switch ($code) {
            34 { $null = $builder.Append('\"') }
            92 { $null = $builder.Append('\\') }
            8 { $null = $builder.Append('\b') }
            12 { $null = $builder.Append('\f') }
            10 { $null = $builder.Append('\n') }
            13 { $null = $builder.Append('\r') }
            9 { $null = $builder.Append('\t') }
            default {
                if ($code -lt 32) {
                    $null = $builder.Append(('\u{0:x4}' -f $code))
                }
                else {
                    $null = $builder.Append($character)
                }
            }
        }
    }
    $null = $builder.Append('"')
    return $builder.ToString()
}

function ConvertTo-ADSFCanonicalJson {
    <#
    .SYNOPSIS
        Sérialisation JSON canonique, base de l'empreinte des plans.
    .DESCRIPTION
        Clés triées (ordre ordinal), aucun espace, dates en UTC au format
        yyyy-MM-ddTHH:mm:ss.fffZ, nombres en culture invariante, échappement déterministe.
        Une table en mémoire et le même objet relu depuis un fichier JSON, sous PowerShell 5.1
        comme sous PowerShell 7, produisent donc la même chaîne et la même empreinte.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()]
        [object]$InputObject,

        [string[]]$ExcludeProperty = @()
    )

    $culture = [System.Globalization.CultureInfo]::InvariantCulture
    if ($null -eq $InputObject) {
        return 'null'
    }
    if ($InputObject -is [bool]) {
        if ($InputObject) { return 'true' }
        return 'false'
    }
    if ($InputObject -is [string]) {
        return ConvertTo-ADSFJsonString -Value $InputObject
    }
    if ($InputObject -is [datetime]) {
        return ConvertTo-ADSFJsonString -Value (Get-ADSFUtcTimestamp -Date $InputObject)
    }
    if ($InputObject -is [System.DateTimeOffset]) {
        return ConvertTo-ADSFJsonString -Value (Get-ADSFUtcTimestamp -Date $InputObject.UtcDateTime)
    }
    if ($InputObject -is [double] -or $InputObject -is [single]) {
        return $InputObject.ToString('R', $culture)
    }
    if ($InputObject -is [decimal] -or $InputObject -is [int] -or $InputObject -is [long] -or $InputObject -is [int16] -or
        $InputObject -is [byte] -or $InputObject -is [uint16] -or $InputObject -is [uint32] -or $InputObject -is [uint64] -or $InputObject -is [sbyte]) {
        return $InputObject.ToString($culture)
    }
    if ($InputObject -is [enum]) {
        return ConvertTo-ADSFJsonString -Value $InputObject.ToString()
    }
    if ($InputObject -is [System.Collections.IDictionary]) {
        $keys = [string[]]@($InputObject.Keys | ForEach-Object -Process { [string]$_ } | Where-Object -FilterScript { $ExcludeProperty -notcontains $_ })
        [System.Array]::Sort($keys, [System.StringComparer]::Ordinal)
        $parts = foreach ($key in $keys) {
            (ConvertTo-ADSFJsonString -Value $key) + ':' + (ConvertTo-ADSFCanonicalJson -InputObject $InputObject[$key])
        }
        return '{' + (@($parts) -join ',') + '}'
    }
    if ($InputObject.GetType().FullName -eq 'System.Management.Automation.PSCustomObject') {
        $properties = @{}
        foreach ($property in $InputObject.PSObject.Properties) {
            if ($ExcludeProperty -notcontains $property.Name) {
                $properties[$property.Name] = $property.Value
            }
        }
        $keys = [string[]]@($properties.Keys)
        [System.Array]::Sort($keys, [System.StringComparer]::Ordinal)
        $parts = foreach ($key in $keys) {
            (ConvertTo-ADSFJsonString -Value $key) + ':' + (ConvertTo-ADSFCanonicalJson -InputObject $properties[$key])
        }
        return '{' + (@($parts) -join ',') + '}'
    }
    if ($InputObject -is [System.Collections.IEnumerable]) {
        $parts = foreach ($item in $InputObject) {
            ConvertTo-ADSFCanonicalJson -InputObject $item
        }
        return '[' + (@($parts) -join ',') + ']'
    }
    return ConvertTo-ADSFJsonString -Value $InputObject.ToString()
}

function Assert-ADSFPlanPropertyName {
    <#
    .SYNOPSIS
        Lève ADSF.CORE.044 si un nom de propriété désigne un secret (un plan n'en contient jamais).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Name,

        [string]$Path = 'valeur'
    )

    if ($Name -match $script:PlanSecretNamePattern) {
        $record = New-ADSFErrorRecord -Code 'ADSF.CORE.044' -MessageData @(('{0}.{1}' -f $Path, $Name), ($script:Strings.PlanSecretName -f $Name))
        $PSCmdlet.ThrowTerminatingError($record)
    }
}

function ConvertTo-ADSFPlanValue {
    <#
    .SYNOPSIS
        Normalise une valeur avant son insertion dans un plan.
    .DESCRIPTION
        Accepte : $null, chaînes, booléens, nombres, dates (converties au format canonique),
        énumérations, GUID et SID (convertis en chaîne), tables, PSCustomObject et listes.
        Refuse (ADSF.CORE.044) : secrets (SecureString, PSCredential, NetworkCredential),
        propriétés dont le nom désigne un secret (Password, Secret, Token...), chaînes de date
        ISO dans un autre format que le format canonique, et tout autre type d'objet.
        Les attributs qui ne font que mentionner un secret (PasswordNeverExpires,
        msDS-KeyVersionNumber...) restent acceptés.
    #>
    [CmdletBinding()]
    param(
        [AllowNull()]
        [object]$InputObject,

        [string]$Path = 'valeur',

        [int]$Depth = 0
    )

    if ($null -eq $InputObject) {
        return $null
    }
    if ($Depth -gt 16) {
        $record = New-ADSFErrorRecord -Code 'ADSF.CORE.044' -MessageData @($Path, ($script:Strings.PlanUnsupportedType -f 'profondeur > 16'))
        $PSCmdlet.ThrowTerminatingError($record)
    }
    if ($InputObject -is [System.Security.SecureString] -or $InputObject -is [System.Management.Automation.PSCredential] -or
        $InputObject -is [System.Net.NetworkCredential]) {
        $record = New-ADSFErrorRecord -Code 'ADSF.CORE.044' -MessageData @($Path, $script:Strings.PlanSecretValue)
        $PSCmdlet.ThrowTerminatingError($record)
    }
    if ($InputObject -is [string]) {
        if ($InputObject -match $script:IsoDateTimePattern -and $InputObject -notmatch $script:CanonicalTimestampPattern) {
            $record = New-ADSFErrorRecord -Code 'ADSF.CORE.044' -MessageData @($Path, ($script:Strings.PlanNonCanonicalDate -f $InputObject))
            $PSCmdlet.ThrowTerminatingError($record)
        }
        return $InputObject
    }
    if ($InputObject -is [bool] -or $InputObject -is [int] -or $InputObject -is [long] -or $InputObject -is [double] -or $InputObject -is [decimal]) {
        return $InputObject
    }
    if ($InputObject -is [datetime]) {
        return Get-ADSFUtcTimestamp -Date $InputObject
    }
    if ($InputObject -is [System.DateTimeOffset]) {
        return Get-ADSFUtcTimestamp -Date $InputObject.UtcDateTime
    }
    if ($InputObject -is [enum] -or $InputObject -is [guid] -or $InputObject -is [System.Security.Principal.SecurityIdentifier]) {
        return $InputObject.ToString()
    }
    if ($InputObject -is [System.Collections.IDictionary]) {
        $result = [ordered]@{}
        foreach ($key in @($InputObject.Keys)) {
            Assert-ADSFPlanPropertyName -Name ([string]$key) -Path $Path
            $result[[string]$key] = ConvertTo-ADSFPlanValue -InputObject $InputObject[$key] -Path ('{0}.{1}' -f $Path, $key) -Depth ($Depth + 1)
        }
        return $result
    }
    if ($InputObject.GetType().FullName -eq 'System.Management.Automation.PSCustomObject') {
        $result = [ordered]@{}
        foreach ($property in $InputObject.PSObject.Properties) {
            Assert-ADSFPlanPropertyName -Name $property.Name -Path $Path
            $result[$property.Name] = ConvertTo-ADSFPlanValue -InputObject $property.Value -Path ('{0}.{1}' -f $Path, $property.Name) -Depth ($Depth + 1)
        }
        return $result
    }
    if ($InputObject -is [System.Collections.IEnumerable]) {
        $list = [System.Collections.Generic.List[object]]::new()
        $index = 0
        foreach ($item in $InputObject) {
            $list.Add((ConvertTo-ADSFPlanValue -InputObject $item -Path ('{0}[{1}]' -f $Path, $index) -Depth ($Depth + 1)))
            $index++
        }
        return , $list.ToArray()
    }
    if ($InputObject -is [int16] -or $InputObject -is [byte] -or $InputObject -is [uint16] -or $InputObject -is [uint32] -or $InputObject -is [single]) {
        return $InputObject
    }
    $record = New-ADSFErrorRecord -Code 'ADSF.CORE.044' -MessageData @($Path, ($script:Strings.PlanUnsupportedType -f $InputObject.GetType().FullName))
    $PSCmdlet.ThrowTerminatingError($record)
}

function Test-ADSFPlanStructure {
    <#
    .SYNOPSIS
        Vérifie la structure d'un plan (en mémoire ou relu) et renvoie la liste des écarts.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [psobject]$Plan
    )

    $issues = [System.Collections.Generic.List[object]]::new()
    $names = @($Plan.PSObject.Properties | ForEach-Object -Process { $_.Name })
    foreach ($required in @('SchemaVersion', 'PlanId', 'Kind', 'Status', 'Approval', 'Batches')) {
        if ($names -notcontains $required) {
            $issues.Add((New-ADSFValidationIssue -Path $required -Message $script:Strings.PlanMissingProperty -Code 'ADSF.CORE.040'))
        }
    }
    if ($issues.Count -gt 0) {
        return $issues.ToArray()
    }

    if ([string]$Plan.SchemaVersion -notmatch '^1\.\d+$') {
        $issues.Add((New-ADSFValidationIssue -Path 'SchemaVersion' -Message ($script:Strings.PlanBadValue -f $Plan.SchemaVersion) -Code 'ADSF.CORE.040'))
    }
    if ([string]$Plan.PlanId -notmatch '^PLN-\d{8}-\d{6}-[0-9a-f]{4}$') {
        $issues.Add((New-ADSFValidationIssue -Path 'PlanId' -Message ($script:Strings.PlanBadValue -f $Plan.PlanId) -Code 'ADSF.CORE.040'))
    }
    if ([string]$Plan.Kind -notmatch '^[A-Za-z][A-Za-z0-9]{2,63}$') {
        $issues.Add((New-ADSFValidationIssue -Path 'Kind' -Message ($script:Strings.PlanBadValue -f $Plan.Kind) -Code 'ADSF.CORE.040'))
    }
    if ($script:PlanStatuses -cnotcontains [string]$Plan.Status) {
        $issues.Add((New-ADSFValidationIssue -Path 'Status' -Message ($script:Strings.PlanBadValue -f $Plan.Status) -Code 'ADSF.CORE.040'))
    }

    $batchIds = @{}
    $opIds = @{}
    $batchIndex = 0
    foreach ($batch in @($Plan.Batches)) {
        $batchPath = 'Batches[{0}]' -f $batchIndex
        $batchNames = @($batch.PSObject.Properties | ForEach-Object -Process { $_.Name })
        if ($batchNames -notcontains 'BatchId' -or $batchNames -notcontains 'Operations') {
            $issues.Add((New-ADSFValidationIssue -Path $batchPath -Message $script:Strings.PlanMissingProperty -Code 'ADSF.CORE.040'))
            $batchIndex++
            continue
        }
        $batchId = 0
        if (-not [int]::TryParse([string]$batch.BatchId, [ref]$batchId) -or $batchId -lt 1 -or $batchIds.ContainsKey($batchId)) {
            $issues.Add((New-ADSFValidationIssue -Path ('{0}.BatchId' -f $batchPath) -Message ($script:Strings.PlanBadValue -f $batch.BatchId) -Code 'ADSF.CORE.040'))
        }
        $batchIds[$batchId] = $true

        $opIndex = 0
        foreach ($operation in @($batch.Operations)) {
            $opPath = '{0}.Operations[{1}]' -f $batchPath, $opIndex
            $opNames = @($operation.PSObject.Properties | ForEach-Object -Process { $_.Name })
            foreach ($required in @('OpId', 'Type', 'Target', 'Risk')) {
                if ($opNames -notcontains $required) {
                    $issues.Add((New-ADSFValidationIssue -Path ('{0}.{1}' -f $opPath, $required) -Message $script:Strings.PlanMissingProperty -Code 'ADSF.CORE.040'))
                }
            }
            if ($opNames -contains 'OpId') {
                if ([string]$operation.OpId -notmatch '^OP-\d{4,}$' -or $opIds.ContainsKey([string]$operation.OpId)) {
                    $issues.Add((New-ADSFValidationIssue -Path ('{0}.OpId' -f $opPath) -Message ($script:Strings.PlanBadValue -f $operation.OpId) -Code 'ADSF.CORE.040'))
                }
                $opIds[[string]$operation.OpId] = $true
            }
            if ($opNames -contains 'Type' -and [string]$operation.Type -notmatch '^[A-Z][A-Za-z0-9]*\.[A-Z][A-Za-z0-9]*$') {
                $issues.Add((New-ADSFValidationIssue -Path ('{0}.Type' -f $opPath) -Message ($script:Strings.PlanBadValue -f $operation.Type) -Code 'ADSF.CORE.040'))
            }
            if ($opNames -contains 'Risk' -and $script:PlanRisks -cnotcontains [string]$operation.Risk) {
                $issues.Add((New-ADSFValidationIssue -Path ('{0}.Risk' -f $opPath) -Message ($script:Strings.PlanBadValue -f $operation.Risk) -Code 'ADSF.CORE.040'))
            }
            if ($opNames -contains 'Target' -and $null -eq $operation.Target) {
                $issues.Add((New-ADSFValidationIssue -Path ('{0}.Target' -f $opPath) -Message $script:Strings.PlanMissingProperty -Code 'ADSF.CORE.040'))
            }
            $opIndex++
        }
        $batchIndex++
    }
    return $issues.ToArray()
}

function ConvertTo-ADSFPlanObject {
    <#
    .SYNOPSIS
        Reconstruit un objet ADSF.Plan modifiable à partir d'un plan relu depuis un fichier JSON.
    #>
    [CmdletBinding()]
    [OutputType('ADSF.Plan')]
    param(
        [Parameter(Mandatory)]
        [psobject]$Source
    )

    $batches = [System.Collections.Generic.List[object]]::new()
    foreach ($batch in @($Source.Batches)) {
        $operations = [System.Collections.Generic.List[object]]::new()
        foreach ($operation in @($batch.Operations)) {
            $operations.Add($operation)
        }
        $batches.Add([pscustomobject]@{
                BatchId    = [int]$batch.BatchId
                Operations = $operations
            })
    }

    $approval = [pscustomobject]@{ By = $null; At = $null; PlanSha256 = $null }
    if ($null -ne $Source.Approval) {
        $approval = $Source.Approval
    }

    $plan = [pscustomobject][ordered]@{
        SchemaVersion = [string]$Source.SchemaVersion
        PlanId        = [string]$Source.PlanId
        Kind          = [string]$Source.Kind
        Description   = Get-ADSFOptionalProperty -InputObject $Source -Name 'Description'
        Client        = Get-ADSFOptionalProperty -InputObject $Source -Name 'Client'
        Mission       = Get-ADSFOptionalProperty -InputObject $Source -Name 'Mission'
        Domain        = Get-ADSFOptionalProperty -InputObject $Source -Name 'Domain'
        TargetDC      = Get-ADSFOptionalProperty -InputObject $Source -Name 'TargetDC'
        RunId         = Get-ADSFOptionalProperty -InputObject $Source -Name 'RunId'
        SnapshotId    = Get-ADSFOptionalProperty -InputObject $Source -Name 'SnapshotId'
        CreatedAt     = Get-ADSFOptionalProperty -InputObject $Source -Name 'CreatedAt'
        CreatedBy     = Get-ADSFOptionalProperty -InputObject $Source -Name 'CreatedBy'
        Status        = [string]$Source.Status
        Approval      = $approval
        Batches       = $batches
    }
    $plan.PSObject.TypeNames.Insert(0, 'ADSF.Plan')
    return $plan
}
