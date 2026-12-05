# ADSF-TIER-004 : Connexions d'un compte Tier 0 sur un actif Tier 1 ou Tier 2

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| TIER | Critical | 40 | 1.0 | Host | oui |

Un compte d'administration du Tier 0 a ouvert une session sur un serveur ou un poste d'un tier inférieur : ses secrets sont exposés sur cet actif. Règle de niveau hôte : Non évaluée jusqu'à la collecte des journaux (lot 3b).

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

Techniques MITRE ATT&CK : T1078.002, T1003.

## Détection

Niveau hôte : nécessite la collecte sur les DC (profil Privilégié). Non évaluée tant que cette collecte n'existe pas.

## Remédiation

Interdire l'ouverture de session des comptes Tier 0 sur les actifs Tier 1 et Tier 2 (GPO de restriction) et utiliser des postes d'administration dédiés.

Risques : Les procédures d'administration qui reposaient sur ces connexions doivent passer par un compte du bon tier.

Prérequis d'observation : Journaux d'ouverture de session (4624) des comptes Tier 0 sur la période d'observation.
