# ADSF-PRIV-010 : Boucles d'imbrication de groupes

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| PRIV | Low | 1 | 1.0 | Directory | oui |

Des groupes sont membres d'eux-mêmes par imbrication (A dans B, B dans A). Ces boucles rendent le calcul des droits effectifs difficile et masquent des chemins d'accès.

## Références

- ANSSI, points de contrôle Active Directory, vuln_group_loop : « Présences de boucles d'imbrication de groupes » (Point de contrôle, niveau 4) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

## Détection

Fonction `Test-ADSFPrivGroupLoop`, sur les collections du snapshot : groups.

## Remédiation

Retirer l'appartenance qui ferme la boucle, après analyse des droits donnés par chaque groupe.

Risques : Des membres perdent les droits qu'ils tenaient de la boucle.

Prérequis d'observation : Aucune : constat de configuration.
