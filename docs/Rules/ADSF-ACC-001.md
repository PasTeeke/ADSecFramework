# ADSF-ACC-001 : Comptes activés inactifs

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| ACC | Low | 1 | 1.0 | Directory | oui |

Des comptes utilisateurs ou ordinateurs activés n'ont pas ouvert de session depuis plus de InactiveDays jours (lastLogonTimestamp, répliqué avec un retard possible de 14 jours), ou n'en ont jamais ouvert depuis leur création.

## Références

- ANSSI, points de contrôle Active Directory, vuln_user_accounts_dormant : « Nombre important de comptes actifs inutilisés » (Point de contrôle, niveau 1) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1078.002.

## Détection

Fonction `Test-ADSFAccInactive`, sur les collections du snapshot : users, computers.

Paramètres par défaut : InactiveDays = 90.

## Remédiation

Désactiver les comptes inactifs, les déplacer dans une OU dédiée, puis les supprimer après le délai convenu.

Risques : Un compte utilisé rarement (compte de secours, service saisonnier) est désactivé.

Prérequis d'observation : Confirmer avec les propriétaires des comptes ; tenir compte du retard de réplication de lastLogonTimestamp.
