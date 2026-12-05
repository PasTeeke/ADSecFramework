#Requires -Version 5.1
<#
    ADSecFramework - méta-module.
    Charge les modules ADSF.* dans l'ordre des couches (une couche ne dépend que des couches
    inférieures), dans la session globale pour qu'ils se voient entre eux.
    Retirer ce module retire aussi les modules ADSF.* qu'il a chargés.
#>
Set-StrictMode -Version Latest

# Ordre de chargement : fondation (lot 0), connaissance (lot 1), audit (lot 2). Les modules
# des lots suivants s'ajouteront ici.
$script:ADSFModuleOrder = @(
    'ADSF.Logging'
    'ADSF.Configuration'
    'ADSF.Core'
    'ADSF.Discovery'
    'ADSF.Inventory'
    'ADSF.Rules'
    'ADSF.Reporting'
    'ADSF.Audit'
)

foreach ($moduleName in $script:ADSFModuleOrder) {
    $manifest = Join-Path -Path (Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Modules') -ChildPath $moduleName) -ChildPath ('{0}.psd1' -f $moduleName)
    Import-Module -Name $manifest -Global -Force -ErrorAction Stop
}

$ExecutionContext.SessionState.Module.OnRemove = {
    $reverse = @($script:ADSFModuleOrder)
    [System.Array]::Reverse($reverse)
    foreach ($moduleName in $reverse) {
        Remove-Module -Name $moduleName -Force -ErrorAction SilentlyContinue
    }
}

Export-ModuleMember -Function @()
