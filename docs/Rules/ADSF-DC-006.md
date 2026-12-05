# ADSF-DC-006 : Rôles ou logiciels non nécessaires sur un DC

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| DC | Medium | 5 | 1.0 | Host | oui |

Des rôles ou logiciels sans rapport avec les services d'annuaire sont installés sur un DC et élargissent sa surface d'attaque.

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

## Détection

Niveau hôte : nécessite la collecte sur les DC (profil Privilégié). Non évaluée tant que cette collecte n'existe pas.

## Remédiation

Déplacer ces rôles et logiciels vers des serveurs membres.

Risques : Le service déplacé est interrompu pendant la migration.

Prérequis d'observation : Inventaire des rôles et logiciels de chaque DC.
