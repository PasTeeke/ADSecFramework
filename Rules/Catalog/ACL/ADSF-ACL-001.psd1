@{
    Id                = 'ADSF-ACL-001'
    Version           = '1.0'
    Name              = 'Chemin de contrôle vers le Tier 0 depuis une identité hors Tier 0'
    Category          = 'ACL'
    Severity          = 'Critical'
    Points            = 40
    Description       = 'Une identité qui n''est pas d''administration (compte, groupe, ordinateur, identité bien connue) peut, de proche en proche, prendre le contrôle d''un actif Tier 0 : groupes et comptes d''administration, contrôleurs de domaine, racine du domaine, AdminSDHolder, GPO qui s''appliquent aux DC, serveurs AD CS ou Entra Connect, actifs déclarés dans Tier0Assets.psd1. Le chemin le plus court est donné étape par étape (droits d''ACE, propriétaire, appartenance, héritage d''OU, portée de GPO, délégation). Seule l''identité qui détient le premier droit est listée ; les membres d''un groupe exposé sont comptés avec lui. Limites : l''héritage bloqué des GPO n''est pas pris en compte et les ACL des dossiers SYSVOL ne sont pas lues.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_privileged_members_perm'; Title = 'Permissions dangereuses sur des membres de groupes privilégiés (chemins de contrôle)'; Nature = 'PointDeControle'; Level = 1; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_permissions_dc'; Title = 'Permissions dangereuses sur les objets contrôleurs de domaine (chemins de contrôle)'; Nature = 'PointDeControle'; Level = 1; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_permissions_gpo_priv'; Title = 'Permissions dangereuses sur les objets de GPO s''appliquant aux membres des groupes privilégiés (chemins de contrôle)'; Nature = 'PointDeControle'; Level = 1; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_permissions_gpo_container_priv'; Title = 'Permissions dangereuses sur des conteneurs d''objets privilégiés (chemins de contrôle)'; Nature = 'PointDeControle'; Level = 2; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1222.001', 'T1098')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFAclControlPath' }
    Collections       = @('permissions', 'groups', 'users', 'computers')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Couper le chemin au premier droit : retirer l''ACE, rendre la propriété aux Domain Admins, ou sortir l''identité du groupe. Si la délégation est voulue, la confier à un compte d''administration du Tier 0.' }
    Risks             = 'Une délégation retirée peut casser une tâche d''exploitation (création de comptes, réinitialisation de mots de passe, déploiement).'
    Prerequisites     = 'Identifier l''usage de chaque délégation avec l''équipe qui la détient ; vérifier dans les journaux de sécurité (événements 4662, 5136) qu''elle n''est pas utilisée par un traitement automatique.'
    ExceptionsAllowed = $true
}
