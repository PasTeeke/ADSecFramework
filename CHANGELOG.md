# Journal des modifications

Format inspiré de [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/) ; numérotation
[SemVer](https://semver.org/lang/fr/).

## [0.3.0] - 2026-12-05

Lot 2 : audit, selon la note de conception validée, avec un lancement en une seule commande.
Aucune écriture dans l'annuaire.

### Ajouté

- `ADSF.Rules` : `Get-ADSFRule`, `Invoke-ADSFRuleEvaluation`, `Measure-ADSFScore`,
  `Test-ADSFRuleCatalog`, `Export-ADSFRuleDocumentation`. Index du snapshot, appartenance
  effective récursive (groupe principal, principaux étrangers, boucles), lecture des SDDL,
  dérogations (expirées signalées, refusées par certaines règles), seuils du profil client.
- Catalogue de 42 règles : PRIV (10), ACC (12), KRB (8), DC (6), GPO (6). Références ANSSI,
  Microsoft et MITRE vérifiées à la source. Fiches générées dans `docs/Rules`.
- `ADSF.Reporting` : `Export-ADSFReport`, page HTML autonome (sans script ni ressource externe,
  valeurs encodées) avec carte des règles par catégorie, et CSV protégé contre les formules.
- `ADSF.Audit` : `Invoke-ADSFAudit -Client <client>` ouvre la session, prend le snapshot, évalue,
  écrit le rapport et ferme la session ; `-SnapshotPath` réévalue un snapshot existant.
  `Get-ADSFAuditResult` relit un audit et contrôle ses empreintes.
- `Install-ADSecFramework.ps1` : installation du paquet dans les modules PowerShell du poste.
- `Tests/Lab/Set-ADSFLabFault.ps1` et `Remove-ADSFLabFault.ps1` : défauts volontaires dans un
  domaine de labo en `.test` (refus de tout autre domaine) et leur retrait.
- Schémas `Rule` et `Finding` ; codes `ADSF.RULE.001` à `005`, `ADSF.AUD.001` à `004`,
  `ADSF.REP.001` ; identifiants d'événements 6000 (Rules), 7000 (Audit), 8000 (Reporting).

### Modifié

- Le méta-module exporte les 40 fonctions publiques : elles se chargent sans `Import-Module`.
- Tests statiques étendus aux dossiers `Rules` et `Tests/Lab`.

## [0.2.0] - 2026-11-28

Lot 1 : connaissance, selon la note de conception validée le 28 novembre. Aucune règle d'audit
ni écriture dans l'annuaire.

### Ajouté

- `ADSF.Discovery` : `Get-ADSFTopology` (forêt, domaine, DC et version de Windows Server,
  niveaux fonctionnels, FSMO, sites et sous-réseaux, approbations, version du schéma,
  dSHeuristics, fonctionnalités facultatives, attributs facultatifs du schéma ; partie
  illisible marquée NotEvaluated) et `Test-ADSFTopologyLevel` (DC et niveaux antérieurs à 2016,
  DC 2016 hors support en janvier 2027).
- `ADSF.Inventory` : `New-ADSFSnapshot`, `Import-ADSFSnapshot`, `Test-ADSFSnapshot`,
  `Get-ADSFCollection`. Douze collections, un fichier NDJSON par collection et `manifest.json`
  avec l'empreinte de chaque fichier ; forêt et domaine sur chaque ligne ; lignes triées pour
  une collecte reproductible ; statuts Collected, Partial, NotEvaluated et Skipped.
- Collection `sysvol` : version GPT, `GptTmpl.inf`, préférences avec détection du `cpassword`
  sans copie, scripts sans paramètres, GPT orphelins.
- Relecture par `memberOf` des groupes de plus de 5 000 membres.
- Schémas `SnapshotManifest` et `SnapshotRecord` dans ADSF.Configuration, vérifiés à la relecture.
- Identité bien connue `B-554` (Pre-Windows 2000 Compatible Access).
- Snapshot de test `Tests/Fixtures/Snapshots/corp.exemple.fr`, annuaire et SYSVOL simulés
  partagés (`Tests/Helpers/ADSF.TestDirectory.ps1`).
- Codes d'erreur `ADSF.DISC.001` à `005` et `ADSF.INV.001` à `004` ; identifiants d'événements
  Windows 4000 (Discovery) et 5000 (Inventory).
- Test statique `SecretAttributes` : aucun attribut de secret ni `-Properties *` dans le code.

### Modifié

- Le test de lecture seule couvre Discovery et Inventory, et la règle « appels AD regroupés
  dans `Private/DirectoryAccess.ps1` » s'applique à chaque module.

### Corrigé

- Build et tests statiques sous Windows PowerShell 5.1 : `Get-ChildItem -LiteralPath` ignore
  `-Include`, le contrôle d'encodage visait donc tous les fichiers (signalé au premier build sur
  Windows). Filtre par extension, dossiers `out-*` exclus, test statique contre cette association.
- PSScriptAnalyzer : noms au singulier (`ConvertFrom-ADSFSidByteArray`,
  `ConvertFrom-ADSFSysvolByteArray`) et paramètres du script de build signalés à tort.

- Propagation des erreurs dans une console : une erreur levée par une fonction appelée ne
  terminait que l'instruction, et `Test-ADSFTopologyLevel`, `New-ADSFSnapshot`,
  `Test-ADSFSnapshot` et `Import-ADSFSnapshot` continuaient avec des valeurs nulles (erreurs en
  cascade, vues au premier essai sur labo). Erreur relancée ; test dans un runspace séparé,
  hors bloc try.

- `New-ADSFSnapshot` renvoyait ses collections sous forme de dictionnaires : tableau illisible et
  `Compare-Object -Property` sans effet (vu sur labo). Ce sont désormais des objets
  `ADSF.SnapshotCollection`, comme dans le manifeste relu.

- `Get-ADSFDirectoryAccount` (ADSF.Core, lot 0) demandait l'attribut construit `tokenGroups`
  dans la recherche du compte ; un vrai DC le refuse (« prise en charge que pour les recherches
  de base ») et le contrôle de moindre privilège déclarait le compte introuvable. `tokenGroups`
  est désormais lu par une lecture de base sur le DN du compte. Test qui imite ce refus.

- Sortie du build plus lisible : les avertissements que les tests provoquent exprès sont masqués
  (`Disable-ADSFTestWarning`), et une ligne explique que les messages « WhatIf » sont attendus.

### Retiré

- `ADSF.Collect`, livré le même jour sans note de conception, remplacé par Discovery et
  Inventory.

### Reporté

- `Registry.pol`, magasin ADMX et ACL du SYSVOL ; modèles de certificats AD CS ; objets DNS.
- Lecture par System.DirectoryServices des gros volumes, si le labo le justifie.
- Appartenance récursive aux groupes et chemins de contrôle : calculés à l'analyse.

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
