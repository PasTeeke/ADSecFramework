@{
    Id                = 'ADSF-PRIV-009'
    Version           = '1.0'
    Name              = 'Mot de passe ancien sur un compte privilégié'
    Category          = 'PRIV'
    Severity          = 'Medium'
    Points            = 5
    Description       = 'Des comptes privilégiés, dont l''administrateur intégré (RID 500), ont un mot de passe plus ancien que le seuil AdminPasswordMaxAgeDays du profil client. Le point de contrôle ANSSI fixe la limite à 3 ans ; le seuil par défaut d''ADSF est plus strict.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_password_change_priv'; Title = 'Comptes privilégiés dont le mot de passe est inchangé depuis plus de 3 ans'; Nature = 'PointDeControle'; Level = 1; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1110.002')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFPrivPasswordAge' }
    Collections       = @('groups', 'users')
    Parameters        = @{ AdminPasswordMaxAgeDays = 365 }
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Changer le mot de passe des comptes concernés ; pour le RID 500, le conserver sous séquestre.' }
    Risks             = 'Un service ou une tâche planifiée qui utilise le compte cesse de fonctionner jusqu''à la mise à jour du mot de passe.'
    Prerequisites     = 'Recenser les services et tâches planifiées qui utilisent chaque compte.'
    ExceptionsAllowed = $true
}
