@{
    Id                = 'ADSF-DC-004'
    Version           = '1.0'
    Name              = 'Service Spouleur d''impression actif sur un DC'
    Category          = 'DC'
    Severity          = 'High'
    Points            = 15
    Description       = 'Le service Spouleur d''impression est démarré sur un DC : il expose des appels distants utilisés pour forcer l''authentification du DC.'
    References        = @()
    Mitre             = @()
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Host'; Function = $null }
    Collections       = @()
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Arrêter et désactiver le service Spouleur sur les DC.' }
    Risks             = 'Les imprimantes publiées dans l''annuaire par le DC ne sont plus élaguées.'
    Prerequisites     = 'Vérifier qu''aucune file d''impression n''est hébergée sur le DC.'
    ExceptionsAllowed = $true
}
