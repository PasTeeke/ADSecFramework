@{
    Id                = 'ADSF-GPO-005'
    Version           = '1.0'
    Name              = 'Droit de modifier une GPO du domaine ou des DC hors Tier 0'
    Category          = 'GPO'
    Severity          = 'High'
    Points            = 15
    Description       = 'Des identités hors Tier 0 peuvent modifier une GPO liée à la racine du domaine ou à l''OU des contrôleurs de domaine (propriétaire, contrôle total, écriture, modification des permissions) : elles peuvent exécuter du code sur les DC ou sur les comptes privilégiés.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_permissions_gpo_priv'; Title = 'Permissions dangereuses sur les objets de GPO s''appliquant aux membres des groupes privilégiés (chemins de contrôle)'; Nature = 'PointDeControle'; Level = 1; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1484.001')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFGpoWriteNonTier0' }
    Collections       = @('acls', 'gpolinks', 'gpos', 'groups')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Retirer les droits d''écriture de ces identités sur l''objet GPO et sur son dossier SYSVOL ; confier la gestion de ces GPO aux administrateurs du Tier 0.' }
    Risks             = 'L''équipe qui gérait ces GPO perd la main : prévoir une délégation au bon tier.'
    Prerequisites     = 'Recenser les personnes qui modifient ces GPO.'
    ExceptionsAllowed = $true
}
