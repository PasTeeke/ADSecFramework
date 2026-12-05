@{
    Id                = 'ADSF-DC-005'
    Version           = '1.0'
    Name              = 'Comportement de connexion du compte DSRM'
    Category          = 'DC'
    Severity          = 'Medium'
    Points            = 5
    Description       = 'La valeur DsrmAdminLogonBehavior des DC permet d''ouvrir une session réseau avec le compte DSRM alors que l''annuaire fonctionne.'
    References        = @()
    Mitre             = @()
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Host'; Function = $null }
    Collections       = @()
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Mettre DsrmAdminLogonBehavior à 0 (valeur par défaut) ou supprimer la valeur.' }
    Risks             = 'Aucun en fonctionnement normal.'
    Prerequisites     = 'Aucune : constat de configuration.'
    ExceptionsAllowed = $true
}
