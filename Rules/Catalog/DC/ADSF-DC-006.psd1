@{
    Id                = 'ADSF-DC-006'
    Version           = '1.0'
    Name              = 'Rôles ou logiciels non nécessaires sur un DC'
    Category          = 'DC'
    Severity          = 'Medium'
    Points            = 5
    Description       = 'Des rôles ou logiciels sans rapport avec les services d''annuaire sont installés sur un DC et élargissent sa surface d''attaque.'
    References        = @()
    Mitre             = @()
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Host'; Function = $null }
    Collections       = @()
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Déplacer ces rôles et logiciels vers des serveurs membres.' }
    Risks             = 'Le service déplacé est interrompu pendant la migration.'
    Prerequisites     = 'Inventaire des rôles et logiciels de chaque DC.'
    ExceptionsAllowed = $true
}
