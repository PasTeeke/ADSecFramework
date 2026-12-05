# ADSF-PRIV-004 : Groupes opérateurs non vides

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| PRIV | Medium | 5 | 1.0 | Directory | oui |

Les groupes Account Operators, Server Operators, Print Operators ou Backup Operators contiennent des comptes. Ces groupes donnent des droits sur les DC ou sur les comptes, et doivent rester vides.

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

Techniques MITRE ATT&CK : T1078.002.

## Détection

Fonction `Test-ADSFPrivOperatorGroup`, sur les collections du snapshot : groups, users.

## Remédiation

Vider les groupes opérateurs et remplacer leur usage par des délégations ciblées.

Risques : Une sauvegarde ou une tâche d'exploitation qui repose sur ces groupes échoue.

Prérequis d'observation : Identifier les logiciels de sauvegarde et scripts qui utilisent ces comptes.
