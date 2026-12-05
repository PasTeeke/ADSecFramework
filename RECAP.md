# ADSecFramework : récapitulatif pour reprise du projet

Source : séance de travail « Lacunes du cahier des charges » (24/11/2026, 31 échanges).
**Limite importante** : je n'ai lu que des extraits de cette conversation, pas l'intégralité. Ce récap est
donc partiel. À compléter, surtout l'état exact des lots.

## Point de départ
Le premier message de la conversation est vide : c'était probablement le cahier des charges en pièce jointe.
Il faut le retrouver et le mettre dans le dépôt. Le sujet de la conversation : identifier les lacunes de ce
cahier des charges, puis les intégrer au framework.

## Exigences du cahier des charges et mécanismes retenus
| Exigence | Mécanisme |
|---|---|
| Aucun changement sans validation | Plan approuvé (statut + empreinte SHA-256) exigé par `Invoke-ADSFPlan` |
| Lecture seule pour l'audit | Collecte et analyse sans cmdlet d'écriture, vérifié par test statique |
| WhatIf ou simulation | `SupportsShouldProcess`, `ConfirmImpact High`, mode Simulation sur les plans |
| Journalisation et traçabilité | Journal JSONL par exécution, journal d'événements Windows, RunId, PlanId, OpId, RuleId |
| Gestion des erreurs | Erreurs typées avec code ADSF, arrêt du lot à la première erreur d'écriture |
| Prérequis et droits | `Test-ADSFPrerequisite` avant chaque opération |
| Détection des conflits | Comparaison état cible / état réel, contrôle de dérive avant application |
| Sauvegarde et retour arrière | Sauvegarde des objets, ACL et GPO touchés, opération inverse par opération |
| Validation des CSV | Schéma, objectGUID, cohérence de tier, doublons |
| Compatibilité | Matrice PowerShell 5.1 / 7 × Windows Server 2016 à 2025 × OS français et anglais |
| Documentation des paramètres | Fiches du catalogue générées automatiquement |
| Ne jamais appliquer aveuglément | Chaque remédiation déclare risques et prérequis d'observation |

## Lacunes identifiées dans le cahier des charges
Le cahier des charges couvre l'annuaire lui-même, mais pas :
- les équivalents Tier 0 hors annuaire ;
- les chemins de contrôle transitifs ;
- les évolutions de protocoles imposées par Microsoft en 2026.

## Décision prise : cinq extensions intégrées, plan porté à onze lots
- **Nouveau lot 3c, en lecture seule** : indices de compromission, inventaire des comptes de service et de
  leurs usages réels, préparation à la restauration de forêt (plan de restauration propre au client),
  contrôle de la couverture de détection. Catégories COMP, SVC et REC.
