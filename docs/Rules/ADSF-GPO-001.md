# ADSF-GPO-001 : Mot de passe dans les préférences de GPO

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| GPO | Critical | 40 | 1.0 | Directory | non |

Des fichiers de préférences de GPO dans SYSVOL contiennent un attribut cpassword. La clé de chiffrement est publique : tout utilisateur authentifié peut lire le mot de passe. Le correctif MS14-025 empêche d'en créer de nouveaux mais ne supprime pas les anciens.

## Références

- Microsoft, bulletin de sécurité, MS14-025 (KB2962486) : « Vulnerability in Group Policy Preferences Could Allow Elevation of Privilege » (Avis éditeur) : https://learn.microsoft.com/en-us/security-updates/securitybulletins/2014/ms14-025, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1552.006.

## Détection

Fonction `Test-ADSFGpoCpassword`, sur les collections du snapshot : sysvol.

## Remédiation

Supprimer les préférences qui contiennent un mot de passe, puis changer le mot de passe des comptes concernés : il doit être considéré comme connu.

Risques : Le paramètre porté par la préférence (compte local, tâche planifiée, lecteur) n'est plus appliqué.

Prérequis d'observation : Aucun : à traiter sans attendre.
