# ADSF-TIER-001 : Compte d'administration du Tier 0 hors de l'OU du Tier 0

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| TIER | High | 15 | 1.0 | Directory | oui |

Des comptes d'administration du Tier 0 ne sont pas rangés dans l'OU réservée au Tier 0 : ils échappent à ses permissions et à ses GPO de restriction. Règle du modèle de tiering : Non applicable tant qu'aucun modèle de tiering n'est déclaré pour le client (lot 5).

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

Techniques MITRE ATT&CK : T1078.002.

## Détection

Fonction `Test-ADSFTierAdminOutsideOu`, sur les collections du snapshot : groups, users, ous.

## Remédiation

Déplacer les comptes dans l'OU du Tier 0 prévue par le modèle de tiering.

Risques : Les GPO de l'OU du Tier 0 s'appliquent aux comptes déplacés (restrictions d'ouverture de session).

Prérequis d'observation : Vérifier que les comptes déplacés n'ouvrent pas de session sur des actifs d'un autre tier.
