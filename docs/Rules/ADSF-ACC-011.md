# ADSF-ACC-011 : Comptes privilégiés sans préauthentification Kerberos

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| ACC | Critical | 40 | 1.0 | Directory | oui |

Des comptes privilégiés activés portent DONT_REQ_PREAUTH : leur mot de passe peut être attaqué hors ligne sans authentification préalable.

## Références

- ANSSI, points de contrôle Active Directory, vuln_kerberos_properties_preauth_priv : « Comptes privilégiés sans préauthentification Kerberos » (Point de contrôle, niveau 1) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1558.004.

## Détection

Fonction `Test-ADSFAccPrivNoPreauth`, sur les collections du snapshot : groups, users.

## Remédiation

Retirer l'indicateur, puis changer le mot de passe du compte.

Risques : Un client Kerberos ancien ne peut plus s'authentifier avec ce compte.

Prérequis d'observation : Aucune : constat de configuration.