- **Lot 6 (durcissement)** : activation de la journalisation de sécurité sur les contrôleurs de domaine
  (stratégie d'audit avancée, taille des journaux), comptes leurres en option.
- **Lot 7 (migration, phases 3 à 5)** : passage des comptes de service aux gMSA, tests d'isolation entre tiers.
- Les modifications (journaux, gMSA) passent par un plan approuvé, avec retour arrière.
- Critère de réussite du lot 3c : toutes les traces de compromission semées au labo sont retrouvées, aucun
  faux positif sur un labo propre.

## À reconstituer depuis la conversation d'origine
- Le code d'ADSecFramework (archive livrée ou à redemander) et la version courante.
- L'état d'avancement des onze lots.
- Les décisions de conception hors extraits lus.

## Lien avec HostSecFramework
HostSecFramework (dépôt séparé) reprend les principes de ce framework et produit un format de résultats
(`hsf-results.schema.json`) consolidable avec celui d'ADSecFramework. Garder les deux compatibles.

## État constaté à l'import dans le dépôt (28/11/2026)
- Code importé depuis l'archive `ADSecFramework-0.1.0-source.zip` (datée du 21/11/2026) : **version 0.1.0,
  lot 0 (fondations)** uniquement. Modules livrés : `ADSF.Logging`, `ADSF.Configuration`, `ADSF.Core`.
  Aucune règle d'audit, aucun rapport, aucune écriture dans l'annuaire (voir CHANGELOG.md).
- Les fonctions du flux en 5 étapes citées dans CLAUDE.md (`Invoke-ADSFAudit`, `New-ADSFTierPlan`,
  `Compare-ADSFTargetState`, `Export-ADSFMigrationTemplate`, `Test-ADSFMigrationFile`,
  `New-ADSFMigrationPlan`, `Invoke-ADSFPlan`, `Test-ADSFTierSeparation`) ne sont pas encore écrites.
  Déjà présents : `Test-ADSFPrerequisite`, modèle de plan (`New-ADSFPlan`, `Add-ADSFPlanOperation`,
  `Export-ADSFPlan`, `Import-ADSFPlan`, `Get-ADSFPlanHash`), journal chaîné, sessions de mission.
- La conversation du 24/11 (lacunes, plan à onze lots, lot 3c) est postérieure à cette archive : les
  extensions décidées ne sont pas dans le code. S'il existe une version plus récente que 0.1.0, elle manque.
- Le cahier des charges n'est pas dans le dépôt (`docs/` absent) : à fournir.
- Tests : `./Build/Build-ADSF.ps1 -Task Test` sous PowerShell 7.4.6 (Linux) avec Pester 5.7.1 :
  1932 réussis, 0 échec, 1 ignoré. Non exécutés : PowerShell 5.1, tâche Analyze (PSScriptAnalyzer
  indisponible dans l'environnement), labo Active Directory.

## Lot 1 livré (28/11/2026) : version 0.2.0
- Périmètre retenu sans cahier des charges, faute de l'avoir : collecte en lecture seule,
  instantané de l'annuaire. Validé par l'utilisateur. À confronter au cahier des charges dès
  qu'il est dans `docs/`.
- Module `ADSF.Collect` : `Invoke-ADSFCollection`, `Get-ADSFCollector`, `Get-ADSFSnapshot`,
  `Test-ADSFSnapshotIntegrity`. Treize collecteurs, voir README section 4.
- Choix de conception : `Get-ADObject` avec attributs LDAP explicites plutôt que `Get-ADUser`
  et consorts (une seule cible à simuler, noms indépendants de la langue) ; identifiants de
  session lus dans ADSF.Core au moment de l'appel, jamais exposés ; instantané en NDJSON
  attesté par le journal chaîné ; dates relues en texte UTC sous 5.1 comme sous 7.
- Tests : 2445 réussis, 0 échec, 1 ignoré sous PowerShell 7.4.6 (Linux). Non exécutés :
  PowerShell 5.1, PSScriptAnalyzer, labo Active Directory. Points à vérifier en premier au labo :
  forme réelle des valeurs renvoyées par `Get-ADObject` (collections, SID, descripteurs),
  appel des fonctions privées d'ADSF.Core depuis ADSF.Collect, groupes de plus de 5000 membres.
- `Invoke-ADSFAudit` (étape 1 du flux) n'existe pas encore : il assemblera collecte, règles et
  rapport d'état initial dans un lot suivant.

## Réalignement sur le dossier d'architecture (28/11/2026)
- Dossier d'architecture retrouvé (document partagé, onglets « Tab 1 », « Lot 0 » et « Lot 1 — note de
  conception ») et copié dans `docs/Dossier-architecture.md`. Il cite les exigences du cahier des
  charges ; le cahier lui-même reste à verser au dépôt.
- Le dossier définit le lot 1 comme « Connaissance » : modules ADSF.Discovery (Get-ADSFTopology) et
  ADSF.Inventory (New-ADSFSnapshot, Import-ADSFSnapshot), snapshot en dossier NDJSON (un fichier par
  collection) avec manifest.json et empreinte par fichier, forêt et domaine sur chaque objet, SYSVOL.
  Il exige aussi une note de conception validée avant le code.
- Le code ADSF.Collect livré avant (version 0.2.0) ne suit pas ce découpage. Décision de l'utilisateur :
  réaligner. Note de conception du lot 1 écrite dans le doc, en attente de validation. Aucun code
  modifié tant qu'elle n'est pas validée.

## Lot 1 réaligné et livré (28/11/2026) : version 0.2.0
- Note de conception du lot 1 (onglet du doc) validée sans changement ; les six points à valider
  appliqués tels que proposés.
- ADSF.Collect retiré, remplacé par ADSF.Discovery (Get-ADSFTopology, Test-ADSFTopologyLevel) et
  ADSF.Inventory (New-ADSFSnapshot, Import-ADSFSnapshot, Test-ADSFSnapshot, Get-ADSFCollection).
- Écart à la note : une collection peut aussi avoir le statut Partial (lue en partie, cause
  indiquée), en plus de Collected et NotEvaluated ; Skipped pour une collection non demandée.
- Choix techniques : Private/ValueConversion.ps1 de Discovery est chargé aussi par Inventory ;
  schémas SnapshotManifest et SnapshotRecord dans ADSF.Configuration ; tri ordinal des lignes et
  des listes pour une collecte reproductible ; .gitattributes protège les octets de la fixture.
- Tests : 2757 réussis, 0 échec, 1 ignoré sous PowerShell 7.4.6 (Linux). Non exécutés :
  PowerShell 5.1, PSScriptAnalyzer, labo AD. À vérifier en premier au labo : forme réelle des
  valeurs de Get-ADObject, accès au SYSVOL avec runas /netonly, groupes de plus de 5 000
  membres, temps de Test-ADSFSnapshot sur un AD peuplé (une validation de schéma par ligne).
- Prochain lot : lot 2 (Rules, Audit, Reporting ; catégories PRIV, ACC, KRB, DC, GPO), qui
  commence par sa note de conception.
- Premier build sous Windows PowerShell 5.1 (05/12/2026) : échec sur le contrôle d'encodage, à cause
  de `Get-ChildItem -LiteralPath ... -Include`, ignoré sous 5.1. Corrigé, avec un test statique.
  PSScriptAnalyzer 1.23.0 désormais lancé aussi côté Linux (installé depuis GitHub) : aucun résultat
  bloquant. Il a planté une fois (« Object reference not set ») puis est passé : relancer si besoin.
- Build Windows PowerShell 5.1 vert sur la machine de labo (Pester 6.3.0, PSScriptAnalyzer 1.25.0,
  catalogue Windows créé). Premier essai sur domaine : Enter-ADSFMission refusé (ADSF.CORE.002,
  identifiants rejetés ou domaine introuvable, côté labo) ; il a révélé des erreurs en cascade dans
  les fonctions du lot 1 appelées sans session. Corrigé (try/catch et relance), avec le test
  Tests/Unit/ErrorPropagation.Tests.ps1 qui exécute les appels hors bloc try, comme une console.
- Premier essai complet sur labo (05/12/2026, lab.adsf.test, DC Windows Server, 5.1) : session ouverte
  (8 contrôles, intégrité Pass via catalogue), topologie lue en entier, Test-ADSFTopologyLevel Pass,
  deux snapshots, Test-ADSFSnapshot -LogPath Pass (116 enregistrements), Exit-ADSFMission avec
  archive. Reste ouvert : avertissement LeastPrivilege « compte LAB\audit introuvable » alors que le
  compte existe (bug probable de Get-ADSFDirectoryAccount, lot 0, diagnostic demandé) ; comparaison
  des empreintes des deux snapshots à refaire (Collections renvoyées en dictionnaires, corrigé).
- Labo, suite : les deux snapshots ont des empreintes identiques pour les 12 collections, toutes
  Collected (critère de sortie du lot 1 atteint). Cause de l'avertissement LeastPrivilege trouvée :
  tokenGroups demandé dans une recherche, refusé par le DC. Corrigé (lecture de base), à confirmer
  sur le labo.
- Confirmé sur labo (05/12/2026, build 5.1 vert, 2884 tests) : avec LAB\audit, les 8 contrôles
  d'Enter-ADSFMission sont en Pass, LeastPrivilege compris (GroupSource tokenGroups, aucun groupe
  privilégié). Lot 1 terminé sur labo sous Windows PowerShell 5.1. Restent non vérifiés :
  PowerShell 7 sur Windows, contre-essai LeastPrivilege avec un compte admin, groupes de plus de
  5 000 membres, temps de Test-ADSFSnapshot sur un AD peuplé.
