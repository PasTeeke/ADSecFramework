@{
    Id                = 'ADSF-KRB-001'
    Version           = '1.0'
    Name              = 'Mot de passe du compte krbtgt ancien'
    Category          = 'KRB'
    Severity          = 'High'
    Points            = 15
    Description       = 'Le mot de passe du compte krbtgt est plus ancien que le seuil KrbtgtPasswordMaxAgeDays du profil client. Le point de contrôle ANSSI fixe la limite à un an ; le seuil par défaut d''ADSF est plus strict.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_krbtgt'; Title = 'Mot de passe du compte krbtgt inchangé depuis plus d''un an'; Nature = 'PointDeControle'; Level = 2; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1558.001')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFKrbKrbtgtPasswordAge' }
    Collections       = @('users')
    Parameters        = @{ KrbtgtPasswordMaxAgeDays = 180 }
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Changer deux fois le mot de passe du compte krbtgt, en laissant la réplication et la durée de vie des tickets s''écouler entre les deux changements.' }
    Risks             = 'Opération irréversible : un changement trop rapide invalide les tickets en cours et provoque des échecs d''authentification.'
    Prerequisites     = 'Réplication saine entre tous les DC (repadmin) et sauvegarde récente de l''AD.'
    ExceptionsAllowed = $false
}
