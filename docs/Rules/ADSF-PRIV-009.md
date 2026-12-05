# ADSF-PRIV-009 : Mot de passe ancien sur un compte privilégié

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| PRIV | Medium | 5 | 1.0 | Directory | oui |

Des comptes privilégiés, dont l'administrateur intégré (RID 500), ont un mot de passe plus ancien que le seuil AdminPasswordMaxAgeDays du profil client. Le point de contrôle ANSSI fixe la limite à 3 ans ; le seuil par défaut d'ADSF est plus strict.

## Références

- ANSSI, points de contrôle Active Directory, vuln_password_change_priv : « Comptes privilégiés dont le mot de passe est inchangé depuis plus de 3 ans » (Point de contrôle, niveau 1) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1110.002.

## Détection

Fonction `Test-ADSFPrivPasswordAge`, sur les collections du snapshot : groups, users.

Paramètres par défaut : AdminPasswordMaxAgeDays = 365.

## Remédiation

Changer le mot de passe des comptes concernés ; pour le RID 500, le conserver sous séquestre.

Risques : Un service ou une tâche planifiée qui utilise le compte cesse de fonctionner jusqu'à la mise à jour du mot de passe.

Prérequis d'observation : Recenser les services et tâches planifiées qui utilisent chaque compte.
