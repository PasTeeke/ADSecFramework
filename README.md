# ADSecFramework

Framework PowerShell modulaire d'administration, de sécurisation, de tiering et d'audit
Active Directory, conçu pour un prestataire qui intervient chez plusieurs clients.

**Version 0.2.0 : lots 0 (fondations) et 1 (collecte).** Cette version lit l'annuaire et en
écrit un instantané, sans règle d'audit, sans rapport et sans aucune modification de
l'annuaire. Modules livrés :

| Module | Rôle |
|---|---|
| `ADSF.Logging` | Journal JSONL chaîné par empreintes SHA-256, erreurs typées `ADSF.<MODULE>.<NNN>`, résultats de validation |
| `ADSF.Configuration` | Paramètres globaux, profils clients (fiche de mission), dérogations, conventions de nommage, validation par schéma |
| `ADSF.Core` | Sessions de mission et contrôles avant opération, résolution des identités par SID, machine d'exécution, intégrité du framework, modèle de plan, purge des données de mission |
| `ADSF.Collect` | Instantané de l'annuaire en lecture seule : forêt, domaine, DC, approbations, PSO, OU, comptes, groupes, gMSA, GPO, sites, ACL des objets sensibles |

Aucun de ces quatre modules n'écrit dans l'annuaire : leurs accès AD sont en lecture seule, et
un test statique le vérifie à chaque build.

## Prérequis

- Windows PowerShell 5.1, ou PowerShell 7.2 et ultérieur.
- Module RSAT `ActiveDirectory` sur la machine d'exécution, pour ouvrir une session sur un
  domaine réel.
- Domaine cible : l'audit fonctionne dès Windows Server 2012 R2 ; les modes d'écriture des
  lots suivants exigeront des contrôleurs de domaine et un niveau fonctionnel 2016 ou
  ultérieur.
- Pour le build : Pester 5.3 ou ultérieur et PSScriptAnalyzer.

## Installation

1. Vérifiez l'empreinte de l'archive avec celle du fichier `.zip.sha256` livré à côté :

   ```powershell
   (Get-FileHash .\ADSecFramework-0.2.0.zip -Algorithm SHA256).Hash.ToLower()
   Get-Content .\ADSecFramework-0.2.0.zip.sha256
   ```

2. Débloquez l'archive téléchargée **avant** de l'extraire, sinon Windows marque chaque
   script comme venant d'Internet :

   ```powershell
   Unblock-File .\ADSecFramework-0.2.0.zip
   Expand-Archive .\ADSecFramework-0.2.0.zip -DestinationPath "$HOME\Documents\WindowsPowerShell\Modules"
   ```

3. Importez le module et contrôlez son intégrité :

   ```powershell
   Import-Module ADSecFramework
   Test-ADSFIntegrity
   ```

   `Test-ADSFIntegrity` vérifie le catalogue `ADSecFramework.cat` sous Windows, sinon le
   manifeste `ADSecFramework.sha256`. Tout fichier modifié, ajouté ou supprimé est signalé.
   Ne placez donc ni profil ni donnée de mission dans le dossier du framework.

## Démarrage rapide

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

### 4. Instantané de l'annuaire

```powershell
$snapshot = Invoke-ADSFCollection
$snapshot | Format-List SnapshotId, Status, LineCount, Sha256
$snapshot.Collectors | Format-Table Name, Status, RecordCount, DurationMs
Test-ADSFSnapshotIntegrity -LogPath $context.LogPath
```

`Invoke-ADSFCollection` lance les treize collecteurs listés par `Get-ADSFCollector`, dans
une session ouverte, et écrit dans le dossier de session :

| Fichier | Contenu |
|---|---|
| `snapshot.ndjson` | Un enregistrement JSON par ligne : `{"Type":"User","Id":"<objectGUID>","Data":{...}}` |
| `snapshot.json` | Manifeste : identifiant `SNP-...`, client, mission, DC, périmètre, état de chaque collecteur, comptes par type, nombre de lignes, SHA-256 des données |

La fin de collecte est consignée dans le journal chaîné avec l'empreinte des données.
`Test-ADSFSnapshotIntegrity -LogPath` confronte le manifeste au journal : un instantané
réécrit avec son manifeste est détecté. `Get-ADSFSnapshot` vérifie l'empreinte avant de
relire les enregistrements :

```powershell
Get-ADSFSnapshot -Type User | Where-Object { $_.Data.UacFlags -contains 'DONT_REQ_PREAUTH' }
Get-ADSFSnapshot -Type Group | Where-Object { $_.Data.WellKnown -eq 'D-512' }
```

Ce que la collecte lit, et ce qu'elle ne lit pas :

- Les identités privilégiées sont reconnues par SID (`D-512`, `F-519`, `B-544`...), jamais par
  leur nom, qui dépend de la langue du DC.
- Si la fiche de mission limite `Mission.Scope.OUs`, les OU, comptes, groupes et ACL d'OU sont
  lus sous ces OU seulement. Les objets de niveau domaine et forêt, l'OU des contrôleurs de
  domaine et les identités bien connues sont toujours lus : ils forment le Tier 0.
- Aucun attribut de secret n'est demandé : ni mot de passe, ni mot de passe LAPS ou gMSA, ni
  clé BitLocker, ni secret d'approbation. LAPS est mesuré par sa date d'expiration. Un test
  statique interdit ces attributs dans le code.
- Pas de description, de téléphone ni d'adresse : seules les données d'identification utiles
  à l'analyse sont gardées.
- Les ACL sont lues en SDDL (propriétaire et DACL). La SACL n'est pas lue.
- Pour les GPO, seule la partie annuaire est lue ; le contenu SYSVOL viendra plus tard.
- Un attribut absent du schéma (LAPS hérité, Key Credential, RBCD) n'est pas demandé et vaut
  `null` dans l'instantané.
- Un collecteur en échec (droits, conteneur absent) produit l'erreur non bloquante
  `ADSF.COL.002`. Les autres continuent et l'instantané passe au statut `Partial`.
- Un compte sans privilège ne lit pas tout : les PSO et certains attributs restent invisibles
  sans délégation. Le nombre d'enregistrements par collecteur figure dans le manifeste.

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
    <RunId>\                      dossier de session : journal, plans, snapshot.ndjson et snapshot.json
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
Modules\ADSF.Collect\            collecteurs, instantané, contrôle d'intégrité de l'instantané
Config\                          exemples de paramètres, de profil et de dérogations
Build\                           script de build et paramètres PSScriptAnalyzer
Tests\Static\                    encodage, compatibilité 5.1, alias, lecture seule, manifestes, aide, qualité
Tests\Unit\                      tests unitaires des quatre modules (annuaire simulé)
```

Les codes d'erreur et leurs messages sont dans `Modules\ADSF.Logging\Data\ErrorCodes.psd1`.
