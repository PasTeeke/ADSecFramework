# ADSF-PRIV-007 : Comptes privilégiés délégables

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| PRIV | High | 15 | 1.0 | Directory | oui |

Des comptes utilisateurs privilégiés n'ont pas l'indicateur « le compte est sensible et ne peut pas être délégué » (NOT_DELEGATED) : un service en délégation peut usurper leur identité.

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

Techniques MITRE ATT&CK : T1558.

## Détection

Fonction `Test-ADSFPrivDelegable`, sur les collections du snapshot : groups, users.

## Remédiation

Cocher « le compte est sensible et ne peut pas être délégué » sur tous les comptes d'administration.

Risques : Une application qui délègue l'identité d'un administrateur cesse de fonctionner pour ce compte.

Prérequis d'observation : Vérifier qu'aucun service en délégation n'est utilisé avec un compte d'administration.
