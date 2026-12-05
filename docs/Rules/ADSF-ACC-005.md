# ADSF-ACC-005 : Préauthentification Kerberos désactivée

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| ACC | High | 15 | 1.0 | Directory | oui |

Des comptes activés portent DONT_REQ_PREAUTH : n'importe qui peut demander une réponse chiffrée avec leur mot de passe et la casser hors ligne (AS-REP Roasting).

## Références

- ANSSI, points de contrôle Active Directory, vuln_kerberos_properties_preauth : « Comptes sans préauthentification Kerberos » (Point de contrôle, niveau 2) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1558.004.

## Détection

Fonction `Test-ADSFAccNoPreauth`, sur les collections du snapshot : users.

## Remédiation

Retirer l'indicateur « ne pas demander la préauthentification Kerberos ».

Risques : Un client Kerberos ancien qui ne gère pas la préauthentification ne peut plus s'authentifier.

Prérequis d'observation : Vérifier l'usage du compte (client non Windows, appliance).
