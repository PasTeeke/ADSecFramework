# ADSF-KRB-004 : Comptes à SPN sans clés AES

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| KRB | High | 15 | 1.0 | Directory | oui |

Des comptes portant un SPN n'annoncent pas AES dans msDS-SupportedEncryptionTypes, ou ont un mot de passe antérieur à la création du groupe Read-only Domain Controllers (indice d'un domaine passé au niveau 2008 sans changement du mot de passe, donc sans clé AES).

## Références

- ANSSI, points de contrôle Active Directory, vuln_kerberos_properties_encryption : « Algorithmes de chiffrement supportés par les comptes de service » (Point de contrôle, niveau 3) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05

Techniques MITRE ATT&CK : T1558.003.

## Détection

Fonction `Test-ADSFKrbServiceAccountAesKey`, sur les collections du snapshot : users, serviceaccounts, groups.

## Remédiation

Renseigner AES dans msDS-SupportedEncryptionTypes puis réinitialiser le mot de passe du compte.

Risques : Une application qui n'accepte que RC4 cesse de s'authentifier.

Prérequis d'observation : Aucun événement KDCSVC 201 à 209 inexpliqué sur la période d'observation.
