@{
    Id                = 'ADSF-ACL-004'
    Version           = '1.0'
    Name              = 'Propriétaire hors Tier 0 sur un actif Tier 0'
    Category          = 'ACL'
    Severity          = 'High'
    Points            = 15
    Description       = 'Le propriétaire d''un actif Tier 0 (groupe ou compte d''administration, contrôleur de domaine, GPO des DC, serveur Tier 0) est une identité hors Tier 0. Le propriétaire peut toujours modifier les permissions de l''objet, donc en prendre le contrôle.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_owner'; Title = 'Objets ayant un propriétaire inadapté'; Nature = 'PointDeControle'; Level = 3; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1222.001')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFAclTier0Owner' }
    Collections       = @('permissions', 'groups', 'users', 'computers')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Donner la propriété de l''objet au groupe Domain Admins.' }
    Risks             = 'Aucun effet fonctionnel attendu ; un outil qui comptait sur la propriété pour gérer l''objet perd ce droit.'
    Prerequisites     = 'Aucune : constat de configuration.'
    ExceptionsAllowed = $true
}
