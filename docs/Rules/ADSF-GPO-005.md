# ADSF-GPO-005 : Droit de modifier une GPO du domaine ou des DC hors Tier 0

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| GPO | High | 15 | 1.0 | Directory | oui |

Des identités hors Tier 0 peuvent modifier une GPO liée à la racine du domaine ou à l'OU des contrôleurs de domaine (propriétaire, contrôle total, écriture, modification des permissions) : elles peuvent exécuter du code sur les DC ou sur les comptes privilégiés.

## Références

- ANSSI, points de contrôle Active Directory, vuln_permissions_gpo_priv : « Permissions dangereuses sur les objets de GPO s'appliquant aux membres des groupes privilégiés (chemins de contrôle) » (Point de contrôle, niveau 1) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1484.001.

## Détection

Fonction `Test-ADSFGpoWriteNonTier0`, sur les collections du snapshot : acls, gpolinks, gpos, groups.

## Remédiation

Retirer les droits d'écriture de ces identités sur l'objet GPO et sur son dossier SYSVOL ; confier la gestion de ces GPO aux administrateurs du Tier 0.

Risques : L'équipe qui gérait ces GPO perd la main : prévoir une délégation au bon tier.

Prérequis d'observation : Recenser les personnes qui modifient ces GPO.
