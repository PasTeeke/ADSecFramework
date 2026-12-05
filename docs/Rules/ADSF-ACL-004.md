# ADSF-ACL-004 : Propriétaire hors Tier 0 sur un actif Tier 0

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| ACL | High | 15 | 1.0 | Directory | oui |

Le propriétaire d'un actif Tier 0 (groupe ou compte d'administration, contrôleur de domaine, GPO des DC, serveur Tier 0) est une identité hors Tier 0. Le propriétaire peut toujours modifier les permissions de l'objet, donc en prendre le contrôle.

## Références

- ANSSI, points de contrôle Active Directory, vuln_owner : « Objets ayant un propriétaire inadapté » (Point de contrôle, niveau 3) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1222.001.

## Détection

Fonction `Test-ADSFAclTier0Owner`, sur les collections du snapshot : permissions, groups, users, computers.

## Remédiation

Donner la propriété de l'objet au groupe Domain Admins.

Risques : Aucun effet fonctionnel attendu ; un outil qui comptait sur la propriété pour gérer l'objet perd ce droit.

Prérequis d'observation : Aucune : constat de configuration.
