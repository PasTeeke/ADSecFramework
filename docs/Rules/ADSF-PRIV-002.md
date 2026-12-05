# ADSF-PRIV-002 : Enterprise Admins non vide

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| PRIV | High | 15 | 1.0 | Directory | oui |

Le groupe Enterprise Admins (RID 519 de la racine de forêt) contient au moins un membre. Les opérations à l'échelle de la forêt sont rares : le groupe doit rester vide hors de ces opérations.

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

Techniques MITRE ATT&CK : T1078.002.

## Détection

Fonction `Test-ADSFPrivEnterpriseAdminGroup`, sur les collections du snapshot : groups.

## Remédiation

Retirer les membres du groupe Enterprise Admins et ne les y ajouter que pour une opération de forêt identifiée.

Risques : Une opération de forêt (ajout de domaine, site, approbation) échoue tant qu'aucun compte n'est remis dans le groupe.

Prérequis d'observation : Recenser les tâches planifiées et scripts qui utilisent un compte membre du groupe.
