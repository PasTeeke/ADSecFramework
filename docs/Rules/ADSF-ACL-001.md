# ADSF-ACL-001 : Chemin de contrôle vers le Tier 0 depuis une identité hors Tier 0

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| ACL | Critical | 40 | 1.0 | Directory | oui |

Une identité qui n'est pas d'administration (compte, groupe, ordinateur, identité bien connue) peut, de proche en proche, prendre le contrôle d'un actif Tier 0 : groupes et comptes d'administration, contrôleurs de domaine, racine du domaine, AdminSDHolder, GPO qui s'appliquent aux DC, serveurs AD CS ou Entra Connect, actifs déclarés dans Tier0Assets.psd1. Le chemin le plus court est donné étape par étape (droits d'ACE, propriétaire, appartenance, héritage d'OU, portée de GPO, délégation). Seule l'identité qui détient le premier droit est listée ; les membres d'un groupe exposé sont comptés avec lui. Limites : l'héritage bloqué des GPO n'est pas pris en compte et les ACL des dossiers SYSVOL ne sont pas lues.

## Références

- ANSSI, points de contrôle Active Directory, vuln_privileged_members_perm : « Permissions dangereuses sur des membres de groupes privilégiés (chemins de contrôle) » (Point de contrôle, niveau 1) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05
- ANSSI, points de contrôle Active Directory, vuln_permissions_dc : « Permissions dangereuses sur les objets contrôleurs de domaine (chemins de contrôle) » (Point de contrôle, niveau 1) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05
- ANSSI, points de contrôle Active Directory, vuln_permissions_gpo_priv : « Permissions dangereuses sur les objets de GPO s'appliquant aux membres des groupes privilégiés (chemins de contrôle) » (Point de contrôle, niveau 1) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05
- ANSSI, points de contrôle Active Directory, vuln_permissions_gpo_container_priv : « Permissions dangereuses sur des conteneurs d'objets privilégiés (chemins de contrôle) » (Point de contrôle, niveau 2) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1222.001, T1098.

## Détection

Fonction `Test-ADSFAclControlPath`, sur les collections du snapshot : permissions, groups, users, computers.

## Remédiation

Couper le chemin au premier droit : retirer l'ACE, rendre la propriété aux Domain Admins, ou sortir l'identité du groupe. Si la délégation est voulue, la confier à un compte d'administration du Tier 0.

Risques : Une délégation retirée peut casser une tâche d'exploitation (création de comptes, réinitialisation de mots de passe, déploiement).

Prérequis d'observation : Identifier l'usage de chaque délégation avec l'équipe qui la détient ; vérifier dans les journaux de sécurité (événements 4662, 5136) qu'elle n'est pas utilisée par un traitement automatique.
