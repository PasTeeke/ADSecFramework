# ADSF-ACC-003 : Comptes sans mot de passe obligatoire

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| ACC | Medium | 5 | 1.0 | Directory | oui |

Des comptes activés portent l'indicateur PASSWD_NOTREQD : ils peuvent recevoir un mot de passe vide, quelle que soit la politique.

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

Techniques MITRE ATT&CK : T1078.002.

## Détection

Fonction `Test-ADSFAccPasswordNotRequired`, sur les collections du snapshot : users, computers.

## Remédiation

Retirer l'indicateur PASSWD_NOTREQD, puis vérifier que le compte a un mot de passe conforme.

Risques : Faible : le compte garde son mot de passe actuel tant qu'il n'est pas changé.

Prérequis d'observation : Aucune : constat de configuration.
