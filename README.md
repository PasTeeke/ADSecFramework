# ADSecFramework

Framework PowerShell modulaire d'administration, de sécurisation, de tiering et d'audit
Active Directory, conçu pour un prestataire qui intervient chez plusieurs clients.

**Version 0.4.2 : lots 0 (fondations), 1 (connaissance), 2 (audit) et 3a (graphe de contrôle et
Tier 0).** Cette version lit l'annuaire et le SYSVOL, en écrit un snapshot, l'évalue avec 54
règles, calcule les chemins de contrôle vers le Tier 0 et produit un rapport.
Elle ne modifie rien dans l'annuaire. Modules livrés :

| Module | Rôle |
|---|---|
| `ADSF.Logging` | Journal JSONL chaîné par empreintes SHA-256, erreurs typées `ADSF.<MODULE>.<NNN>`, résultats de validation |
| `ADSF.Configuration` | Paramètres globaux, profils clients (fiche de mission), dérogations, conventions de nommage, validation par schéma |
| `ADSF.Core` | Sessions de mission et contrôles avant opération, résolution des identités par SID, machine d'exécution, intégrité du framework, modèle de plan, purge des données de mission |
| `ADSF.Discovery` | Topologie : forêt, domaine, DC et leur version de Windows Server, niveaux fonctionnels, FSMO, sites, approbations, schéma |
| `ADSF.Inventory` | Snapshot : objets, ACL des objets sensibles, GPO et SYSVOL, un fichier NDJSON par collection, manifeste haché, contrôle et relecture |
| `ADSF.Rules` | Catalogue de 54 règles (`Rules\Catalog`), fonctions de détection (`Rules\Detections`), moteur d'évaluation, dérogations, scores, graphe des chemins de contrôle (`Get-ADSFControlPath`), fiches générées (`docs\Rules`) |
| `ADSF.Reporting` | Rapport HTML autonome et constats au format CSV |
| `ADSF.Audit` | `Invoke-ADSFAudit` : session, snapshot, évaluation et rapport en une commande ; `Get-ADSFAuditResult` |

Aucun de ces modules n'écrit dans l'annuaire : leurs accès AD sont en lecture seule, et un
test statique le vérifie à chaque build.

## Prérequis

- Windows PowerShell 5.1, ou PowerShell 7.2 et ultérieur.
- Module RSAT `ActiveDirectory` sur la machine d'exécution, pour ouvrir une session sur un
  domaine réel.
- Domaine cible : l'audit fonctionne dès Windows Server 2012 R2 ; les modes d'écriture des
  lots suivants exigeront des contrôleurs de domaine et un niveau fonctionnel 2016 ou
  ultérieur.
- Pour le build : Pester 5.3 ou ultérieur et PSScriptAnalyzer.

## Installation

Une seule fois par poste d'audit.

1. Vérifiez l'empreinte de l'archive avec celle du fichier `.zip.sha256` livré à côté :

   ```powershell
   (Get-FileHash .\ADSecFramework-0.4.2.zip -Algorithm SHA256).Hash.ToLower()
   ```

2. Débloquez puis décompressez l'archive, où vous voulez :

   ```powershell
   Unblock-File .\ADSecFramework-0.4.2.zip
   ```

   ```powershell
   Expand-Archive .\ADSecFramework-0.4.2.zip -DestinationPath .\ADSecFramework-0.4.2
   ```

