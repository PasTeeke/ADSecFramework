# ADSF-KRB-008 : Comptes limités à DES

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| KRB | High | 15 | 1.0 | Directory | oui |

Des comptes activés portent USE_DES_KEY_ONLY, ou n'annoncent que des types de chiffrement DES dans msDS-SupportedEncryptionTypes.

## Références

- ANSSI, points de contrôle Active Directory, vuln_kerberos_properties_deskey : « Comptes utilisateurs avec un chiffrement Kerberos faible » (Point de contrôle, niveau 2) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1558.

## Détection

Fonction `Test-ADSFKrbDesOnly`, sur les collections du snapshot : users, computers.

## Remédiation

Retirer USE_DES_KEY_ONLY et annoncer AES, puis changer le mot de passe du compte.

Risques : Une application qui n'accepte que DES cesse de fonctionner (DES est désactivé par défaut depuis Windows 7 et 2008 R2).

Prérequis d'observation : Identifier l'application qui utilise le compte.
