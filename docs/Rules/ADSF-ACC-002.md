# ADSF-ACC-002 : Comptes dont le mot de passe n'expire jamais

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| ACC | Low | 1 | 1.0 | Directory | oui |

Des comptes utilisateurs activés portent l'indicateur DONT_EXPIRE_PASSWORD.

## Références

- ANSSI, points de contrôle Active Directory, vuln_dont_expire : « Comptes dont le mot de passe n'expire jamais » (Point de contrôle, niveau 2) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1078.002.

## Détection

Fonction `Test-ADSFAccPasswordNoExpiry`, sur les collections du snapshot : users.

## Remédiation

Retirer l'indicateur ; pour les comptes de service, passer à des gMSA.

Risques : Le mot de passe expire à la prochaine échéance de la politique : un service qui l'utilise s'arrête.

Prérequis d'observation : Recenser les comptes de service concernés et prévoir la rotation de leur mot de passe.
