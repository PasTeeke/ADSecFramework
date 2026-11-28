# Journal des modifications

Format inspiré de [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/) ; numérotation
[SemVer](https://semver.org/lang/fr/).

## [0.1.0] - 2026-11-21

Lot 0 : fondations. Aucune règle d'audit ni écriture dans l'annuaire.

### Ajouté

- `ADSF.Logging` : journal JSONL chaîné par empreintes SHA-256 avec fichier de clôture,
  reprise d'un journal existant, masquage des secrets, copie facultative dans le journal
  d'événements Windows ; catalogue central des codes d'erreur ; résultats de validation
  normalisés.
- `ADSF.Configuration` : paramètres globaux, profils clients avec fiche de mission,
  dérogations limitées à douze mois, conventions de nommage ; validation par schéma et règles
  de cohérence (dates, périmètre, autorisation du profil Privilégié).
- `ADSF.Core` : sessions de mission (`Enter-ADSFMission`, `Exit-ADSFMission`) avec huit
  contrôles avant opération ; profils d'exécution Standard et Privilégié ; détection du poste
  d'administration Tier 0 ; résolution des identités bien connues par SID et RID ; contrôle
  d'intégrité par catalogue ou manifeste SHA-256 ; modèle de plan à sérialisation canonique
  et empreinte figée à l'approbation ; purge des données de mission (session, mission,
  missions expirées) avec registre.
- Exemples de configuration, script de build (analyse, tests, signature facultative,
  catalogue, manifeste, archive), tests statiques et unitaires Pester 5.

### Reporté

- Chiffrement des données de mission.
- Signature de code par un certificat public (le build accepte déjà un certificat).
- Import des journaux d'événements (WEF/SIEM).
