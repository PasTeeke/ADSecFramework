# ADSF-KRB-002 : Délégation non contrainte hors DC

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| KRB | High | 15 | 1.0 | Directory | oui |

Des comptes utilisateurs ou ordinateurs, autres que les DC, portent TRUSTED_FOR_DELEGATION : un attaquant qui contrôle la machine récupère les TGT des comptes qui s'y connectent.

## Références

- ANSSI, points de contrôle Active Directory, vuln_delegation_t4d : « Délégation d'authentification non contrainte » (Point de contrôle, niveau 1) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1558.

## Détection

Fonction `Test-ADSFKrbUnconstrainedDelegation`, sur les collections du snapshot : users, computers.

## Remédiation

Remplacer la délégation non contrainte par une délégation contrainte vers les seuls services nécessaires.

Risques : L'application qui délègue l'identité des utilisateurs cesse de fonctionner si la liste des services est incomplète.

Prérequis d'observation : Recenser les services réellement appelés par l'application (journaux Kerberos 4769 sur la période d'observation).
