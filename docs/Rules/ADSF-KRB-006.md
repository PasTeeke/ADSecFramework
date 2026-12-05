# ADSF-KRB-006 : Comptes utilisateurs avec SPN

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| KRB | Medium | 5 | 1.0 | Directory | oui |

Des comptes utilisateurs activés portent un SPN : n'importe quel utilisateur authentifié peut demander un ticket de service et casser le mot de passe hors ligne (Kerberoasting).

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

Techniques MITRE ATT&CK : T1558.003.

## Détection

Fonction `Test-ADSFKrbUserSpn`, sur les collections du snapshot : users.

## Remédiation

Remplacer ces comptes par des gMSA, ou leur donner un mot de passe long et aléatoire changé régulièrement.

Risques : La migration vers un gMSA demande l'arrêt et la reconfiguration du service.

Prérequis d'observation : Recenser les services qui utilisent chaque compte.
