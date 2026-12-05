# ADSF-PRIV-003 : Trop de comptes d'administration du domaine

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| PRIV | Medium | 5 | 1.0 | Directory | oui |

Le nombre de comptes membres effectifs (récursifs ou par groupe principal) de Domain Admins dépasse le seuil MaxDomainAdmins du profil client.

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

Techniques MITRE ATT&CK : T1078.002.

## Détection

Fonction `Test-ADSFPrivDomainAdminCount`, sur les collections du snapshot : groups, users.

Paramètres par défaut : MaxDomainAdmins = 10.

## Remédiation

Réduire les membres de Domain Admins aux seuls comptes d'administration du Tier 0 ; déléguer les autres tâches par des groupes dédiés.

Risques : Un compte retiré perd des droits utilisés par une tâche planifiée ou un service.

Prérequis d'observation : Recenser l'usage de chaque compte (connexions, services, tâches planifiées) avant retrait.
