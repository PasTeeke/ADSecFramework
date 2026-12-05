# ADSF-ACC-006 : Historique de SID renseigné

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| ACC | Medium | 5 | 1.0 | Directory | oui |

Des comptes ou groupes ont un attribut sIDHistory renseigné, reste d'une migration : le SID ancien donne les droits du compte d'origine.

## Références

- ANSSI, points de contrôle Active Directory, vuln_sidhistory_present : « Comptes ou groupes ayant un historique de SID » (Point de contrôle, niveau 3) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1134.005.

## Détection

Fonction `Test-ADSFAccSidHistory`, sur les collections du snapshot : users, computers, groups.

## Remédiation

Vider sIDHistory une fois la migration terminée et les ACL des ressources traduites.

Risques : Un accès à une ressource encore protégée par l'ancien SID est perdu.

Prérequis d'observation : Vérifier que les ressources ont été réattribuées au nouveau SID (traduction des ACL).
