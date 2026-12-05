# ADSF-GPO-006 : Paramètres contradictoires entre GPO liées au même conteneur

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| GPO | Low | 1 | 1.0 | Directory | oui |

Des GPO liées (liens activés) au même conteneur définissent la même clé de GptTmpl.inf avec des valeurs différentes : seul l'ordre des liens décide de la valeur appliquée.

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

## Détection

Fonction `Test-ADSFGpoConflict`, sur les collections du snapshot : sysvol, gpolinks.

## Remédiation

Regrouper le paramètre dans une seule GPO et le retirer des autres.

Risques : La valeur effective change si la GPO conservée n'est pas celle qui gagnait.

Prérequis d'observation : Relever la valeur effective (gpresult) sur un poste de chaque population.