- Prochaine étape : note de conception du lot 2 (Rules, Audit, Reporting ; PRIV, ACC, KRB, DC, GPO).

## Lot 2 livré (05/12/2026) : version 0.3.0
- Note de conception validée avec une demande : lancer l'audit par une seule commande.
  `Invoke-ADSFAudit -Client <client>` gère la session (invite du compte, Enter-ADSFMission,
  Exit-ADSFMission) ; `Install-ADSecFramework.ps1` installe le paquet une fois par poste.
- Modules : ADSF.Rules, ADSF.Reporting, ADSF.Audit. Catalogue de 42 règles (PRIV, ACC, KRB, DC,
  GPO) et fiches générées dans docs/Rules.
- Écarts à la note : 42 règles au lieu de 38 (ajout d'ACC-010, ACC-011, ACC-012, PRIV-010) ;
  PRIV-009 couvre tous les comptes privilégiés (seuil AdminPasswordMaxAgeDays) ; DC-002 signale
  tout DC à moins de EndOfSupportWarningDays (365) jours de la fin du support étendu ; KRB-003
  couvre la délégation contrainte vers un service de DC, avec ou sans transition de protocole ;
  ACC-008 ne regarde que Anonyme et Tout le monde ; ACC-011, ACC-012, KRB-005 et KRB-007 sont
  Critiques. DC-004, DC-005 et DC-006 sont des contrôles d'hôte : Non évalués à ce lot.
- Rapport HTML refait (carte des règles par catégorie, chiffres clés, écarts avec remédiation),
  vérifié par capture d'écran sur bureau et mobile.
- Tests : build complet vert sous PowerShell 7.4.6 (Linux). Non exécutés : Windows PowerShell 5.1,
  labo AD, scripts Tests/Lab (jamais lancés).
- À vérifier au labo : `Invoke-ADSFAudit -Client Labo` de bout en bout, puis avec les défauts de
  Set-ADSFLabFault.ps1 (chaque défaut doit sortir en écart), puis Remove-ADSFLabFault.ps1.
- Prochaine étape : note de conception du lot suivant.
- Premier audit sur labo (05/12/2026, lab.adsf.test, 5.1) : `Invoke-ADSFAudit -Client Labo` passe de
  bout en bout (score 50, 8 écarts sur 42 règles, couverture 92,9 %), après création du profil Labo
  dans le nouveau dossier des profils. Suites : message de CFG.005 qui donne la commande de
  création ; affichage de fin d'audit réduit à l'essentiel ; dernier snapshot choisi par date du
  manifeste (deux snapshots dans la même seconde). Reste : contrôle du rapport, défauts de labo.
- Défauts de labo (05/12/2026) : Set-ADSFLabFault.ps1 posé, 13 défauts attendus. 12 détectés du premier
  coup ; KRB-003 manqué à cause du script (nom du DC écrit comme nom de type .NET, collection passée à
  -f). Script corrigé ; après correction de l'attribut, 21 écarts et score 100 comme attendu. Lot 2
  validé sur labo sous Windows PowerShell 5.1. Note : la GPO à cpassword sort aussi « vide » (GPO-003),
  car le script écrit dans SYSVOL sans incrémenter la version ; à reprendre au lot 3.
- Prochaine étape : note de conception du lot 3a (graphe de contrôle, catégories ACL, TIER, HYB).

## Lot 3a livré (05/12/2026) : version 0.4.0
- Note de conception validée (« ça me va »), avec deux remarques : ne pas supposer un AD déjà en
  tiers ni un Entra Connect présent (règles TIER et HYB Non applicables dans ce cas), et option des
  ACL complètes à intégrer plus tard (`-FullAcl`, reportée).
- Collectes permissions et tier0hints ; graphe de contrôle dans ADSF.Rules (Private/Graph.ps1) et
  `Get-ADSFControlPath` ; 12 règles ACL, TIER et HYB (54 au catalogue) ; fichier Tier0Assets du client.
- Rapport : chemins de contrôle (200 au plus dans la page, tous dans paths.csv) et actifs Tier 0 ;
  graph.json et paths.csv hachés dans le manifeste de l'audit. Vérifié par capture sur bureau et mobile.
- Écarts à la note : la collecte des permissions passe par Get-ADObject (testable par simulation) et
  non par System.DirectoryServices, à mesurer au labo ; arcs LinkGpo et WriteGpLink retirés
  (sur-approximation) ; ACL-005 reporté faute de source vérifiable.
- Mesure hors labo (PowerShell 7, données synthétiques) : index 0,8 s, graphe de 52 000 nœuds et
  168 000 arcs en 18,9 s, chemins en 1,5 s. À mesurer sous 5.1 au labo avec New-ADSFLabPopulation.ps1.
- Tests : build complet vert sous PowerShell 7 (Linux). Non exécutés : Windows PowerShell 5.1, labo AD,
  nouveaux scripts de labo (jamais lancés).
- À vérifier au labo : audit propre, puis Set-ADSFLabFault.ps1 (chaque chemin semé doit sortir dans
  ACL-001, ACL-002, ACL-003, HYB-001, HYB-002), Remove-ADSFLabFault.ps1, puis la population et la mesure.
- Labo (05/12/2026, lab.adsf.test, 5.1) : audit propre en 0.4.0, 8 écarts sur 54 règles, ACL conformes,
  HYB et TIER Non applicables. Avec Set-ADSFLabFault.ps1 : 27 écarts. ACL-001 trouve les 9 chemins
  (dont 2 et 3 étapes, la GPO liée aux DC et, en plus, la délégation contrainte de LAB-KCD vers le DC),
  ACL-002, ACL-003, HYB-001 et HYB-002 sortent comme attendu, GPO-005 aussi. MSOL_ n'est pas dans ACL-001
  ni ACL-002 car il est lui-même Tier 0 (signalé par HYB-002). Détection du lot 3a validée sur labo.
- Mesure sur labo peuplé (5 000 comptes) : audit complet 976 s, dont collecte permissions 238 s et users
  102 s, évaluation 562 s. Causes : ACE héritées des groupes Tier 0 recopiées sur chaque objet, snapshot
  contrôlé deux fois ligne à ligne. Version 0.4.1 : filtre élargi aux identités Tier 0, cache des
  descripteurs, contrôle complet une seule fois par session ; alias SDDL KA et EK corrigés. Sur un
  annuaire de test de même taille (PowerShell 7) : permissions 37 s -> 3 s, évaluation ~140 s -> ~34 s.
  À remesurer au labo sous 5.1.
- Remesure 0.4.1 au labo : 511 s (permissions 114 s, users 108 s, évaluation ~250 s). Toujours 6 741
  enregistrements de permissions : ACE par défaut de SELF (S-1-5-10, écriture de sa délégation RBCD) sur
  chaque objet, absentes de l'annuaire de test. Filtre 1.2 : SELF, CREATOR OWNER et CREATOR GROUP écartés.
  Restent les vraies délégations héritées (ForceChangePassword sur ~3 200 comptes), recopiées objet par
  objet : piste suivante, garder les ACE héritables sur l'OU au lieu de chaque objet.
- Mesure 0.4.2 au labo peuplé (5.1) : audit complet 451 s pour ~6 500 objets (permissions 5 554 enregistrements
  en 111 s, users 100 s, computers 21 s, groups 13 s, évaluation ~200 s). Durée jugée acceptable par
  l'utilisateur : lot 3a clos à la version 0.4.2.
- Pistes de performance gardées pour plus tard, non engagées : collecte en LDAP direct (DirectorySearcher) au
  lieu de Get-ADObject (~15 à 20 ms par objet au labo) ; ACE héritées gardées une fois sur l'OU au lieu de
  chaque objet (touche au graphe).
- Prochaine étape : note de conception du lot 3b (collecte niveau hôte : DC, PKI, RC4 et NTLM).
