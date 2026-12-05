# ADSF-GPO-002 : GPO liées nulle part

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| GPO | Info | 0 | 1.0 | Directory | oui |

Des GPO ne sont liées à aucun site, domaine ni OU : elles ne s'appliquent pas mais encombrent l'inventaire.

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

## Détection

Fonction `Test-ADSFGpoUnlinked`, sur les collections du snapshot : gpos, gpolinks.

## Remédiation

Sauvegarder puis supprimer les GPO inutiles.

Risques : Une GPO liée dans un autre domaine de la forêt (lien hors du périmètre) serait supprimée à tort.

Prérequis d'observation : Vérifier les liens dans les autres domaines de la forêt.
