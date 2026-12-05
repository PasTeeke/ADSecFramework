# ADSF-ACC-010 : Comptes privilégiés dont le mot de passe n'expire jamais

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| ACC | High | 15 | 1.0 | Directory | oui |

Des comptes privilégiés activés portent DONT_EXPIRE_PASSWORD.

## Références

- ANSSI, points de contrôle Active Directory, vuln_dont_expire_priv : « Comptes privilégiés dont le mot de passe n'expire jamais » (Point de contrôle, niveau 1) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1078.002.

## Détection

Fonction `Test-ADSFAccPrivPasswordNoExpiry`, sur les collections du snapshot : groups, users.

## Remédiation

Retirer l'indicateur et imposer la rotation du mot de passe des comptes d'administration.

Risques : Le mot de passe expire à l'échéance de la politique : un service qui utilise le compte s'arrête.

Prérequis d'observation : Vérifier qu'aucun service n'utilise un compte d'administration.
