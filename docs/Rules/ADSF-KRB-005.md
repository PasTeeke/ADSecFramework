# ADSF-KRB-005 : Délégation par ressource sur un DC

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| KRB | Critical | 40 | 1.0 | Directory | non |

Un compte ordinateur de DC porte msDS-AllowedToActOnBehalfOfOtherIdentity : les comptes listés peuvent obtenir un accès au DC au nom de n'importe quel utilisateur.

## Références

- ANSSI, points de contrôle Active Directory, vuln_delegation_sourcedeleg : « Délégation contrainte basée sur la ressource vers des services privilégiés » (Point de contrôle, niveau 1) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1558.

## Détection

Fonction `Test-ADSFKrbRbcdOnDc`, sur les collections du snapshot : computers.

## Remédiation

Vider msDS-AllowedToActOnBehalfOfOtherIdentity sur les DC et enquêter sur l'origine de la valeur.

Risques : Faible : aucun usage légitime connu sur un DC.

Prérequis d'observation : Aucun : à traiter sans attendre.
