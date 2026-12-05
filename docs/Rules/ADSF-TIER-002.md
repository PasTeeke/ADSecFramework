# ADSF-TIER-002 : Groupe d'un tier imbriqué dans un groupe d'un autre tier

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| TIER | High | 15 | 1.0 | Directory | oui |

Un groupe rattaché à un tier est membre d'un groupe d'un autre tier : ses membres reçoivent des droits hors de leur tier. Règle du modèle de tiering : Non applicable tant qu'aucun modèle de tiering n'est déclaré pour le client (lot 5).

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

Techniques MITRE ATT&CK : T1078.002.

## Détection

Fonction `Test-ADSFTierCrossNesting`, sur les collections du snapshot : groups.

## Remédiation

Retirer l'imbrication et accorder les droits nécessaires par un groupe du bon tier.

Risques : Les membres perdent les droits qu'ils tenaient de l'imbrication.

Prérequis d'observation : Recenser l'usage des droits donnés par l'imbrication.
