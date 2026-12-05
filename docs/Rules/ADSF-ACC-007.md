# ADSF-ACC-007 : Ajout de machines au domaine non limité

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| ACC | Medium | 5 | 1.0 | Directory | oui |

L'attribut ms-DS-MachineAccountQuota du domaine est supérieur à 0 : tout utilisateur authentifié peut créer des comptes ordinateur.

## Références

- ANSSI, points de contrôle Active Directory, vuln_user_accounts_machineaccountquota : « Ajout de machines au domaine non limité » (Point de contrôle, niveau 4) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

## Détection

Fonction `Test-ADSFAccMachineAccountQuota`, sur les collections du snapshot : topology.

## Remédiation

Mettre ms-DS-MachineAccountQuota à 0 et déléguer la jonction au domaine à un groupe dédié sur les OU des postes.

Risques : Les utilisateurs ne peuvent plus joindre eux-mêmes un poste au domaine.

Prérequis d'observation : Recenser les processus de déploiement qui joignent des postes avec un compte non délégué.
