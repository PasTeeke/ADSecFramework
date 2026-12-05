@{
    Id                = 'ADSF-TIER-003'
    Version           = '1.0'
    Name              = 'GPO de restriction d''ouverture de session absentes ou non liées'
    Category          = 'TIER'
    Severity          = 'High'
    Points            = 15
    Description       = 'Les GPO qui interdisent aux comptes d''un tier d''ouvrir une session sur les actifs d''un autre tier (droits « Interdire l''ouverture de session ») sont absentes ou ne sont pas liées aux OU des actifs. Règle du modèle de tiering : Non applicable tant qu''aucun modèle de tiering n''est déclaré pour le client (lot 5).'
    References        = @()
    Mitre             = @('T1078.002')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFTierLogonRestriction' }
    Collections       = @('gpos', 'gpolinks', 'sysvol')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Créer et lier les GPO de restriction prévues par le modèle de tiering, liens d''abord désactivés, puis activés lot par lot.' }
    Risks             = 'Un administrateur qui ouvrait une session hors de son tier est refusé.'
    Prerequisites     = 'Journaux d''ouverture de session (événements 4624) des comptes d''administration sur la période d''observation, sans connexion hors tier attendue.'
    ExceptionsAllowed = $true
}
