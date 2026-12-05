# ADSF-HYB-001 : Serveur ou compte de synchronisation Entra exposé hors Tier 0

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| HYB | Critical | 40 | 1.0 | Directory | oui |

Le serveur Entra Connect (nom lu dans la description du compte MSOL_) et les comptes de synchronisation détiennent les droits de réplication des secrets : ce sont des actifs Tier 0. Une identité hors Tier 0 a un chemin de contrôle vers eux. Le chemin est donné étape par étape.

## Références

- ANSSI, points de contrôle Active Directory, vuln_permissions_naming_context : « Permissions dangereuses sur la racine des naming contexts (chemins de contrôle) » (Point de contrôle, niveau 1) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1556.007.

## Détection

Fonction `Test-ADSFHybSyncServerExposure`, sur les collections du snapshot : permissions, groups, users, computers, tier0hints.

## Remédiation

Couper le chemin au premier droit, et administrer le serveur Entra Connect comme un contrôleur de domaine (OU, GPO et comptes du Tier 0).

Risques : Les équipes qui administraient le serveur de synchronisation perdent leur accès.

Prérequis d'observation : Recenser les comptes qui administrent le serveur Entra Connect et ses tâches planifiées.
