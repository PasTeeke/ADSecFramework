# ADSF-DC-003 : Compte de DC hors de l'OU Domain Controllers

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| DC | Medium | 5 | 1.0 | Directory | oui |

Des comptes ordinateurs de DC ne sont pas dans l'OU des contrôleurs de domaine : ils ne reçoivent pas les GPO des DC et peuvent hériter de délégations d'une autre OU.

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

## Détection

Fonction `Test-ADSFDcOutsideOu`, sur les collections du snapshot : computers, topology.

## Remédiation

Déplacer le compte du DC dans l'OU Domain Controllers.

Risques : Le DC reçoit les GPO des DC et perd celles de son OU actuelle.

Prérequis d'observation : Comparer les GPO appliquées dans les deux OU.
