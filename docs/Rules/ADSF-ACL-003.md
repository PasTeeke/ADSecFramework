# ADSF-ACL-003 : Permissions dangereuses sur AdminSDHolder

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| ACL | Critical | 40 | 1.0 | Directory | oui |

Une identité hors Tier 0 détient un droit dangereux (contrôle total, écriture, modification des permissions, prise de propriété, écriture d'attribut sensible) sur l'objet AdminSDHolder. Le processus SDProp recopie ces permissions toutes les heures sur tous les comptes et groupes protégés.

## Références

- ANSSI, points de contrôle Active Directory, vuln_permissions_adminsdholder : « Permissions dangereuses sur l'objet adminSDHolder » (Point de contrôle, niveau 1) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1098, T1222.001.

## Détection

Fonction `Test-ADSFAclAdminSdHolder`, sur les collections du snapshot : permissions, groups, users, computers.

## Remédiation

Retirer l'ACE de l'objet CN=AdminSDHolder,CN=System et laisser SDProp rétablir les comptes protégés.

Risques : Une délégation posée volontairement sur les comptes protégés (outil de gestion des comptes) disparaît.

Prérequis d'observation : Rechercher l'outil ou la procédure qui a posé l'ACE ; date de modification de l'objet (événement 5136).
