# ADSF-ACC-004 : Chiffrement réversible des mots de passe

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| ACC | High | 15 | 1.0 | Directory | oui |

Des comptes portent ENCRYPTED_TEXT_PWD_ALLOWED, ou la politique par défaut ou une PSO active le chiffrement réversible : le mot de passe est stocké sous une forme récupérable.

## Références

- ANSSI, points de contrôle Active Directory, vuln_reversible_password_priv_uac : « Comptes privilégiés ayant leur mot de passe stocké de manière réversible » (Point de contrôle, niveau 3) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1078.002.

## Détection

Fonction `Test-ADSFAccReversiblePassword`, sur les collections du snapshot : users, passwordpolicies.

## Remédiation

Désactiver le chiffrement réversible (compte et politiques), puis faire changer le mot de passe des comptes concernés.

Risques : Une application qui exige le mot de passe en clair (authentification Digest, CHAP) cesse de fonctionner.

Prérequis d'observation : Identifier les applications qui utilisent l'authentification Digest ou CHAP.
