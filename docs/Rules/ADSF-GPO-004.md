# ADSF-GPO-004 : Incohérence entre annuaire et SYSVOL pour une GPO

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| GPO | Low | 1 | 1.0 | Directory | oui |

Des GPO ont des versions différentes dans l'annuaire et dans SYSVOL (GPT.INI), un dossier SYSVOL absent, ou un dossier SYSVOL sans objet dans l'annuaire.

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

## Détection

Fonction `Test-ADSFGpoSysvolMismatch`, sur les collections du snapshot : gpos, sysvol.

## Remédiation

Vérifier la réplication SYSVOL (DFSR), puis supprimer les dossiers orphelins et réenregistrer les GPO incohérentes.

Risques : La suppression d'un dossier orphelin est définitive : le sauvegarder avant.

Prérequis d'observation : État de la réplication DFSR entre les DC.
