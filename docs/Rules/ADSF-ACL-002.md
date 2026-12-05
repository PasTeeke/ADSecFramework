# ADSF-ACL-002 : Droits de réplication des secrets (DCSync) hors Tier 0

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| ACL | Critical | 40 | 1.0 | Directory | oui |

Une identité hors Tier 0 détient sur la racine du domaine les deux droits DS-Replication-Get-Changes et DS-Replication-Get-Changes-All, directement ou par ses groupes : elle peut obtenir le condensat de tous les mots de passe, krbtgt compris. Les comptes de synchronisation Entra (MSOL_, provAgentgMSA) relèvent de la règle ADSF-HYB-002.

## Références

- ANSSI, points de contrôle Active Directory, vuln_permissions_naming_context : « Permissions dangereuses sur la racine des naming contexts (chemins de contrôle) » (Point de contrôle, niveau 1) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1003.006.

## Détection

Fonction `Test-ADSFAclReplicationRight`, sur les collections du snapshot : permissions, groups, users, computers.

## Remédiation

Retirer les droits de réplication de ces identités sur la racine du domaine.

Risques : Un outil qui réplique l'annuaire (synchronisation d'annuaire tiers, audit de mots de passe) cesse de fonctionner.

Prérequis d'observation : Identifier l'outil qui utilise ces droits ; journaux de sécurité des DC (événement 4662 avec les GUID de réplication) sur la période d'observation.
