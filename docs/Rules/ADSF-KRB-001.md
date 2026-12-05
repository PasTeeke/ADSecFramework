# ADSF-KRB-001 : Mot de passe du compte krbtgt ancien

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| KRB | High | 15 | 1.0 | Directory | non |

Le mot de passe du compte krbtgt est plus ancien que le seuil KrbtgtPasswordMaxAgeDays du profil client. Le point de contrôle ANSSI fixe la limite à un an ; le seuil par défaut d'ADSF est plus strict.

## Références

- ANSSI, points de contrôle Active Directory, vuln_krbtgt : « Mot de passe du compte krbtgt inchangé depuis plus d'un an » (Point de contrôle, niveau 2) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1558.001.

## Détection

Fonction `Test-ADSFKrbKrbtgtPasswordAge`, sur les collections du snapshot : users.

Paramètres par défaut : KrbtgtPasswordMaxAgeDays = 180.

## Remédiation

Changer deux fois le mot de passe du compte krbtgt, en laissant la réplication et la durée de vie des tickets s'écouler entre les deux changements.

Risques : Opération irréversible : un changement trop rapide invalide les tickets en cours et provoque des échecs d'authentification.

Prérequis d'observation : Réplication saine entre tous les DC (repadmin) et sauvegarde récente de l'AD.
