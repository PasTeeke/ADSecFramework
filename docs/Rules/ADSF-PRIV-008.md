# ADSF-PRIV-008 : adminCount sur un compte qui n'est plus privilégié

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| PRIV | Low | 1 | 1.0 | Directory | oui |

Des comptes portent adminCount=1 sans être membres effectifs d'un groupe d'administration. Ils gardent les ACL d'AdminSDHolder, ce qui masque l'historique et gêne la délégation.

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

Techniques MITRE ATT&CK : T1078.002.

## Détection

Fonction `Test-ADSFPrivAdminCountOrphan`, sur les collections du snapshot : groups, users.

## Remédiation

Remettre adminCount à 0 et réactiver l'héritage des permissions sur ces comptes.

Risques : Le compte reprend les permissions héritées de son OU : une délégation trop large sur l'OU s'applique alors à lui.

Prérequis d'observation : Vérifier les délégations de l'OU parente avant de réactiver l'héritage.
