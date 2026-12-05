# ADSF-TIER-003 : GPO de restriction d'ouverture de session absentes ou non liées

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| TIER | High | 15 | 1.0 | Directory | oui |

Les GPO qui interdisent aux comptes d'un tier d'ouvrir une session sur les actifs d'un autre tier (droits « Interdire l'ouverture de session ») sont absentes ou ne sont pas liées aux OU des actifs. Règle du modèle de tiering : Non applicable tant qu'aucun modèle de tiering n'est déclaré pour le client (lot 5).

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

Techniques MITRE ATT&CK : T1078.002.

## Détection

Fonction `Test-ADSFTierLogonRestriction`, sur les collections du snapshot : gpos, gpolinks, sysvol.

## Remédiation

Créer et lier les GPO de restriction prévues par le modèle de tiering, liens d'abord désactivés, puis activés lot par lot.

Risques : Un administrateur qui ouvrait une session hors de son tier est refusé.

Prérequis d'observation : Journaux d'ouverture de session (événements 4624) des comptes d'administration sur la période d'observation, sans connexion hors tier attendue.
