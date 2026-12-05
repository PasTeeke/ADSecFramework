# Catalogue des règles ADSecFramework

Fiches générées par Export-ADSFRuleDocumentation à partir de Rules/Catalog : ne pas les modifier à la main.

## ACC

| Règle | Intitulé | Gravité |
| --- | --- | --- |
| [ADSF-ACC-001](ADSF-ACC-001.md) | Comptes activés inactifs | Low |
| [ADSF-ACC-002](ADSF-ACC-002.md) | Comptes dont le mot de passe n'expire jamais | Low |
| [ADSF-ACC-003](ADSF-ACC-003.md) | Comptes sans mot de passe obligatoire | Medium |
| [ADSF-ACC-004](ADSF-ACC-004.md) | Chiffrement réversible des mots de passe | High |
| [ADSF-ACC-005](ADSF-ACC-005.md) | Préauthentification Kerberos désactivée | High |
| [ADSF-ACC-006](ADSF-ACC-006.md) | Historique de SID renseigné | Medium |
| [ADSF-ACC-007](ADSF-ACC-007.md) | Ajout de machines au domaine non limité | Medium |
| [ADSF-ACC-008](ADSF-ACC-008.md) | Pre-Windows 2000 Compatible Access ouvert à tous | Medium |
| [ADSF-ACC-009](ADSF-ACC-009.md) | Politique de mots de passe par défaut faible | Medium |
| [ADSF-ACC-010](ADSF-ACC-010.md) | Comptes privilégiés dont le mot de passe n'expire jamais | High |
| [ADSF-ACC-011](ADSF-ACC-011.md) | Comptes privilégiés sans préauthentification Kerberos | Critical |
| [ADSF-ACC-012](ADSF-ACC-012.md) | Historique de SID suspect | Critical |

## ACL

| Règle | Intitulé | Gravité |
| --- | --- | --- |
| [ADSF-ACL-001](ADSF-ACL-001.md) | Chemin de contrôle vers le Tier 0 depuis une identité hors Tier 0 | Critical |
| [ADSF-ACL-002](ADSF-ACL-002.md) | Droits de réplication des secrets (DCSync) hors Tier 0 | Critical |
| [ADSF-ACL-003](ADSF-ACL-003.md) | Permissions dangereuses sur AdminSDHolder | Critical |
| [ADSF-ACL-004](ADSF-ACL-004.md) | Propriétaire hors Tier 0 sur un actif Tier 0 | High |
| [ADSF-ACL-006](ADSF-ACL-006.md) | Héritage des GPO bloqué sur une OU qui contient des comptes privilégiés | Medium |

## DC

| Règle | Intitulé | Gravité |
| --- | --- | --- |
| [ADSF-DC-001](ADSF-DC-001.md) | DC sous un système hors support | High |
| [ADSF-DC-002](ADSF-DC-002.md) | DC dont le support se termine bientôt | Low |
| [ADSF-DC-003](ADSF-DC-003.md) | Compte de DC hors de l'OU Domain Controllers | Medium |
| [ADSF-DC-004](ADSF-DC-004.md) | Service Spouleur d'impression actif sur un DC | High |
| [ADSF-DC-005](ADSF-DC-005.md) | Comportement de connexion du compte DSRM | Medium |
| [ADSF-DC-006](ADSF-DC-006.md) | Rôles ou logiciels non nécessaires sur un DC | Medium |

## GPO

| Règle | Intitulé | Gravité |
| --- | --- | --- |
| [ADSF-GPO-001](ADSF-GPO-001.md) | Mot de passe dans les préférences de GPO | Critical |
| [ADSF-GPO-002](ADSF-GPO-002.md) | GPO liées nulle part | Info |
| [ADSF-GPO-003](ADSF-GPO-003.md) | GPO vides | Info |
| [ADSF-GPO-004](ADSF-GPO-004.md) | Incohérence entre annuaire et SYSVOL pour une GPO | Low |
| [ADSF-GPO-005](ADSF-GPO-005.md) | Droit de modifier une GPO du domaine ou des DC hors Tier 0 | High |
| [ADSF-GPO-006](ADSF-GPO-006.md) | Paramètres contradictoires entre GPO liées au même conteneur | Low |

## HYB

| Règle | Intitulé | Gravité |
| --- | --- | --- |
| [ADSF-HYB-001](ADSF-HYB-001.md) | Serveur ou compte de synchronisation Entra exposé hors Tier 0 | Critical |
| [ADSF-HYB-002](ADSF-HYB-002.md) | Droits de réplication des comptes de synchronisation Entra | Medium |
| [ADSF-HYB-003](ADSF-HYB-003.md) | Clé Kerberos du compte AZUREADSSOACC ancienne | Medium |

## KRB

| Règle | Intitulé | Gravité |
| --- | --- | --- |
| [ADSF-KRB-001](ADSF-KRB-001.md) | Mot de passe du compte krbtgt ancien | High |
| [ADSF-KRB-002](ADSF-KRB-002.md) | Délégation non contrainte hors DC | High |
| [ADSF-KRB-003](ADSF-KRB-003.md) | Délégation contrainte vers un service d'un DC | High |
| [ADSF-KRB-004](ADSF-KRB-004.md) | Comptes à SPN sans clés AES | High |
| [ADSF-KRB-005](ADSF-KRB-005.md) | Délégation par ressource sur un DC | Critical |
| [ADSF-KRB-006](ADSF-KRB-006.md) | Comptes utilisateurs avec SPN | Medium |
| [ADSF-KRB-007](ADSF-KRB-007.md) | Comptes privilégiés avec SPN | Critical |
| [ADSF-KRB-008](ADSF-KRB-008.md) | Comptes limités à DES | High |

## PRIV

| Règle | Intitulé | Gravité |
| --- | --- | --- |
| [ADSF-PRIV-001](ADSF-PRIV-001.md) | Schema Admins non vide | High |
| [ADSF-PRIV-002](ADSF-PRIV-002.md) | Enterprise Admins non vide | High |
| [ADSF-PRIV-003](ADSF-PRIV-003.md) | Trop de comptes d'administration du domaine | Medium |
| [ADSF-PRIV-004](ADSF-PRIV-004.md) | Groupes opérateurs non vides | Medium |
| [ADSF-PRIV-005](ADSF-PRIV-005.md) | DnsAdmins non vide | High |
| [ADSF-PRIV-006](ADSF-PRIV-006.md) | Comptes privilégiés hors Protected Users | Medium |
| [ADSF-PRIV-007](ADSF-PRIV-007.md) | Comptes privilégiés délégables | High |
| [ADSF-PRIV-008](ADSF-PRIV-008.md) | adminCount sur un compte qui n'est plus privilégié | Low |
| [ADSF-PRIV-009](ADSF-PRIV-009.md) | Mot de passe ancien sur un compte privilégié | Medium |
| [ADSF-PRIV-010](ADSF-PRIV-010.md) | Boucles d'imbrication de groupes | Low |

## TIER

| Règle | Intitulé | Gravité |
| --- | --- | --- |
| [ADSF-TIER-001](ADSF-TIER-001.md) | Compte d'administration du Tier 0 hors de l'OU du Tier 0 | High |
| [ADSF-TIER-002](ADSF-TIER-002.md) | Groupe d'un tier imbriqué dans un groupe d'un autre tier | High |
| [ADSF-TIER-003](ADSF-TIER-003.md) | GPO de restriction d'ouverture de session absentes ou non liées | High |
| [ADSF-TIER-004](ADSF-TIER-004.md) | Connexions d'un compte Tier 0 sur un actif Tier 1 ou Tier 2 | Critical |
