@{
    Id                = 'ADSF-ACC-006'
    Version           = '1.0'
    Name              = 'Historique de SID renseigné'
    Category          = 'ACC'
    Severity          = 'Medium'
    Points            = 5
    Description       = 'Des comptes ou groupes ont un attribut sIDHistory renseigné, reste d''une migration : le SID ancien donne les droits du compte d''origine.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_sidhistory_present'; Title = 'Comptes ou groupes ayant un historique de SID'; Nature = 'PointDeControle'; Level = 3; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1134.005')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFAccSidHistory' }
    Collections       = @('users', 'computers', 'groups')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Vider sIDHistory une fois la migration terminée et les ACL des ressources traduites.' }
    Risks             = 'Un accès à une ressource encore protégée par l''ancien SID est perdu.'
    Prerequisites     = 'Vérifier que les ressources ont été réattribuées au nouveau SID (traduction des ACL).'
    ExceptionsAllowed = $true
}
