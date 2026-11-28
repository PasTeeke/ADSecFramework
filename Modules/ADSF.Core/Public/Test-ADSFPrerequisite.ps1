function Test-ADSFPrerequisite {
    <#
    .SYNOPSIS
        Contrôle les prérequis d'une opération et renvoie un résultat par contrôle.
    .DESCRIPTION
        Contrôles disponibles :
          PowerShellVersion : PowerShell 5.1 ou ultérieur.
          ADModule          : module ActiveDirectory (RSAT) disponible.
          GPModule          : module GroupPolicy (RSAT) disponible.
          DCReachable       : service ADWS (port 9389) joignable sur le DC de la session.
          DomainLevel2016   : niveau fonctionnel du domaine 2016 ou ultérieur.
          ExecutionProfile  : session ouverte avec le profil Privilégié.
          PawHost           : machine d'exécution de confiance Tier 0 (poste d'administration
                              Tier 0 ou contrôleur de domaine du domaine cible).
          Integrity         : intégrité du framework (Test-ADSFIntegrity).
        Les contrôles qui dépendent du domaine exigent une session ouverte.
        La fonction ne lève pas d'erreur : chaque contrôle renvoie Pass, Warn ou Fail.
    .PARAMETER Requirement
        Contrôles à exécuter.
    .PARAMETER Context
        Contexte de session ; par défaut, celui de la session ouverte.
    .EXAMPLE
        Test-ADSFPrerequisite -Requirement PowerShellVersion, ADModule, GPModule
    .EXAMPLE
        $results = Test-ADSFPrerequisite -Requirement DomainLevel2016, ExecutionProfile, PawHost
        if ($results.Status -contains 'Fail') { return }
    .OUTPUTS
        ADSF.ValidationResult
    #>
    [CmdletBinding()]
    [OutputType('ADSF.ValidationResult')]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('PowerShellVersion', 'ADModule', 'GPModule', 'DCReachable', 'DomainLevel2016', 'ExecutionProfile', 'PawHost', 'Integrity')]
        [string[]]$Requirement,

        [psobject]$Context
    )

    if ($null -eq $Context) {
        $Context = $script:ADSFContext
    }
    $needsContext = @('DCReachable', 'DomainLevel2016', 'ExecutionProfile', 'PawHost')

    foreach ($name in $Requirement) {
        if ($needsContext -contains $name -and $null -eq $Context) {
            New-ADSFValidationResult -Name $name -Status 'Fail' -Message $script:Strings.PrereqContextRequired -Code 'ADSF.CORE.003'
            continue
        }

        switch ($name) {
            'PowerShellVersion' {
                $version = $PSVersionTable.PSVersion
                if ($version -ge [version]'5.1') {
                    New-ADSFValidationResult -Name $name -Status 'Pass' -Message ($script:Strings.PrereqPowerShellOk -f $version, $PSVersionTable.PSEdition)
                }
                else {
                    New-ADSFValidationResult -Name $name -Status 'Fail' -Message ($script:Strings.PrereqPowerShellFail -f $version)
                }
            }
            { $_ -in @('ADModule', 'GPModule') } {
                $moduleName = 'ActiveDirectory'
                if ($name -eq 'GPModule') {
                    $moduleName = 'GroupPolicy'
                }
                $module = Get-Module -ListAvailable -Name $moduleName | Sort-Object -Property Version -Descending | Select-Object -First 1
                if ($null -ne $module) {
                    New-ADSFValidationResult -Name $name -Status 'Pass' -Message ($script:Strings.PrereqModuleOk -f $moduleName, $module.Version) -Target $moduleName
                }
                else {
                    New-ADSFValidationResult -Name $name -Status 'Fail' -Message ($script:Strings.PrereqModuleMissing -f $moduleName) -Target $moduleName -Code 'ADSF.CORE.001'
                }
            }
            'DCReachable' {
                $server = [string]$Context.Server
                if (-not [string]::IsNullOrEmpty($server) -and (Test-ADSFTcpPort -HostName $server -Port 9389)) {
                    New-ADSFValidationResult -Name $name -Status 'Pass' -Message ($script:Strings.PrereqDcOk -f $server) -Target $server
                }
                else {
                    New-ADSFValidationResult -Name $name -Status 'Fail' -Message ($script:Strings.PrereqDcFail -f $server) -Target $server -Code 'ADSF.CORE.002'
                }
            }
            'DomainLevel2016' {
                $mode = [string]$Context.DomainMode
                $rank = Get-ADSFDomainModeRank -Mode $mode
                $minimum = Get-ADSFDomainModeRank -Mode 'Windows2016Domain'
                if ($rank -lt 0) {
                    New-ADSFValidationResult -Name $name -Status 'Warn' -Message ($script:Strings.PrereqLevelUnknown -f $mode) -Target $Context.Domain
                }
                elseif ($rank -ge $minimum) {
                    New-ADSFValidationResult -Name $name -Status 'Pass' -Message ($script:Strings.PrereqLevelOk -f $mode) -Target $Context.Domain
                }
                else {
                    New-ADSFValidationResult -Name $name -Status 'Fail' -Message ($script:Strings.PrereqLevelFail -f $mode) -Target $Context.Domain
                }
            }
            'ExecutionProfile' {
                if ([string]$Context.ExecutionProfile -eq 'Privileged') {
                    New-ADSFValidationResult -Name $name -Status 'Pass' -Message $script:Strings.PrereqProfileOk
                }
                else {
                    New-ADSFValidationResult -Name $name -Status 'Fail' -Message ($script:Strings.PrereqProfileFail -f $Context.ExecutionProfile) -Code 'ADSF.CORE.012'
                }
            }
            'PawHost' {
                $executionHost = $Context.ExecutionHost
                if ($null -ne $executionHost -and $executionHost.IsTrustedTier0Host) {
                    New-ADSFValidationResult -Name $name -Status 'Pass' -Message ($script:Strings.PrereqPawOk -f $executionHost.ComputerName) -Target $executionHost.ComputerName
                }
                else {
                    $computerName = [System.Environment]::MachineName
                    if ($null -ne $executionHost) {
                        $computerName = $executionHost.ComputerName
                    }
                    New-ADSFValidationResult -Name $name -Status 'Fail' -Message ($script:Strings.PrereqPawFail -f $computerName) -Target $computerName -Code 'ADSF.CORE.014'
                }
            }
            'Integrity' {
                Test-ADSFIntegrity
            }
        }
    }
}
