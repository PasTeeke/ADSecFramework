# ADSF-PRIV-005 : DnsAdmins non vide

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| PRIV | High | 15 | 1.0 | Directory | oui |

Le groupe DnsAdmins contient des membres. Ses membres peuvent faire charger une DLL par le service DNS des DC, donc prendre le contrôle du domaine.

## Références

Aucune source officielle : règle de bonne pratique propre à ADSF.

Techniques MITRE ATT&CK : T1078.002.

## Détection

Fonction `Test-ADSFPrivDnsAdminGroup`, sur les collections du snapshot : groups, users.

## Remédiation

Vider DnsAdmins ; confier l'administration DNS aux administrateurs du Tier 0.

Risques : Les équipes réseau perdent la gestion des zones DNS.

Prérequis d'observation : Recenser les personnes qui administrent le DNS et prévoir un autre mode de délégation.
