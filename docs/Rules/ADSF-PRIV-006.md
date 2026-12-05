# ADSF-PRIV-006 : Comptes privilégiés hors Protected Users

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| PRIV | Medium | 5 | 1.0 | Directory | oui |

Des comptes utilisateurs privilégiés ne sont pas membres du groupe Protected Users (RID 525). Ce groupe interdit NTLM, la délégation, DES et RC4 pour ses membres et limite la durée des tickets.

## Références

- ANSSI, points de contrôle Active Directory, vuln_protected_users : « Comptes privilégiés non membres du groupe Protected Users » (Point de contrôle, niveau 3) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1550.003.

## Détection

Fonction `Test-ADSFPrivProtectedUserGroup`, sur les collections du snapshot : groups, users.

## Remédiation

Ajouter les comptes d'administration du Tier 0 à Protected Users, jamais les comptes de service ni les gMSA.

Risques : Un compte membre ne peut plus utiliser NTLM, RC4 ni la délégation : une application ancienne peut refuser la connexion.

Prérequis d'observation : Journaux NTLM et Kerberos (RC4) des comptes visés sans authentification bloquante sur la période d'observation.
