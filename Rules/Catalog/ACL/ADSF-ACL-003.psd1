@{
    Id                = 'ADSF-ACL-003'
    Version           = '1.0'
    Name              = 'Permissions dangereuses sur AdminSDHolder'
    Category          = 'ACL'
    Severity          = 'Critical'
    Points            = 40
    Description       = 'Une identité hors Tier 0 détient un droit dangereux (contrôle total, écriture, modification des permissions, prise de propriété, écriture d''attribut sensible) sur l''objet AdminSDHolder. Le processus SDProp recopie ces permissions toutes les heures sur tous les comptes et groupes protégés.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_permissions_adminsdholder'; Title = 'Permissions dangereuses sur l''objet adminSDHolder'; Nature = 'PointDeControle'; Level = 1; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1098', 'T1222.001')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFAclAdminSdHolder' }
    Collections       = @('permissions', 'groups', 'users', 'computers')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Retirer l''ACE de l''objet CN=AdminSDHolder,CN=System et laisser SDProp rétablir les comptes protégés.' }
    Risks             = 'Une délégation posée volontairement sur les comptes protégés (outil de gestion des comptes) disparaît.'
    Prerequisites     = 'Rechercher l''outil ou la procédure qui a posé l''ACE ; date de modification de l''objet (événement 5136).'
    ExceptionsAllowed = $true
}
