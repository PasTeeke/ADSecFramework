# ADSF-ACC-008 : Pre-Windows 2000 Compatible Access ouvert à tous

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| ACC | Medium | 5 | 1.0 | Directory | oui |

Le groupe Pre-Windows 2000 Compatible Access (S-1-5-32-554) contient Anonymous (S-1-5-7) ou Everyone (S-1-1-0) : des lectures de l'annuaire sont possibles sans authentification.

## Références

- ANSSI, points de contrôle Active Directory, vuln_compatible_2000_anonymous : « Le groupe "Pre-Windows 2000 Compatible Access" contient "Anonymous" » (Point de contrôle, niveau 2) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1087.002.

## Détection

Fonction `Test-ADSFAccPreWindows2000`, sur les collections du snapshot : groups.

## Remédiation

Retirer Anonymous et Everyone du groupe ; laisser Authenticated Users si des applications anciennes l'exigent.

Risques : Une application ancienne qui lit l'annuaire sans authentification cesse de fonctionner.

Prérequis d'observation : Journaux des connexions LDAP anonymes sur les DC sans application légitime.