3. Dans une console PowerShell élevée, lancez l'installeur depuis le dossier décompressé :

   ```powershell
   .\ADSecFramework-0.4.2\ADSecFramework\Install-ADSecFramework.ps1
   ```

   Il copie le paquet tel quel dans `%ProgramFiles%\WindowsPowerShell\Modules` (ou, avec
   `-Scope CurrentUser`, dans les modules de l'utilisateur, sans élévation), débloque les
   fichiers et crée `%ProgramData%\ADSecFramework\Profiles`. Les commandes sont ensuite
   disponibles dans toute nouvelle console, sans `Import-Module`.

`Test-ADSFIntegrity` vérifie le catalogue `ADSecFramework.cat` sous Windows, sinon le manifeste
`ADSecFramework.sha256`. Tout fichier modifié, ajouté ou supprimé est signalé. Ne placez donc ni
profil ni donnée de mission dans le dossier du framework.

## Audit en une commande

```powershell
Invoke-ADSFAudit -Client ClientA
```

La commande demande le compte d'audit, ouvre la session de mission (les huit contrôles
d'`Enter-ADSFMission`), prend le snapshot, évalue les règles, écrit le rapport puis ferme la
session. Elle affiche à la fin le score et le chemin du rapport. Options utiles :
`-CurrentUser` (compte de la console, sans invite), `-Server` (DC à interroger),
`-ExceptionsPath` (dérogations, par défaut celles du profil), `-Rule` (sous-ensemble de règles).
Pour réévaluer un snapshot déjà pris, sans annuaire :
`Invoke-ADSFAudit -SnapshotPath <dossier du snapshot>`.

Résultat dans `<RunId>\Audit\<AuditId>\` :

| Fichier | Contenu |
|---|---|
| `report.html` | Rapport autonome : carte des règles par catégorie, chiffres clés, écarts à traiter avec remédiation, risques et objets concernés, liste des constats |
| `findings.csv` | Une ligne par objet en écart (séparateur `;`, UTF-8 avec BOM) ; les valeurs qu'un tableur prendrait pour une formule sont neutralisées |
| `paths.csv` | Un chemin de contrôle vers le Tier 0 par identité d'entrée : premier droit, cible, nombre d'étapes, chemin et explication en français |
| `graph.json` | Actifs Tier 0 (reconnus et déclarés), chemins, nœuds et arcs utiles du graphe, pour un examen hors rapport |
| `findings.json`, `summary.json` | Constats et scores, pour les lots suivants |
| `manifest.json` | Empreintes SHA-256 des fichiers, du snapshot et du catalogue de règles |

`Get-ADSFAuditResult -Path <dossier>` relit un audit et refuse un fichier modifié (`ADSF.AUD.004`).

### Règles et scores

54 règles en huit catégories : comptes et groupes privilégiés (PRIV), comptes (ACC), Kerberos
et délégation (KRB), contrôleurs de domaine (DC), stratégies de groupe (GPO), permissions et
chemins de contrôle (ACL), séparation des tiers (TIER), identité hybride Entra (HYB). Chaque règle a sa
fiche dans `docs\Rules\`, générée depuis le catalogue par `Export-ADSFRuleDocumentation` :
gravité, références vérifiées (points de contrôle ANSSI, cycle de vie Microsoft, MITRE ATT&CK),
remédiation, risques et prérequis d'observation.

- Statut d'un constat : Conforme, Non conforme, Dérogation, Non applicable, Non évalué (donnée
  absente ou règle qui demande un contrôle sur l'hôte).
- Points par règle en écart : Critique 40, Élevée 15, Moyenne 5, Faible 1. Score d'une catégorie
  plafonné à 100 ; le score global est celui de la catégorie la plus exposée.
- Niveau ANSSI estimé : plus petit niveau des points de contrôle ANSSI rattachés aux règles en
  écart. C'est une estimation ADSF, pas une note ADS de l'ANSSI.
- Dérogations : fichier `Config\Exceptions.Example.psd1` ; une dérogation expirée est sans effet
  et signalée ; certaines règles critiques n'en acceptent pas.
- Seuils (jours d'inactivité, âge des mots de passe...) : rubrique `Thresholds` du profil client.
- Les règles TIER sortent Non applicable tant qu'aucun modèle de tiering n'est déclaré (lot 5) ;
  les règles HYB, tant que l'annuaire ne montre ni Entra Connect, ni Cloud Sync, ni SSO
  transparent.

### Chemins de contrôle et actifs Tier 0

L'audit construit, à partir du snapshot seul, le graphe de « qui peut prendre le contrôle de
quoi » : appartenance aux groupes, ACE dangereuses, propriétaires, héritage des conteneurs,
portée des GPO, délégations, lecture des mots de passe gMSA. Les actifs Tier 0 sont reconnus
automatiquement (racine du domaine, AdminSDHolder, contrôleurs de domaine, comptes et groupes
d'administration, AD CS, comptes et serveur Entra Connect). Le rapport affiche les 200 chemins
les plus courts et les actifs Tier 0 reconnus ou déclarés ; la liste complète est dans
`paths.csv`.

Ce que l'annuaire ne révèle pas (hyperviseurs des DC, sauvegarde, supervision, EDR, coffre de
mots de passe) se déclare dans un fichier `Tier0Assets` (schéma `Tier0Assets`), référencé par
`Tier0AssetsPath` dans le profil client. Pour examiner un snapshot sans audit complet :

```powershell
Get-ADSFControlPath -SnapshotPath <dossier du snapshot> -Principal 'GG-*'
```

## Étape par étape

`Invoke-ADSFAudit` enchaîne ces étapes ; elles restent utilisables une à une.

### 1. Paramètres globaux

Copiez `Config\ADSF.Settings.Example.psd1` en `%ProgramData%\ADSecFramework\ADSF.Settings.psd1`
(ou pointez la variable d'environnement `ADSF_SETTINGS_PATH` sur votre copie), puis adaptez
`OutputRoot` et `ProfilesPath`.

```powershell
Test-ADSFConfiguration -Path "$env:ProgramData\ADSecFramework\ADSF.Settings.psd1" -Kind Settings
```

### 2. Fiche de mission du client

```powershell
New-ADSFClientProfile -Client 'ClientA' -Domain 'corp.exemple.fr' `
    -MissionReference 'M-2026-014' -Mandate 'BC-2026-0457' `
    -StartDate '2026-11-16' -EndDate '2026-12-18'
```

Le profil est écrit dans `ProfilesPath\ClientA.psd1`. `Config\Profiles\Exemple.psd1` montre
toutes les rubriques, dont le périmètre (domaines, OU), les seuils et les surcharges de
nommage. Les seuils proposés (90 jours d'inactivité, etc.) sont des valeurs de travail, pas
des exigences officielles.

### 3. Session de mission

```powershell
$context = Enter-ADSFMission -Client 'ClientA' -Credential (Get-Credential 'CORP\audit')
$context.Checks | Format-Table Name, Status, Message
Exit-ADSFMission
```

`Enter-ADSFMission` exécute huit contrôles : intégrité du framework, dates de mission, profil
d'exécution, accès à l'annuaire, périmètre, moindre privilège du compte, machine d'exécution,
sessions précédentes restées ouvertes. Un contrôle en échec refuse la session ; un
avertissement est affiché et journalisé.

`Exit-ADSFMission` ferme le journal, archive la session en `<RunId>.zip` avec son empreinte
SHA-256 et, avec `-RemoveOutput`, supprime le dossier de session en clair.

### 4. Topologie et snapshot

```powershell
Get-ADSFTopology | Select-Object -ExpandProperty Parts
Test-ADSFTopologyLevel | Select-Object Status, Errors, Warnings

$snapshot = New-ADSFSnapshot
$snapshot.Collections | Format-Table Name, Status, RecordCount, Cause
Test-ADSFSnapshot -LogPath $context.LogPath
```

`Test-ADSFTopologyLevel` signale les DC antérieurs à Windows Server 2016 et les niveaux
fonctionnels inférieurs à 2016, qui interdiront les modes d'écriture (`ADSF.DISC.002`,
`ADSF.DISC.003`), ainsi que les DC 2016, hors support le 12 janvier 2027.

`New-ADSFSnapshot` lance les quatorze collections listées par `Get-ADSFCollection` et écrit
`<RunId>\Snapshot\<SnapshotId>\` :

| Fichier | Contenu |
|---|---|
| `<collection>.ndjson` | Un enregistrement par ligne : `{"Type":"User","Id":"<objectGUID>","Forest":"...","Domain":"...","Data":{...}}`, lignes triées par type puis par Id |
| `manifest.json` | Version de schéma, identifiant `SNP-...`, client, mission, forêt, domaine, DC, compte, profil, périmètre ; pour chaque collection : fichier, statut, cause, nombre d'objets, SHA-256 |

Collections : `topology`, `trusts`, `passwordpolicies`, `ous`, `users`, `computers`, `groups`,
`serviceaccounts`, `gpos`, `gpolinks`, `sysvol`, `acls`, `permissions`, `tier0hints`. Les lignes triées rendent la collecte
reproductible : deux snapshots d'un annuaire inchangé ont les mêmes empreintes, aux attributs
volatils près (`lastLogonTimestamp`, `whenChanged`).

La fin de collecte est consignée dans le journal chaîné avec l'empreinte du manifeste.
`Test-ADSFSnapshot -LogPath` confronte les deux : un snapshot réécrit avec son manifeste est
détecté. `Test-ADSFSnapshot` contrôle aussi chaque ligne contre le schéma
`Modules\ADSF.Configuration\Schemas\SnapshotRecord.schema.psd1`. `Import-ADSFSnapshot` vérifie
tout cela avant de relire :

```powershell
Import-ADSFSnapshot -Collection users | Where-Object { $_.Data.UacFlags -contains 'DONT_REQ_PREAUTH' }
Import-ADSFSnapshot -Collection groups | Where-Object { $_.Data.WellKnown -eq 'D-512' }
Import-ADSFSnapshot -Collection sysvol | Where-Object { $_.Data.Preferences.HasCpassword -contains $true }
```

Ce que la collecte lit, et ce qu'elle ne lit pas :

- Les identités privilégiées sont reconnues par SID (`D-512`, `F-519`, `B-544`, `B-554`...),
  jamais par leur nom, qui dépend de la langue du DC.
- Si la fiche de mission limite `Mission.Scope.OUs`, les OU, comptes, groupes, liens de GPO et
  ACL d'OU sont lus sous ces OU. Le domaine, la forêt, l'OU des contrôleurs de domaine et les
  identités bien connues sont toujours lus : ils forment le Tier 0.
- Aucun attribut de secret n'est demandé : ni mot de passe, ni mot de passe LAPS ou gMSA, ni
  clé BitLocker, ni secret d'approbation. LAPS est mesuré par sa date d'expiration. Un test
  statique interdit ces attributs dans le code.
- Pas de description, de téléphone ni d'adresse.
- Les ACL sont lues en SDDL (propriétaire et DACL). La SACL n'est pas lue.
- SYSVOL : `GPT.INI`, sections utiles de `GptTmpl.inf`, fichiers de préférences (le
  `cpassword` est signalé, jamais copié), commandes des scripts (sans leurs paramètres), GPT
  orphelins. `Registry.pol` et le magasin ADMX ne sont pas lus. Le partage est lu avec
  l'identité du processus : hors domaine, ouvrez PowerShell avec `runas /netonly`.
- Un groupe de plus de 5 000 membres est relu par le lien inverse `memberOf`
  (`MembersSource`).
- Un attribut absent du schéma (LAPS hérité, Key Credential, RBCD) n'est pas demandé et vaut
  `null`.
- Statut d'une collection : `Collected`, `Partial` (lue en partie, cause indiquée),
  `NotEvaluated` (illisible, cause indiquée, erreur non bloquante `ADSF.INV.001`) ou `Skipped`.
- Un compte sans privilège ne lit pas tout : les PSO et certains attributs restent invisibles
  sans délégation. Le nombre d'objets par collection figure dans le manifeste.

## Profils d'exécution

| Profil | Compte | Modes autorisés | Conditions |
|---|---|---|---|
| `Standard` (par défaut) | Compte sans privilège | Audit, Simulation | Aucune. Un avertissement signale un compte membre d'un groupe privilégié. |
| `Privileged` | Admin du domaine | Tous, dont Préparation, Application, Vérification | `ExecutionProfile = 'Privileged'` **et** référence de l'autorisation écrite du client (`PrivilegedApproval`) dans la fiche de mission. |

En profil Privilégié, la machine d'exécution doit être un poste d'administration Tier 0 du
domaine cible (ordinateur sous `OU=PAW,OU=Tier0`) ou un contrôleur de domaine. Sinon, après
accord écrit du client, relancez avec `-AcknowledgeUntrustedHost` : l'acquittement est
journalisé. Le paramètre `Security.PawEnforcement = 'Block'` interdit cette dérogation.

Les modes Préparation et Application exigent en plus un framework dont l'intégrité est
vérifiée (catalogue ou manifeste), sauf si `Security.RequireIntegrityForWrite` vaut `$false`.

## Données de mission

```
<OutputRoot>\<Client>\<Mission>\
    mission.json                  dates, durée de conservation, empreinte du profil
    <RunId>\                      dossier de session : journal, plans
        Snapshot\<SnapshotId>\     un fichier NDJSON par collection et manifest.json
    <RunId>.zip, <RunId>.zip.sha256
<OutputRoot>\purges.jsonl         registre des purges
```

- **Les données ne sont pas chiffrées dans cette version** : elles restent lisibles sur le
  poste. Le chiffrement est prévu dans une version ultérieure.
- `Remove-ADSFMissionData` purge une session (`-RunId`, avec `-KeepArchive` pour garder le
  `.zip`), une mission entière, ou toutes les missions dont la date de fin plus la durée de
  conservation est dépassée (`-Expired`). Chaque purge est confirmée et consignée avec
  l'empreinte de l'inventaire supprimé. Sur un SSD, une suppression ne garantit pas la
  destruction physique des données.

## Journal

Chaque session écrit `adsf.log.jsonl` : une ligne JSON par événement, chaînée à la
précédente (`Hash = SHA-256(PrevHash + ligne)`), close par `adsf.log.jsonl.final.json`.
Les valeurs dont le nom évoque un secret (`Password`, `Token`, `Secret`...) sont masquées.

```powershell
Test-ADSFLogIntegrity -Path .\adsf.log.jsonl
Get-ADSFLog -Path .\adsf.log.jsonl -Level Warning, Error
```

## Build

```powershell
.\Build\Build-ADSF.ps1                       # Analyze, Test puis Package
.\Build\Build-ADSF.ps1 -Task Test            # tests seuls
.\Build\Build-ADSF.ps1 -CertificateThumbprint <empreinte>   # paquet signé
```

Le build produit dans `out\` :

| Fichier | Contenu |
|---|---|
| `Analyzer.csv` | Résultats de PSScriptAnalyzer |
| `TestResults.xml` | Résultats Pester (NUnit) |
| `staging\ADSecFramework\` | Paquet prêt, avec catalogue et manifeste |
| `ADSecFramework-<version>.zip` et `.sha256` | Archive livrable |
| `build-info.json` | Résumé : versions, résultats, signature, empreintes |

Installer les outils de build :

```powershell
Install-Module Pester -MinimumVersion 5.3 -Scope CurrentUser -SkipPublisherCheck -Force
Install-Module PSScriptAnalyzer -Scope CurrentUser
```

Les tests n'ont besoin d'aucun domaine : l'annuaire y est simulé. Ils passent sous Windows
comme sous Linux (PowerShell 7).

## Ce qu'il faut renvoyer après un build sur Windows

Après `.\Build\Build-ADSF.ps1` sous Windows PowerShell 5.1, puis sous PowerShell 7 si
possible :

1. `out\build-info.json` ;
2. `out\Analyzer.csv` ;
3. `out\TestResults.xml` si des tests échouent ;
4. pour un essai d'`Enter-ADSFMission` sur un domaine **de laboratoire**, la sortie de
   `$context.Checks | Format-List`. Ne transmettez aucune donnée d'un domaine client.

## Structure du dépôt

```
ADSecFramework.psd1 / .psm1      méta-module (charge les modules dans l'ordre des couches)
Modules\ADSF.Logging\            journal, erreurs, résultats de validation
Modules\ADSF.Configuration\      paramètres, profils, schémas (Schemas\), valeurs par défaut (Data\)
Modules\ADSF.Core\               sessions, contrôles, identités, intégrité, plans, purge
Modules\ADSF.Discovery\          topologie ; Private\ValueConversion.ps1 est partagé avec Inventory
Modules\ADSF.Inventory\          collections, SYSVOL, écriture, contrôle et relecture du snapshot
Modules\ADSF.Rules\              moteur d'évaluation, index du snapshot, SDDL, appartenance récursive, scores
Modules\ADSF.Reporting\          rapport HTML et CSV
Modules\ADSF.Audit\              Invoke-ADSFAudit, Get-ADSFAuditResult
Rules\Catalog\<catégorie>\       fiches de règles (une .psd1 par règle)
Rules\Detections\                fonctions de détection, un fichier par catégorie
Install-ADSecFramework.ps1       installeur du poste d'audit
docs\Rules\                      fiches des règles générées (ne pas modifier à la main)
Config\                          exemples de paramètres, de profil et de dérogations
Build\                           script de build et paramètres PSScriptAnalyzer
Tests\Static\                    encodage, compatibilité 5.1, alias, lecture seule, manifestes, aide, qualité
Tests\Unit\                      tests unitaires des modules
Tests\Helpers\                   fonctions de test, annuaire et SYSVOL simulés
Tests\Fixtures\Snapshots\        snapshot de test pour les règles du lot 2
Tests\Lab\                       défauts volontaires pour un labo .test, et leur retrait
```

Les codes d'erreur et leurs messages sont dans `Modules\ADSF.Logging\Data\ErrorCodes.psd1`.
