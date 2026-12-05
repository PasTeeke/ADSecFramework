# ADSF-ACC-012 : Historique de SID suspect

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| ACC | Critical | 40 | 1.0 | Directory | non |

Des comptes ou groupes portent dans sIDHistory un SID du domaine lui-même ou un SID bien connu d'administration (RID inférieur à 1000, groupes intégrés) : signe d'une injection de SID.

## Références

- ANSSI, points de contrôle Active Directory, vuln_sidhistory_dangerous : « Comptes ou groupes ayant un historique de SID d'apparence non conforme » (Point de contrôle, niveau 2) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1134.005.

## Détection

Fonction `Test-ADSFAccSidHistoryDangerous`, sur les collections du snapshot : users, computers, groups.

## Remédiation

Traiter comme un incident : vider sIDHistory, enquêter sur l'origine, changer les secrets du domaine si l'injection est avérée.

Risques : Faible : un historique légitime ne porte pas ces SID.

Prérequis d'observation : Aucun : à traiter sans attendre.
