# ADSF-DC-005 : Comportement de connexion du compte DSRM

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| DC | Medium | 5 | 1.0 | Host | oui |

La valeur DsrmAdminLogonBehavior des DC permet d'ouvrir une session réseau avec le compte DSRM alors que l'annuaire fonctionne.

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

## Détection

Niveau hôte : nécessite la collecte sur les DC (profil Privilégié). Non évaluée tant que cette collecte n'existe pas.

## Remédiation

Mettre DsrmAdminLogonBehavior à 0 (valeur par défaut) ou supprimer la valeur.

Risques : Aucun en fonctionnement normal.

Prérequis d'observation : Aucune : constat de configuration.
