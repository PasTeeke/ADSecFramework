# ADSF-HYB-003 : Clé Kerberos du compte AZUREADSSOACC ancienne

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| HYB | Medium | 5 | 1.0 | Directory | oui |

Le mot de passe du compte ordinateur AZUREADSSOACC, qui porte la clé de déchiffrement Kerberos du SSO transparent Entra ID, n'a pas changé depuis plus de SsoKeyMaxAgeDays jours. Microsoft recommande de renouveler cette clé au moins tous les 30 jours (Update-AzureADSSOForest).

## Références

- Microsoft Learn, how-to-connect-sso-faq : « Microsoft Entra seamless single sign-on: Frequently asked questions » (Avis éditeur) : https://learn.microsoft.com/en-us/entra/identity/hybrid/connect/how-to-connect-sso-faq, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1558.

## Détection

Fonction `Test-ADSFHybSsoKeyAge`, sur les collections du snapshot : tier0hints.

Paramètres par défaut : SsoKeyMaxAgeDays = 30.

## Remédiation

Renouveler la clé avec Update-AzureADSSOForest, depuis le serveur Entra Connect, et planifier ce renouvellement.

Risques : Les tickets Kerberos émis avec l'ancienne clé restent valides jusqu'à leur expiration ; aucune coupure attendue.

Prérequis d'observation : Aucune : constat de configuration.
