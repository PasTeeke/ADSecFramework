@{
    Id                = 'ADSF-DC-003'
    Version           = '1.0'
    Name              = 'Compte de DC hors de l''OU Domain Controllers'
    Category          = 'DC'
    Severity          = 'Medium'
    Points            = 5
    Description       = 'Des comptes ordinateurs de DC ne sont pas dans l''OU des contrôleurs de domaine : ils ne reçoivent pas les GPO des DC et peuvent hériter de délégations d''une autre OU.'
    References        = @()
    Mitre             = @()
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFDcOutsideOu' }
    Collections       = @('computers', 'topology')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Déplacer le compte du DC dans l''OU Domain Controllers.' }
    Risks             = 'Le DC reçoit les GPO des DC et perd celles de son OU actuelle.'
    Prerequisites     = 'Comparer les GPO appliquées dans les deux OU.'
    ExceptionsAllowed = $true
}
