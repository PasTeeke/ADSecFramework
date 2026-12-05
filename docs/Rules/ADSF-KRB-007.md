# ADSF-KRB-007 : Comptes privilégiés avec SPN

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| KRB | Critical | 40 | 1.0 | Directory | oui |

Des comptes utilisateurs privilégiés portent un SPN : leur mot de passe peut être attaqué hors ligne par tout utilisateur authentifié.

## Références

- ANSSI, points de contrôle Active Directory, vuln_spn_priv : « Comptes privilégiés avec SPN » (Point de contrôle, niveau 1) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1558.003.

## Détection

Fonction `Test-ADSFKrbPrivilegedSpn`, sur les collections du snapshot : groups, users.

## Remédiation

Retirer le SPN du compte privilégié, ou retirer le compte des groupes d'administration et le remplacer par un gMSA.

Risques : Le service qui utilise le SPN cesse de fonctionner.

Prérequis d'observation : Recenser le service rattaché au SPN.
