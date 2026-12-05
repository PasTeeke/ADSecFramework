# ADSF-DC-004 : Service Spouleur d'impression actif sur un DC

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| DC | High | 15 | 1.0 | Host | oui |

Le service Spouleur d'impression est démarré sur un DC : il expose des appels distants utilisés pour forcer l'authentification du DC.

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

## Détection

Niveau hôte : nécessite la collecte sur les DC (profil Privilégié). Non évaluée tant que cette collecte n'existe pas.

## Remédiation

Arrêter et désactiver le service Spouleur sur les DC.

Risques : Les imprimantes publiées dans l'annuaire par le DC ne sont plus élaguées.

Prérequis d'observation : Vérifier qu'aucune file d'impression n'est hébergée sur le DC.
