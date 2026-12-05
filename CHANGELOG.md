# Journal des modifications

Format inspiré de [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/) ; numérotation
[SemVer](https://semver.org/lang/fr/).

## [0.4.2] - 2026-12-05

### Modifié

- Filtre 1.2 : les ACE de SELF, CREATOR OWNER et CREATOR GROUP ne sont plus gardées. Au labo,
  SELF portait 6 705 des 6 741 enregistrements (écriture de sa propre délégation RBCD, présente
  par défaut sur chaque objet).

## [0.4.1] - 2026-12-05

Correctifs de performance après la mesure au labo (5 000 comptes, 500 groupes, 1 000 ordinateurs,
Windows PowerShell 5.1) : audit complet en 976 s, dont 562 s d'évaluation et 238 s pour la
collecte des permissions.

### Modifié

- Collecte `permissions` (filtre 1.1) : les ACE des identités Tier 0 par définition ne sont
  plus gardées (opérateurs intégrés, contrôleurs de domaine, administrateurs de clés, Admins du
  schéma, en plus de SYSTEM, Administrateurs, Admins du domaine et de l'entreprise). Les ACE
  héritées par défaut ne se répètent plus sur chaque objet : sur un annuaire de test de même
  taille, 60 enregistrements au lieu de 6 514. Un descripteur identique n'est décodé qu'une fois.
- `Test-ADSFSnapshot` : un snapshot déjà contrôlé sans erreur dans la session n'est ensuite
  contrôlé que par ses empreintes. Un audit ne relit plus deux fois le snapshot ligne à ligne.

### Corrigé

- Alias SDDL de SID non traduits : `KA` (Administrateurs de clés), `EK` (Administrateurs de
  clés de l'entreprise), `AP` (Protected Users) et les groupes intégrés récents. `RO` désigne
  le groupe de la forêt et `RS` le groupe intégré, comme dans la documentation SDDL.

## [0.4.0] - 2026-12-05

Lot 3a : graphe des chemins de contrôle et Tier 0, selon la note de conception validée.
Aucune écriture dans l'annuaire.

### Ajouté

- Collectes `permissions` (ACE dangereuses et propriétaires des objets, filtrées sur un jeu
  de droits fixe, ACE des administrateurs du domaine et de SYSTEM écartées) et `tier0hints`
  (AD CS, Entra Connect, Cloud Sync, SSO transparent, Exchange). Seule la description des
  comptes `MSOL_` est lue, pour en extraire le nom du serveur de synchronisation.
- Graphe des chemins de contrôle dans `ADSF.Rules` et fonction `Get-ADSFControlPath` : identités
  hors Tier 0 qui peuvent, de proche en proche, prendre le contrôle d'un actif Tier 0, avec le
  chemin le plus court expliqué en français.
- 12 règles : ACL-001 à 004 et ACL-006, TIER-001 à 004, HYB-001 à 003 (catalogue de 54 règles).
- Fichier d'actifs Tier 0 déclarés par le client (schéma `Tier0Assets`, `Tier0AssetsPath` du
  profil) ; `ADSF.RULE.006` et `ADSF.RULE.007`.
- Rapport : sections « Chemins de contrôle vers le Tier 0 » (200 chemins au plus) et « Actifs
  Tier 0 hors administration » ; l'audit écrit aussi `paths.csv` et `graph.json`, hachés dans
  son manifeste. `Invoke-ADSFRuleEvaluation -GraphPath`, `Export-ADSFReport -ControlGraph`.
- Labo : `Set-ADSFLabFault.ps1` sème des chemins de contrôle (racine du domaine, DCSync,
  AdminSDHolder, GPO liée aux DC, chemins en 2 et 3 étapes) et une identité hybride factice ;
  `Remove-ADSFLabFault.ps1` retire les ACE posées hors de l'OU de labo ;
  `New-ADSFLabPopulation.ps1` peuple un domaine `.test` pour mesurer les temps de calcul.

### Reporté

- Option `-FullAcl` (collecte des ACL complètes) et règle ACL-005 (source vérifiable à trouver).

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
