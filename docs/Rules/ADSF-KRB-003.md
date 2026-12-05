# ADSF-KRB-003 : Délégation contrainte vers un service d'un DC

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| KRB | High | 15 | 1.0 | Directory | oui |

Des comptes peuvent déléguer vers un service d'un DC (msDS-AllowedToDelegateTo), avec ou sans transition de protocole : le compte peut obtenir un accès au DC au nom de n'importe quel utilisateur.

## Références

- ANSSI, points de contrôle Active Directory, vuln_delegation_a2d2 : « Délégation d'authentification contrainte vers un service privilégié » (Point de contrôle, niveau 1) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05
- ANSSI, points de contrôle Active Directory, vuln_delegation_t2a4d : « Délégation d'authentification contrainte avec transition de protocole vers un service privilégié » (Point de contrôle, niveau 1) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1558.

## Détection

Fonction `Test-ADSFKrbConstrainedDelegationToDc`, sur les collections du snapshot : users, computers, serviceaccounts, topology.

## Remédiation

Retirer les services des DC de msDS-AllowedToDelegateTo ; si le besoin est réel, classer le compte au Tier 0.

Risques : L'application qui déléguait vers le DC cesse de fonctionner.

Prérequis d'observation : Identifier l'application et le besoin avec son propriétaire.
