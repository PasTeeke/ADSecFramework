# ADSF-ACC-009 : Politique de mots de passe par défaut faible

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| ACC | Medium | 5 | 1.0 | Directory | oui |

La politique de mots de passe du domaine impose une longueur minimale inférieure au seuil MinPasswordLength du profil client, ou n'impose pas la complexité.

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

Techniques MITRE ATT&CK : T1110.002.

## Détection

Fonction `Test-ADSFAccDefaultPasswordPolicy`, sur les collections du snapshot : passwordpolicies.

Paramètres par défaut : MinPasswordLength = 12.

## Remédiation

Relever la longueur minimale dans la GPO de domaine, ou appliquer des PSO plus strictes aux populations concernées.

Risques : Les utilisateurs doivent choisir un mot de passe plus long au prochain changement.

Prérequis d'observation : Prévenir les utilisateurs et le support avant l'entrée en vigueur.
