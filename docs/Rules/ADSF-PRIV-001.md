# ADSF-PRIV-001 : Schema Admins non vide

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| PRIV | High | 15 | 1.0 | Directory | oui |

Le groupe Schema Admins (RID 518 de la racine de forêt) contient au moins un membre. Ce groupe ne sert qu'aux extensions de schéma ; il doit rester vide en dehors de ces opérations.

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

Techniques MITRE ATT&CK : T1078.002.

## Détection

Fonction `Test-ADSFPrivSchemaAdminGroup`, sur les collections du snapshot : groups.

## Remédiation

Retirer les membres du groupe Schema Admins ; les y remettre le temps d'une extension de schéma, puis les retirer.

Risques : Une extension de schéma prévue (Exchange, Windows LAPS) échoue tant qu'aucun compte n'est remis dans le groupe.

Prérequis d'observation : Vérifier avec l'équipe d'exploitation qu'aucune extension de schéma n'est en cours.
