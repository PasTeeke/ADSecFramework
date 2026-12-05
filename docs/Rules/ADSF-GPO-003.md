# ADSF-GPO-003 : GPO vides

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| GPO | Info | 0 | 1.0 | Directory | oui |

Des GPO n'ont aucune extension côté ordinateur ni côté utilisateur, et leurs versions sont à 0.

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

## Détection

Fonction `Test-ADSFGpoEmpty`, sur les collections du snapshot : gpos.

## Remédiation

Supprimer les GPO vides après vérification.

Risques : Aucun : la GPO ne porte aucun paramètre.

Prérequis d'observation : Aucune : constat de configuration.
