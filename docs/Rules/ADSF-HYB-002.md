# ADSF-HYB-002 : Droits de réplication des comptes de synchronisation Entra

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| HYB | Medium | 5 | 1.0 | Directory | oui |

Les comptes de synchronisation (MSOL_ d'Entra Connect, provAgentgMSA d'Entra Cloud Sync) détiennent les droits de réplication des secrets, nécessaires à la synchronisation des hachages de mots de passe. Ces droits sont légitimes mais font de ces comptes des secrets Tier 0 : le constat sert à les porter en dérogation et à vérifier que leurs permissions ont été restreintes (Set-ADSyncRestrictedPermissions, Set-AADCloudSyncRestrictedPermissions).

## Références

- ANSSI, points de contrôle Active Directory, vuln_permissions_naming_context : « Permissions dangereuses sur la racine des naming contexts (chemins de contrôle) » (Point de contrôle, niveau 1) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05
- Microsoft Learn, how-to-connect-configure-ad-ds-connector-account : « Microsoft Entra Connect: Configure AD DS Connector Account Permissions (cité par le point de contrôle ANSSI) » (Avis éditeur) : https://docs.microsoft.com/en-us/azure/active-directory/hybrid/how-to-connect-configure-ad-ds-connector-account, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1003.006.

## Détection

Fonction `Test-ADSFHybSyncReplication`, sur les collections du snapshot : permissions, tier0hints, users, serviceaccounts.

## Remédiation

Restreindre les permissions du compte (Set-ADSyncRestrictedPermissions ou Set-AADCloudSyncRestrictedPermissions), puis porter le constat en dérogation.

Risques : La restriction des permissions retire l'héritage sur le compte : la vérifier sur un compte de test.

Prérequis d'observation : Aucune : constat de configuration.
