# ADSF-ACL-006 : Héritage des GPO bloqué sur une OU qui contient des comptes privilégiés

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| ACL | Medium | 5 | 1.0 | Directory | oui |

Une OU dont l'héritage des GPO est bloqué contient, directement ou dans ses sous-OU, des comptes privilégiés. Les GPO de sécurité liées plus haut (racine du domaine) ne s'y appliquent pas, sauf si elles sont appliquées de force (Enforced).

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

Techniques MITRE ATT&CK : T1484.001.

## Détection

Fonction `Test-ADSFAclBlockedInheritance`, sur les collections du snapshot : ous, groups, users.

## Remédiation

Rétablir l'héritage sur l'OU, ou appliquer de force (Enforced) les GPO de sécurité nécessaires.

Risques : Des GPO jusque-là bloquées s'appliquent aux objets de l'OU et peuvent changer leur configuration.

Prérequis d'observation : Lister les GPO qui s'appliqueraient (gpresult ou modélisation de stratégie de groupe) avant de rétablir l'héritage.
