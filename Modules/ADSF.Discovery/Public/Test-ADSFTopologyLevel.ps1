function Test-ADSFTopologyLevel {
    <#
    .SYNOPSIS
        Signale les DC et niveaux fonctionnels qui interdisent les modes d'écriture.
    .DESCRIPTION
        Le dossier d'architecture fixe l'audit dès Windows Server 2012 R2 et l'écriture à
        partir de 2016. Le résultat porte :
        - une erreur par DC antérieur à Windows Server 2016 (ADSF.DISC.002) ;
        - une erreur si le niveau fonctionnel du domaine ou de la forêt est inférieur à 2016
          (ADSF.DISC.003) ;
        - un avertissement par DC sous Windows Server 2016, hors support le 12 janvier 2027
          (ADSF.DISC.004) ;
        - un avertissement par DC dont la version n'est pas reconnue (ADSF.DISC.005).
        Une erreur n'empêche pas l'audit : elle signifie que les modes Préparation et
        Application seront refusés sur ce domaine.
    .PARAMETER Topology
        Résultat de Get-ADSFTopology ; par défaut, la topologie de la session ouverte.
    .EXAMPLE
        Test-ADSFTopologyLevel | Select-Object -ExpandProperty Errors
    .EXAMPLE
        $topology = Get-ADSFTopology
        (Test-ADSFTopologyLevel -Topology $topology).Status
    .OUTPUTS
        ADSF.ValidationResult. Data contient Controllers, DomainMode et ForestMode.
    #>
    [CmdletBinding()]
    [OutputType('ADSF.ValidationResult')]
    param(
        [AllowNull()]
        [object]$Topology
    )

    if ($null -eq $Topology) {
        # Une erreur levée par une autre fonction ne termine que l'instruction appelante :
        # elle est relancée ici pour arrêter aussi cette fonction.
        try {
            $Topology = Get-ADSFTopology
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
    }

    $errors = [System.Collections.Generic.List[object]]::new()
    $warnings = [System.Collections.Generic.List[object]]::new()
    $controllers = [System.Collections.Generic.List[object]]::new()

    foreach ($record in @($Topology.Records | Where-Object -FilterScript { $_.Type -eq 'DomainController' })) {
        $data = $record.Data
        $hostName = [string](Get-ADSFRawValue -InputObject $data -Name 'HostName')
        $build = Get-ADSFRawValue -InputObject $data -Name 'OperatingSystemBuild'
        $version = [string](Get-ADSFRawValue -InputObject $data -Name 'WindowsServerVersion')
        $controllers.Add([ordered]@{ HostName = $hostName; WindowsServerVersion = $version; Build = $build })
        $path = 'DomainController[{0}]' -f $hostName
        if ($null -eq $build -or [string]::IsNullOrEmpty($version)) {
            $text = [string](Get-ADSFRawValue -InputObject $data -Name 'OperatingSystemVersion')
            $message = (New-ADSFErrorRecord -Code 'ADSF.DISC.005' -MessageData @($hostName, $text)).Exception.Message
            $warnings.Add((New-ADSFValidationIssue -Path $path -Message $message -Code 'ADSF.DISC.005'))
        }
        elseif ([int]$build -lt 14393) {
            $message = (New-ADSFErrorRecord -Code 'ADSF.DISC.002' -MessageData @($hostName, $version)).Exception.Message
            $errors.Add((New-ADSFValidationIssue -Path $path -Message $message -Code 'ADSF.DISC.002'))
        }
        elseif ([int]$build -lt 17763) {
            $message = (New-ADSFErrorRecord -Code 'ADSF.DISC.004' -MessageData @($hostName)).Exception.Message
            $warnings.Add((New-ADSFValidationIssue -Path $path -Message $message -Code 'ADSF.DISC.004'))
        }
    }

    foreach ($level in @(@{ Path = 'DomainMode'; Value = [string]$Topology.DomainMode }, @{ Path = 'ForestMode'; Value = [string]$Topology.ForestMode })) {
        $year = Get-ADSFFunctionalLevelYear -Mode $level.Value
        if ($null -eq $year -or $year -lt 2016) {
            $message = (New-ADSFErrorRecord -Code 'ADSF.DISC.003' -MessageData @($level.Path, $level.Value)).Exception.Message
            $errors.Add((New-ADSFValidationIssue -Path $level.Path -Message $message -Code 'ADSF.DISC.003'))
        }
    }

    $data = [ordered]@{
        Controllers = $controllers.ToArray()
        DomainMode  = [string]$Topology.DomainMode
        ForestMode  = [string]$Topology.ForestMode
    }
    if ($errors.Count -gt 0) {
        $summary = $script:Strings.LevelWriteRefused -f $errors.Count
    }
    elseif ($warnings.Count -gt 0) {
        $summary = $script:Strings.LevelWarnings -f $warnings.Count
    }
    else {
        $summary = $script:Strings.LevelOk -f $controllers.Count
    }
    return (New-ADSFValidationResult -Name 'TopologyLevel' -Message $summary -Target $Topology.Domain -Errors $errors.ToArray() -Warnings $warnings.ToArray() -Data $data)
}
