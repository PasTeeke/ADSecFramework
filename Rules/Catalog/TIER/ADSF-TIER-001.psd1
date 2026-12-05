@{
    Id                = 'ADSF-TIER-001'
    Version           = '1.0'
    Name              = 'Compte d''administration du Tier 0 hors de l''OU du Tier 0'
    Category          = 'TIER'
    Severity          = 'High'
    Points            = 15
    Description       = 'Des comptes d''administration du Tier 0 ne sont pas rangés dans l''OU réservée au Tier 0 : ils échappent à ses permissions et à ses GPO de restriction. Règle du modèle de tiering : Non applicable tant qu''aucun modèle de tiering n''est déclaré pour le client (lot 5).'
    References        = @()
    Mitre             = @('T1078.002')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFTierAdminOutsideOu' }
    Collections       = @('groups', 'users', 'ous')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Déplacer les comptes dans l''OU du Tier 0 prévue par le modèle de tiering.' }
    Risks             = 'Les GPO de l''OU du Tier 0 s''appliquent aux comptes déplacés (restrictions d''ouverture de session).'
    Prerequisites     = 'Vérifier que les comptes déplacés n''ouvrent pas de session sur des actifs d''un autre tier.'
    ExceptionsAllowed = $true
}
