# ADSecFramework — Dossier d'architecture

Nov 21, 2026 · @Goat

## Synthèse et décisions

ADSecFramework (nom de travail) sera un ensemble de 17 modules PowerShell compatibles Windows PowerShell 5.1 et PowerShell 7. Un seul module, ADSF.Plan, a le droit d'écrire dans l'annuaire, et uniquement à partir d'un plan approuvé. L'audit travaille sur un instantané (snapshot) collecté en lecture seule : on peut l'analyser hors ligne, le comparer dans le temps et tester chaque règle sans AD.

| Sujet | Décision | Conséquence pour le code |
| --- | --- | --- |
| PowerShell | 5.1 natif, compatible 7.x (validé) | Syntaxe 5.1 uniquement ; tests Pester sous 5.1 et sous la version LTS courante de PowerShell 7. Sous 7, les cmdlets GroupPolicy passent par la couche de compatibilité Windows PowerShell : ADSF.GPO s'exécute alors dans un processus 5.1 dédié. |
| Windows Server | Audit dès 2012 R2, écriture à partir de 2016 (validé) | Les modes qui modifient l'AD refusent de démarrer si un DC est antérieur à 2016 ou si le niveau fonctionnel du domaine est inférieur à 2016. L'audit signale ces DC, et signale aussi 2016, qui sort du support en janvier 2027. |
| Topologie | V1 mono-domaine, modèle de données multi-domaines (validé) | Chaque objet collecté porte sa forêt et son domaine ; le Tier 0 est modélisé au niveau de la forêt. Les tests V1 portent sur une forêt mono-domaine. |
| Dépendances | RSAT et Pester ; modules tiers reconnus en option (validé) | DSInternals (qualité des mots de passe, opt-in) et ImportExcel (export .xlsx) sont détectés à l'exécution. Leur absence désactive la fonction concernée, sans erreur. |
| Périmètre | Ajout de la PKI, des serveurs Tier 0 hors AD, des chemins de contrôle et du retrait de RC4 et NTLM (validé) | Lot 3 scindé en 3a et 3b ; une partie de ces contrôles exige la collecte niveau hôte ou les journaux d'événements. Détail dans la section Extensions intégrées au périmètre. |
| Contexte d'usage | Outil de prestataire, utilisé chez plusieurs clients (validé) | Un profil et une fiche de mission par client ; données purgées par mission (chiffrement dans une version ultérieure) ; fonctionnement hors ligne. |
| Profils d'exécution | Standard sans privilège par défaut ; Privilégié avec un compte admin du domaine, sur validation écrite du client (validé) | Chaque règle et chaque mode déclarent le profil requis ; le rapport affiche la couverture obtenue. |
| Collecte niveau hôte | Directe via WinRM, profil Privilégié uniquement ; import d'exports de journaux reporté (validé) | Le snapshot porte une section hôte ; chaque donnée indique son origine (collectée ou déduite des GPO). |
| Signature du code | Reportée : catalogue d'intégrité et empreintes SHA-256 ; certificat public au nom de la société plus tard (validé) | Vérification d'intégrité au démarrage dans ADSF.Core ; script de build prêt pour la signature. |
| Nom et préfixe | ADSecFramework, préfixe ADSF (validé) | Modules ADSF.\<Nom>, fonctions \<Verbe>-ADSF\<Nom>, codes d'erreur ADSF.\<MOD>.\<NNN>. |

Choix faits par défaut, à confirmer (section Questions ouvertes) :

- Code en anglais avec verbes approuvés et préfixe ADSF (Get-ADSFPrivilegedGroup) ; aide, commentaires, rapports et documentation en français.
- Configuration en .psd1 (commentable, lue nativement par Import-PowerShellDataFile) ; snapshots, plans, résultats et journaux en JSON.
- Promotion du premier contrôleur de domaine incluse comme étape optionnelle de la fonctionnalité 1 (module ADSF.Bootstrap).
- Le framework ne supprime jamais d'objet AD : un objet à retirer est désactivé puis déplacé en quarantaine.
- Tiering développé en propre plutôt que via le module Microsoft ActiveDirectoryTierModel (raison dans la section Fonctionnalités manquantes).

## Contexte d'usage : outil de prestataire

ADSF est l'outil d'un prestataire, utilisé successivement chez plusieurs clients, souvent avant toute mise en place du tiering. Deux profils d'exécution bornent ce qu'il peut faire : Standard, sans privilège, par défaut ; Privilégié, avec un compte admin du domaine, uniquement sur validation écrite du client.

### Profils d'exécution

|  | Standard (par défaut) | Privilégié (sur validation du client) |
| --- | --- | --- |
| Compte | Utilisateur du domaine sans privilège, fourni par le client | Compte nominatif dédié au prestataire, membre de Domain Admins pour la durée de la mission |
| Machine d'exécution | Poste du prestataire, même hors domaine (DC et identifiants passés en paramètres, ou session runas /netonly), ou machine du client | Machine d'administration du client ; le poste du prestataire seulement si le client l'accepte par écrit, avec avertissement et journalisation |
| Ce qui est couvert | Tout le niveau annuaire : comptes, groupes, ACL et graphe de contrôle, GPO et SYSVOL, modèles PKI, approbations, attributs Kerberos | En plus, via WinRM : registre et services des DC et serveurs, administrateurs locaux, journaux d'événements (RC4, NTLM, ouvertures de session), configuration des autorités de certification |
| Ce qui manque | Règles de niveau hôte ou journaux : NotEvaluated, avec la mention « nécessite le profil Privilégié » ; réglages des DC déduits des GPO et marqués comme tels | Rien |
| Modes autorisés | Audit et Simulation (plans générés, jamais appliqués) | Audit, Préparation, Simulation, Application contrôlée, Vérification |
| Condition | Fiche de mission renseignée | Référence de l'autorisation écrite du client dans la fiche de mission ; l'audit des mots de passe (DSInternals) exige une autorisation distincte |

Deux garde-fous en découlent :

- Moindre privilège : un compte membre d'un groupe privilégié utilisé en profil Standard déclenche un avertissement, car un audit en lecture n'a pas besoin de ces droits.
- Couverture affichée : chaque rapport indique le profil utilisé et la part des règles réellement évaluées, pour qu'un audit Standard ne passe pas pour complet.

### Fiche de mission

Chaque profil client porte une fiche de mission : client, référence du mandat, profil autorisé, périmètre (domaines, OU), dates de début et de fin, références des autorisations écrites (profil Privilégié, audit des mots de passe), durée de conservation des données. Elle est reprise dans chaque rapport et chaque ligne de journal. Un mode d'écriture refuse de démarrer hors du périmètre ou hors des dates.

### Données de mission

- Rangées par client et par mission dans %ProgramData%\\ADSecFramework\<Client>\<Mission>.
- Chiffrement au repos et contrôle du chiffrement du disque du poste prévus dans une version ultérieure.
- Rien ne reste chez le client par défaut : les sorties produites sur une machine du client sont exportées puis purgées, et la purge est journalisée.
- Purge complète à l'échéance fixée dans la fiche de mission (Remove-ADSFMissionData).

### Fin de mission avec le profil Privilégié

Close-ADSFMission remet au client la liste des comptes et droits accordés au prestataire, des plans appliqués, et des actions à mener : retrait des groupes privilégiés, désactivation du compte, réinitialisation de son mot de passe (obligatoire si le poste du prestataire a été utilisé). Ces actions sont réalisées par le client, pas par le compte du prestataire.

### Signature du code et fonctionnement hors ligne

- Pas de signature pour l'instant : chaque version est livrée avec un catalogue d'intégrité (New-FileCatalog) et ses empreintes SHA-256. ADSF.Core vérifie le catalogue au démarrage et refuse toute écriture si un fichier a changé.
- Pas de certificat auto-signé : il obligerait chaque client à approuver le prestataire comme éditeur sur ses postes d'administration.
- Plus tard, pour les clients équipés d'AppLocker ou d'App Control : certificat public de signature de code au nom de la société (Let's Encrypt ne délivre pas ce type de certificat). Le script de build le prévoit déjà.
- Le paquet embarque tout ce dont il a besoin, y compris les modules optionnels autorisés par le client : aucune dépendance à Internet ni à PowerShell Gallery chez le client.

## Analyse du besoin

Les quatre fonctionnalités reposent sur trois socles communs : la collecte de l'existant, le catalogue de règles et le moteur de plans. Les développer d'abord évite de coder quatre fois la même logique.

| Fonctionnalité | Modules mobilisés | Ce qui est modifié | Mode par défaut |
| --- | --- | --- | --- |
| 1. Nouvel AD tiered | Bootstrap (option), Tiering, GPO, Plan | Forêt (option), OU, groupes, délégations, GPO, silos d'authentification | Plan, puis application après validation |
| 2. Transformation en 5 phases | Discovery, Inventory, Audit, Tiering, GPO, Validation, Migration, Plan, Rollback | Rien en phases 1 et 3 ; objets inactifs en phase 2 ; déplacements et activations en phases 4 et 5 | Lecture seule jusqu'à la phase 4 |
| 3. Durcissement sans tiering | Audit, Hardening, GPO, Validation, Plan | Paramètres de sécurité, attributs de comptes, ACL, GPO de durcissement | Audit |
| 4. Audit type PingCastle | Discovery, Inventory, Rules, Audit, Reporting | Rien | Lecture seule stricte |

Les cinq phases de la transformation correspondent chacune à une commande, dont le résultat alimente la suivante :

1. Audit et découverte : Invoke-ADSFAudit produit le snapshot et le rapport d'état initial.
2. Préparation : New-ADSFTierPlan -Stage Preparation crée les OU, les groupes vides et les GPO avec liens désactivés.
3. Règles de sécurité : Compare-ADSFTargetState liste les écarts, conflits, incompatibilités et objets concernés, sans rien appliquer.
4. Migration : Export-ADSFMigrationTemplate pré-remplit le CSV, Test-ADSFMigrationFile le valide, New-ADSFMigrationPlan produit le plan.
5. Bascule : Invoke-ADSFPlan applique par lots, puis Test-ADSFTierSeparation contrôle les droits effectifs et la séparation des tiers.

Exigences transverses du cahier des charges et mécanisme qui les porte :

| Exigence | Mécanisme |
| --- | --- |
| Aucun changement sans validation | Plan approuvé (statut + empreinte SHA-256 du plan) exigé par Invoke-ADSFPlan |
| Lecture seule pour l'audit | Modules de collecte et d'analyse sans aucune cmdlet d'écriture, vérifié par un test statique |
| WhatIf ou simulation | SupportsShouldProcess et ConfirmImpact High sur chaque fonction d'écriture ; mode Simulation sur les plans |
| Journalisation et traçabilité | Journal JSONL par exécution, journal d'événements Windows, identifiants RunId, PlanId, OpId, RuleId |
| Gestion des erreurs | Erreurs typées avec code ADSF, arrêt du lot à la première erreur d'écriture |
| Prérequis et droits | Test-ADSFPrerequisite avant chaque opération : modules, versions, niveau fonctionnel, droits effectifs du compte, DC joignable |
| Détection des conflits | Comparaison état cible / état réel, et contrôle de dérive juste avant application |
| Sauvegarde et retour arrière | Sauvegarde des objets, ACL et GPO touchés ; opération inverse calculée pour chaque opération |
| Validation des CSV | Schéma de colonnes, contrôles d'identité par objectGUID, de cohérence de tier et de doublons |
| Compatibilité | Matrice de tests PowerShell 5.1 / 7 × Windows Server 2016 à 2025 × OS français et anglais |
| Documentation des paramètres | Chaque règle et chaque paramètre de GPO référence une fiche du catalogue ; fiches générées automatiquement |
| Ne jamais appliquer aveuglément | Chaque remédiation déclare ses risques et ses prérequis d'observation (par exemple, journaux NTLM ou RC4 sans événement bloquant) |

## Fonctionnalités manquantes ou à préciser

Le cahier des charges couvre l'annuaire lui-même mais pas les équivalents Tier 0 hors annuaire, ni les chemins de contrôle transitifs, ni les évolutions de protocoles imposées par Microsoft en 2026. Les manques ci-dessous sont classés par impact sur l'architecture.

| Manque | Pourquoi c'est structurant | Module |
| --- | --- | --- |
| Chemins de contrôle transitifs | « Contrôle des droits effectifs » exige un graphe : qui peut, de proche en proche (ACL, propriétaire, appartenance, GPO, délégation), prendre le contrôle d'un objet Tier 0. L'ANSSI en fait un concept clé de la remédiation du Tier 0. | Validation, Audit |
| Équivalents Tier 0 hors AD | Le modèle Microsoft de 2026 classe en Tier 0 Entra Connect, AD FS, AD CS, et les outils qui administrent le Tier 0 (sauvegarde, supervision, hyperviseurs, EDR). Il faut les inventorier et les classer. | Discovery, Tiering |
| AD CS (PKI) | Vecteur majeur d'élévation de privilèges : modèles de certificats permissifs, ACL de l'autorité, inscription web en HTTP, magasin NTAuth. | Audit (catégorie PKI) |
| Retrait de RC4 dans Kerberos | Depuis la mise à jour d'avril 2026, les DC supposent AES seul pour les comptes sans msDS-SupportedEncryptionTypes explicite ; le retour arrière par registre a disparu en juillet 2026 (CVE-2026-20833). L'audit doit repérer les comptes sans clés AES et les événements KDCSVC 201 à 209. | Audit, Hardening |
| Fin de NTLM | NTLMv1 est retiré de Windows Server 2025 ; le blocage par défaut de l'authentification unique NTLMv1 était annoncé pour octobre 2026 ; NTLM sera désactivé par défaut dans la prochaine version de Windows Server. Une restriction NTLM n'est proposée qu'après une période d'observation des journaux. | Audit, Hardening |
| Signature et liaison de canal LDAP | Les nouveaux déploiements Windows Server 2025 exigent la signature LDAP par défaut. L'audit doit collecter les événements 2886 à 2889 avant toute exigence. | Audit, Hardening |
| Windows LAPS | Chiffrement des mots de passe possible seulement au niveau fonctionnel 2016 ; un groupe de déchiffrement par tier. | Tiering, GPO, Audit |
| dMSA et BadSuccessor | Sur un domaine avec un DC 2025, le droit de créer des objets dans une OU suffisait à usurper n'importe quel compte (CVE-2025-53779, corrigée en août 2025). Le droit CreateChild sur les OU devient un contrôle d'ACL à part entière. | Audit (catégorie ACL) |
| Mécanismes de cloisonnement Kerberos | Protected Users, silos et stratégies d'authentification, attribut « compte sensible et non délégable » : ils complètent les GPO de refus d'ouverture de session, qui ne bloquent pas tout. | Tiering |
| Postes d'administration (PAW) | Chaque tier a besoin d'un poste d'administration du même tier ; un serveur de rebond qui touche un DC est un actif Tier 0. Il faut des OU, GPO et contrôles dédiés. | Tiering, GPO |
| Création des comptes admin séparés | Passer au tiering suppose de créer pour chaque administrateur un compte par tier, distinct de son compte bureautique. Le CSV de migration doit pouvoir le demander. | Migration |
| Contrôles classiques non listés | Âge du mot de passe krbtgt et procédure de double réinitialisation, AdminSDHolder et adminCount orphelins, SIDHistory, droits de réplication (DCSync) hors DC, Pre-Windows 2000 Compatible Access, ms-DS-MachineAccountQuota, dsHeuristics, mots de passe GPP (cpassword), msDS-KeyCredentialLink, délégation contrainte par ressource, service Spouleur sur les DC, corbeille AD. | Audit |
| Gestion des exceptions | Une dérogation doit avoir un périmètre, un propriétaire, une justification et une date d'expiration ; expirée, elle redevient un écart. | Rules |
| Surveillance continue | « Contrôler continuellement » suppose des audits planifiés, une comparaison avec un snapshot de référence et des rapports d'écarts. | Audit, Reporting |
| AD en français | Les groupes intégrés portent des noms localisés (« Admins du domaine »). Toute résolution se fait par SID ou RID, jamais par nom. | Core |
| Sécurité du framework lui-même | Les rapports décrivent les faiblesses de l'AD : dossier de sortie restreint, code signé (Authenticode), empreinte du catalogue de règles, aucun secret dans les journaux, opérations Tier 0 lancées depuis un poste Tier 0. | Core, Logging |
| Limites du retour arrière | Certaines opérations sont irréversibles : niveau fonctionnel, extension de schéma LAPS, réinitialisation krbtgt, mots de passe. Elles exigent une sauvegarde de l'AD récente et une approbation spécifique. | Plan, Rollback |
| Usage réel des comptes de service | Classer un compte de service dans un tier, ou le migrer vers un gMSA, suppose de savoir où il ouvre une session et pour quel service. ADSF le reconstitue à partir des événements 4624 de type 4 (tâche) et 5 (service) et, au niveau hôte, des services et tâches planifiées. | Inventory, Migration |

Pourquoi ne pas réutiliser le module Microsoft : le projet ActiveDirectoryTierModel publié en 2026 exige PowerShell 7 et un OS et un AD en anglais (en-US), ce qui exclut votre cible 5.1 et les AD francisés. ADSF reprend son découpage des tiers et sa pratique de livrer la GPO de restriction avec un lien désactivé, sans en dépendre ([guide de déploiement Microsoft](https://microsoft.github.io/ActiveDirectoryTierModel/quick-deployment-guide/)).

## Extensions intégrées au périmètre

Les quatre manques prioritaires entrent dans le périmètre de la V1 (décision du 21 novembre 2026). Ils apportent une catégorie PKI complète, un graphe de contrôle partagé par l'audit et la validation, la détection des équivalents Tier 0 et un inventaire des dépendances RC4 et NTLM ; le lot 3 est scindé en deux pour les absorber.

### PKI (AD CS)

- Inventaire, avec un simple compte du domaine : autorités de certification (objets de CN=Enrollment Services), modèles publiés et leurs ACL, magasin NTAuth, conteneurs de CN=Public Key Services.
- Détection des 16 classes d'escalade ESC1 à ESC16 répertoriées par la communauté depuis les travaux de SpecterOps (2021), chacune devenant une règle ADSF-PKI-\<NNN> de nature BonnePratique, liée à sa source primaire. Exemples : modèle d'authentification où le demandeur fournit le sujet, ACL modifiables sur un modèle ou sur l'autorité, drapeau EDITF\_ATTRIBUTESUBJECTALTNAME2, inscription web en HTTP exposée au relais NTLM, extension de sécurité SID désactivée sur l'autorité.
- Liaison forte des certificats (KB5014754) : appliquée par défaut depuis février 2025, sans mode de compatibilité depuis le 9 septembre 2025. ADSF vérifie l'état effectif sur chaque DC et relève les événements Kdcsvc 39 (certificat refusé faute de liaison forte).
- Niveau hôte, optionnel : drapeaux et extensions désactivées dans le registre de l'autorité, interfaces web d'inscription, journaux de l'autorité.
- Classement : chaque serveur d'autorité est un actif Tier 0, placé dans Tier0\\Serveurs et administré par T0-R-AdminsPKI.
- Remédiation : plans pour les ACL des modèles et de l'autorité. Les changements de modèles ou de drapeaux de l'autorité peuvent interrompre l'émission de certificats : criticité Critique, et simulation obligatoire listant les modèles et demandeurs touchés.

### Serveurs Tier 0 hors AD

L'annuaire ne dit pas directement quel serveur est un équivalent Tier 0, mais il en porte des indices. ADSF en tire une liste de candidats à confirmer, complétée par une déclaration manuelle.

| Service | Indice dans l'AD |
| --- | --- |
| AD CS | Objets de CN=Enrollment Services et nom DNS du serveur |
| Entra Connect | Comptes MSOL\_\* du connecteur AD DS ; compte ordinateur AZUREADSSOACC (authentification unique transparente) |
| Entra Cloud Sync | gMSA provAgentgMSA |
| AD FS | Conteneur de clés CN=ADFS,CN=Microsoft,CN=Program Data et compte de service qui y accède |
| Configuration Manager | Conteneur CN=System Management et serveurs de site qui le contrôlent |
| Exchange | Groupes Exchange Windows Permissions et Exchange Trusted Subsystem, et leurs droits sur la racine du domaine |
| Tout autre principal | Chemin vers le Tier 0 révélé par le graphe de contrôle |

- Déclaration manuelle dans le fichier Tier0Assets du client (`Tier0AssetsPath` du profil, schéma `Tier0Assets`) pour ce que l'AD ne révèle pas : hyperviseurs des DC, sauvegarde, supervision, EDR, coffres de mots de passe, que le modèle Microsoft classe aussi en Tier 0.
- Contrôles : actif Tier 0 hors de Tier0\\Serveurs ; GPO appliquées modifiables par une identité non T0 ; délégation non contrainte ; administrateurs locaux hors T0 (niveau hôte) ; ancienneté de la clé Kerberos d'AZUREADSSOACC ; droits de réplication du compte de synchronisation, légitimes mais à porter en dérogation et à traiter comme un secret Tier 0.
- Migration : déplacement vers Tier0\\Serveurs par un plan dédié de criticité Critique, puisque les GPO appliquées au serveur changent.

### Chemins de contrôle vers le Tier 0

ADSF construit, à partir du snapshot, un graphe dont les nœuds sont les comptes, groupes, ordinateurs, gMSA, OU, GPO et objets sensibles (domaine, AdminSDHolder, modèles et autorités PKI). Une arête signifie « peut prendre le contrôle de ».

| Arête | Origine |
| --- | --- |
| Appartenance | Membre direct ou imbriqué d'un groupe |
| Propriétaire | Propriétaire de l'objet, donc capable de réécrire son ACL |
| Contrôle total ou des droits | GenericAll, GenericWrite, WriteDacl, WriteOwner |
| Écriture d'attribut sensible | member, servicePrincipalName, msDS-KeyCredentialLink, msDS-AllowedToActOnBehalfOfOtherIdentity, gPLink |
| Droit étendu | Réinitialisation de mot de passe, réplication des secrets (DCSync) |
| Création d'objets | CreateChild sur une OU (dMSA) |
| GPO | Droit de modifier une GPO liée au-dessus de l'objet |
| Délégation | Non contrainte, contrainte ou par ressource vers un actif Tier 0 |
| PKI | Inscription sur un modèle vulnérable, gestion de l'autorité |
| Administrateur local | Seulement avec la collecte niveau hôte |

- Calcul : parcours à rebours depuis les cibles Tier 0 (groupes privilégiés résolus par SID, DC, AdminSDHolder, objet domaine, GPO liées aux DC, actifs Tier 0 déclarés). Tout principal non Tier 0 qui atteint une cible donne un constat Critique, avec le chemin le plus court comme preuve.
- Bruit : les ACE identiques au descripteur par défaut du schéma et les principaux attendus (SYSTEM, contrôleurs de domaine, groupes T0) sont filtrés.
- Performance sous PowerShell 5.1 : dictionnaires indexés par SID et GUID, seules les ACE à droits dangereux sont conservées ; le temps de calcul est mesuré au labo sur un AD peuplé et l'objectif fixé au lot 3a.
- Usages : constats de la catégorie ACL ; Test-ADSFTierSeparation après migration (aucun chemin de T1 ou T2 vers T0) ; export JSON du graphe.
- Mise en œuvre (lot 3a, version 0.4.0) : le graphe vit dans ADSF.Rules (`Private/Graph.ps1`), car les règles ACL et HYB en ont besoin ; `Get-ADSFControlPath` y est publique, et ADSF.Validation la réutilisera. Le graphe est calculé une fois par évaluation (cache de l'index). Chaque audit écrit `graph.json` (actifs Tier 0, chemins, nœuds et arcs utiles) et `paths.csv` (un chemin par identité d'entrée), hachés dans le manifeste de l'audit ; la page HTML affiche les 200 chemins les plus courts.
- Limites connues au lot 3a : le blocage d'héritage des GPO est ignoré (sur-approximation), les ACL du SYSVOL ne sont pas lues, un refus n'annule que l'autorisation du même SID, l'écriture de gPLink n'est pas une arête (elle suppose une GPO déjà contrôlée). La collecte ne garde que les ACE à droits dangereux ; l'option des ACL complètes (`-FullAcl`) est reportée.

### Retrait de RC4 et fin de NTLM

Pour RC4, Microsoft a déjà basculé les DC en AES par défaut (avril 2026, sans retour arrière par registre depuis juillet 2026) : ADSF cherche ce qui dépend encore de RC4 et ce qui l'a réactivé explicitement. Pour NTLM, l'objectif est un inventaire des dépendances avant la désactivation par défaut annoncée pour la prochaine version de Windows Server.

| Contrôle | Source |
| --- | --- |
| Comptes dont msDS-SupportedEncryptionTypes inclut RC4 ou DES (réactivation explicite, à porter en dérogation) | Annuaire |
| Comptes à SPN sans clés AES (mot de passe antérieur au passage du domaine au niveau 2008) | Annuaire |
| Valeur DefaultDomainSupportedEncTypes sur chaque DC | Niveau hôte |
| Événements KDCSVC 201 à 209 ; événements 4769 avec un chiffrement 0x17 (RC4) | Journaux des DC |
| Audit NTLM : événements 8001 à 8004 du journal Microsoft-Windows-NTLM/Operational | Journaux des DC et serveurs |
| Audit NTLM enrichi : événements 4020 à 4033 (KB5064479, Windows 11 24H2 et Windows Server 2019 ou ultérieur) | Journaux des DC, serveurs et postes |
| Ouvertures de session 4624 avec le paquet NTLM et sa version | Journaux des serveurs |

- Produit : un inventaire des dépendances (compte, poste source, serveur cible, version, volume, dernière occurrence) pour NTLM et pour RC4, exportable en CSV pour les responsables d'application.
- Remédiation NTLM par paliers, jamais sans données : GPO d'audit, observation (30 jours par défaut), exceptions par serveur, puis restriction progressive (NTLMv1 bloqué, serveurs ciblés, domaine).
- Remédiation RC4 : AES explicite sur les comptes de service, puis réinitialisation du mot de passe, irréversible et coordonnée avec le responsable de l'application ; migration vers un gMSA proposée quand c'est possible.
- Ces contrôles s'appuient sur la collecte niveau hôte ou les journaux ; sans eux, ils remontent NotEvaluated avec leur cause.

Sources : [KB5014754](https://support.microsoft.com/help/5014754), [techniques ESC1 à ESC16 (SpecterOps)](https://docs.specterops.io/ghostpack-docs/Certify.wik-mdx/4-escalation-techniques), [audit NTLM 8001 à 8004](https://technet.microsoft.com/en-us/library/jj865682.aspx), [audit NTLM enrichi (KB5064479)](https://support.microsoft.com/help/5064479).

## Extensions décidées le 22 novembre 2026

Cinq extensions entrent aussi dans le framework de base. Leur partie en lecture seule forme un nouveau lot 3c ; leur partie qui modifie l'annuaire rejoint les lots 6 et 7, et passe donc par un plan approuvé, comme toute écriture.

| Extension | Lecture seule (lot 3c) | Écriture | Modules |
| --- | --- | --- | --- |
| Évaluation de compromission | Catégorie COMP : SIDHistory suspect, AdminSDHolder modifié, msDS-KeyCredentialLink ajouté, tâches planifiées dans les GPO, chronologie des modifications tirée des métadonnées de réplication | Aucune | Rules, Audit, Reporting |
| Comptes de service | Catégorie SVC : inventaire des comptes de service et de leurs usages réels (services, tâches planifiées, pools IIS), dépendances RC4 et NTLM associées | Migration vers les gMSA, avec retour arrière (lot 7) | Inventory, Migration |
| Isolation entre tiers | Aucune | Tests réseau et d'authentification depuis chaque tier : ports d'administration du Tier 0 joignables, connexion d'un admin T0 refusée hors Tier 0 (lot 7, mode Vérification) | Validation |
| Préparation à la restauration de forêt | Catégorie REC : âge et isolement des sauvegardes des DC, exposition de l'infrastructure de sauvegarde ; plan de restauration de forêt propre au client | Aucune | Rules, Reporting |
| Journalisation et détection | Extension de la catégorie AUDIT : stratégie d'audit avancée des DC, taille et rétention des journaux, événements nécessaires à la détection des attaques AD connues | Activation de la journalisation de sécurité des DC par GPO, comptes leurres facultatifs (lot 6) | Rules, Hardening, GPO |

À trancher au moment de ces lots :

- Activation des journaux : volume généré et taille des journaux à dimensionner avec le client ; les paramètres proposés citent leur source (Microsoft, ANSSI, CIS) sans les présenter comme une obligation.
- Tests d'isolation : sondage réseau depuis les machines du client, susceptible de déclencher ses outils de détection ; autorisation écrite distincte dans la fiche de mission, comme pour l'audit des mots de passe.
- Comptes leurres : objets créés dans l'AD du client, à décider avec lui, listés dans le bilan de fin de mission pour être conservés ou supprimés.
- Compromission : un indice de compromission active n'est pas un constat de configuration ; le framework signale alors qu'il faut suspendre l'audit et prévenir le client selon la procédure prévue au contrat.

## Principes d'architecture

Douze règles de conception s'appliquent à tous les modules ; un module qui en enfreint une ne passe pas la revue.

1. Séparer collecte, analyse et action. La collecte produit un snapshot horodaté et haché ; les règles sont des fonctions pures qui lisent ce snapshot ; les actions produisent des plans.
2. Un seul chemin d'écriture. Les modules d'action déclarent des types d'opération (OU.Create, Group.AddMember, Gpo.Link…) ; seul ADSF.Plan les exécute, en les entourant de la vérification des préconditions, de la sauvegarde, du journal et du contrôle après coup.
3. Lecture seule par construction. Discovery, Inventory, Rules, Audit et Validation ne contiennent aucune cmdlet Set-, New-, Remove-, Add-, Move- ou Rename- ; un test statique sur l'arbre syntaxique (AST) le vérifie à chaque build.
4. Idempotence. Chaque opération compare l'état réel à l'état visé avant d'agir ; rejouer un plan déjà appliqué ne change rien.
5. Identifiants stables. Groupes intégrés résolus par SID ou RID, objets suivis par objectGUID, jamais par nom ni par DN seul.
6. Un DC de référence par exécution. Tous les appels portent -Server ; les écritures visent l'émulateur PDC, pour éviter de lire un état que la réplication n'a pas encore propagé.
7. Syntaxe 5.1, objets simples. Pas de classes PowerShell échangées entre modules (elles ne s'exportent pas proprement) : des PSCustomObject typés par PSTypeName et validés par schéma.
8. Dégradation explicite. Une collecte impossible (droit manquant, DC injoignable) donne le statut NotEvaluated avec sa cause, jamais un faux « conforme ».
9. Deux niveaux de collecte. Le niveau annuaire (LDAP, SYSVOL) fonctionne avec un compte du domaine sans privilège ; le niveau hôte (registre et services des DC, journaux d'événements) est optionnel et exige des droits Tier 0. Sans lui, les paramètres des DC sont déduits des GPO qui s'y appliquent. À défaut d'accès distant, ADSF lit aussi des exports d'événements fournis par l'exploitation (fichiers EVTX, ou CSV issus d'un SIEM ou d'un collecteur WEF).
10. Accès natif à l'annuaire. Module ActiveDirectory (ADWS) par défaut ; System.DirectoryServices pour les collectes volumineuses (ACL de tous les objets, appartenances), sans dépendance externe.
11. Référentiels distincts. Une règle cite chaque source séparément avec sa nature (recommandation, exigence, bonne pratique) ; une règle propre au framework est étiquetée ADSF, jamais présentée comme officielle.
12. Rien de sensible hors du périmètre. Identifiants passés en PSCredential uniquement, journaux nettoyés des secrets, sorties rangées par client et par mission, purgées à l'échéance de la mission (chiffrement au repos dans une version ultérieure).

## Architecture modulaire

&#91;embedded content: architecture · 17 modules en 5 couches\]

Les dépendances descendent toujours : un module n'appelle que les couches situées sous la sienne. Les modules de la couche Changement déclarent des types d'opération ; ADSF.Plan est le seul à les exécuter. Pour éviter toute dépendance circulaire, le modèle de plan (construction, sérialisation, empreinte) vit dans ADSF.Core ; ADSF.Plan n'est que le moteur d'exécution et s'appuie sur ADSF.Rollback pour les sauvegardes.

| Module | Responsabilité | Fonctions publiques (exemples) | Écrit dans l'AD |
| --- | --- | --- | --- |
| ADSF.Core | Contexte d'exécution (RunId, DC cible, profil), résolution par SID, prérequis, modèle de plan, profils d'exécution, fiche de mission, contrôle d'intégrité | New-ADSFContext, Test-ADSFPrerequisite, Resolve-ADSFWellKnownPrincipal, New-ADSFPlan, Enter-ADSFMission, Exit-ADSFMission, Close-ADSFMission | Non |
| ADSF.Logging | Journal JSONL chaîné, journal d'événements Windows, nettoyage des secrets, erreurs typées | Write-ADSFLog, Get-ADSFLog | Non |
| ADSF.Configuration | Chargement et validation des .psd1, profils, conventions de nommage | Get-ADSFConfiguration, Test-ADSFConfiguration | Non |
| ADSF.Discovery | Forêt, domaines, DC, niveaux fonctionnels, FSMO, sites, approbations, schéma | Get-ADSFTopology | Non |
| ADSF.Inventory | Collecte des objets, ACL, GPO et SYSVOL ; écriture du snapshot | New-ADSFSnapshot, Import-ADSFSnapshot | Non |
| ADSF.Rules | Catalogue, évaluation, dérogations, scores, graphe des chemins de contrôle | Get-ADSFRule, Invoke-ADSFRuleEvaluation, Get-ADSFControlPath | Non |
| ADSF.Audit | Orchestration collecte et évaluation, comparaison de snapshots | Invoke-ADSFAudit, Compare-ADSFSnapshot | Non |
| ADSF.Validation | État cible contre état réel, conflits, séparation des tiers (réutilise le graphe d'ADSF.Rules) | Compare-ADSFTargetState, Test-ADSFTierSeparation | Non |
| ADSF.Tiering | Modèle de tiering traduit en plans : OU, groupes, délégations, silos | New-ADSFTierPlan | Via ADSF.Plan |
| ADSF.GPO | GPO depuis gabarits, import de baselines, liens, documentation | New-ADSFGpoPlan, Export-ADSFGpoDocumentation | Via ADSF.Plan |
| ADSF.Hardening | Constats traduits en plans de remédiation, cinq modes | Invoke-ADSFHardening, New-ADSFRemediationPlan | Via ADSF.Plan |
| ADSF.Migration | CSV : export pré-rempli, validation, plan | Export-ADSFMigrationTemplate, Test-ADSFMigrationFile, New-ADSFMigrationPlan | Via ADSF.Plan |
| ADSF.Bootstrap | Promotion de la première forêt (optionnel) | New-ADSFForestPlan | Via ADSF.Plan |
| ADSF.Plan | Approbation, exécution, vérification et journal de chaque opération | Approve-ADSFPlan, Invoke-ADSFPlan, Get-ADSFPlanStatus | Oui, seul |
| ADSF.Rollback | Sauvegarde avant changement, plans inverses | Backup-ADSFPlanScope, New-ADSFRollbackPlan | Via ADSF.Plan |
| ADSF.Reporting | Rapport HTML autonome, CSV, JSON, rapports d'écarts | Export-ADSFReport | Non |
| ADSF.Console | Menu principal et assistants pas à pas | Start-ADSecFramework | Non |

## Arborescence du dépôt

Chaque module est un module PowerShell autonome (manifeste .psd1, une fonction par fichier, Public/ et Private/ séparés) ; un méta-module racine les charge dans l'ordre des couches. Les dépendances sont déclarées dans RequiredModules, ce qui rend la règle des couches vérifiable.

```text
ADSecFramework/
├── ADSecFramework.psd1              méta-module : version globale, NestedModules
├── ADSecFramework.psm1
├── Start-ADSecFramework.ps1          point d'entrée console
├── Modules/
│   ├── ADSF.Core/
│   │   ├── ADSF.Core.psd1
│   │   ├── ADSF.Core.psm1            charge Private/ puis Public/
│   │   ├── Public/                   une fonction exportée par fichier
│   │   ├── Private/
│   │   ├── fr-FR/                    aide about_ et chaînes localisées
│   │   └── en-US/
│   └── ADSF.<Module>/                même structure pour les 17 modules
├── Config/
│   ├── ADSF.Settings.psd1            paramètres globaux
│   ├── TierModel.Default.psd1        OU, groupes, délégations, GPO, silos
│   ├── Profiles/Exemple.psd1         un profil par environnement
│   └── Schemas/                      schémas JSON : snapshot, finding, plan, journal
├── Rules/
│   ├── Catalog/<CAT>/ADSF-<CAT>-<NNN>.psd1   métadonnées d'une règle
│   └── Detections/<CAT>.ps1          fonctions de détection par catégorie
├── Templates/
│   ├── GPO/<Nom-GPO>/Definition.psd1 définition et paramètres d'une GPO
│   ├── Reports/                      gabarit HTML et CSS embarqués
│   └── CSV/                          Migration-Utilisateurs.csv, Migration-Groupes.csv
├── Tests/
│   ├── Unit/                         Pester 5, cmdlets AD simulées
│   ├── Rules/                        chaque règle contre des snapshots de test
│   ├── Static/                       PSScriptAnalyzer, contrôle lecture seule par AST
│   ├── Integration/                  scénarios en laboratoire
│   ├── Fixtures/Snapshots/           snapshots JSON anonymisés
│   └── Lab/                          scripts de labo, refusent toute forêt non marquée labo
├── Docs/                             guide d'administration, fiches règles générées, décisions (ADR)
└── Build/                            build, signature Authenticode, réglages PSScriptAnalyzer
```

Les données produites ne vivent jamais dans le dépôt : %ProgramData%\\ADSecFramework\\\<Client>\\\<Mission> contient Snapshots, Reports, Plans, Backups et Logs, chacun rangé par date puis par identifiant d'exécution.

## Modèles de données et fichiers de configuration

Neuf formats circulent entre les modules ; chacun a un schéma versionné dans Config/Schemas, et tout fichier est validé avant d'être lu.

| Fichier | Format | Écrit par | Lu par | Contenu |
| --- | --- | --- | --- | --- |
| ADSF.Settings.psd1 | .psd1 | administrateur | Configuration | Chemins de sortie, niveau et rétention des journaux, langue des rapports, modules optionnels autorisés |
| Profiles/\<nom>.psd1 | .psd1 | administrateur | tous | Fiche de mission, domaine, DC préféré, seuils (inactivité 90 jours par défaut, âge du mot de passe krbtgt et des comptes admin), conventions de nommage |
| TierModel.\<nom>.psd1 | .psd1 | administrateur | Tiering, GPO, Validation | Arbre d'OU, groupes, appartenances, modèles d'ACE de délégation, GPO par OU, silos |
| Exceptions.psd1 | .psd1 | administrateur | Rules | Par dérogation : RuleId, périmètre (SID, GUID ou \*), justification, propriétaire, approbateur, date d'expiration (12 mois au plus) |
| Snapshot | dossier de fichiers NDJSON + manifest.json | Inventory | Rules, Validation, Reporting | Une collection par fichier (users, groups, computers, gpos, acls…), un objet par ligne ; le manifeste porte la version de schéma, la date, le DC source, le compte utilisé et l'empreinte SHA-256 de chaque fichier |
| Finding | JSON | Rules | Reporting, Hardening | RuleId, statut, objets concernés, preuves, points, dérogation appliquée |
| Plan | JSON | Tiering, GPO, Hardening, Migration, Bootstrap | Plan, Rollback | Lots d'opérations ordonnées, avec préconditions, état attendu, opération inverse et risque ; statut et approbation |
| Journal | JSONL | Logging | Reporting, Rollback | Un événement par ligne (schéma en section Sécurité d'exécution) |
| CSV de migration | CSV, séparateur ; , UTF-8 avec BOM | Export-ADSFMigrationTemplate, puis administrateur | Migration | Une ligne par action sur un compte ou un groupe |

Le snapshot est en NDJSON parce que ConvertTo-Json sous PowerShell 5.1 est lent et limité en profondeur sur des centaines de milliers d'objets ; écrire un objet par ligne via un StreamWriter garde la mémoire constante et permet une lecture partielle. Le séparateur ; et le BOM UTF-8 permettent d'ouvrir le CSV directement dans un Excel français.

Exemple d'opération dans un plan :

```json
{
  "SchemaVersion": "1.0",
  "PlanId": "PLN-20261121-0001",
  "Kind": "TierPreparation",
  "Domain": "corp.exemple.fr",
  "TargetDC": "DC01.corp.exemple.fr",
  "SnapshotId": "SNP-20261121-0930",
  "Status": "Draft",
  "Approval": { "By": null, "At": null, "PlanSha256": null },
  "Batches": [
    {
      "BatchId": 1,
      "Operations": [
        {
          "OpId": "OP-0001",
          "Type": "OU.Create",
          "Target": { "ParentDN": "DC=corp,DC=exemple,DC=fr", "Name": "Tier0" },
          "Precondition": { "Exists": false },
          "Expected": { "ProtectedFromAccidentalDeletion": true },
          "Inverse": { "Type": "OU.Remove", "OnlyIfCreatedByPlan": true, "OnlyIfEmpty": true },
          "Risk": "Low",
          "RuleIds": [ "ADSF-TIER-001" ]
        }
      ]
    }
  ]
}
```

Colonnes du CSV de migration des comptes (le CSV des groupes reprend Identifiant, ObjectGUID, OUActuelle, OUCible, Tier, Action, Lot, StatutValidation et Commentaire) :

| Colonne | Obligatoire | Valeurs | Contrôle |
| --- | --- | --- | --- |
| Identifiant | oui | sAMAccountName | Existe dans l'AD, sauf pour CreerCompteAdmin |
| ObjectGUID | oui, sauf création | GUID pré-rempli par l'export | Correspond à l'identifiant ; protège contre un renommage entre export et application |
| Nom, Prenom | non | texte | Informatif ; un écart avec l'AD est signalé |
| OUActuelle | oui, sauf création | DN | Égale à l'OU réelle au moment du plan, sinon dérive |
| OUCible | oui | DN | Existe dans le modèle de tiering et correspond au tier |
| GroupesActuels | non | noms séparés par \| | Informatif, comparé à l'AD |
| GroupesCibles | non | noms séparés par \| | Existent ; un groupe privilégié intégré (RID 512, 518, 519, opérateurs…) est refusé |
| Tier | oui | 0, 1, 2 ou U (utilisateur standard) | Cohérent avec TypeCompte et OUCible |
| TypeCompte | oui | Utilisateur, AdminT0, AdminT1, AdminT2, Service, Technique | Un compte appartient à un seul tier |
| Action | oui | Deplacer, AjouterGroupe, RetirerGroupe, CreerCompteAdmin, Desactiver | Autorisée pour ce TypeCompte |
| Lot | oui | entier | Ordonne les vagues de migration |
| StatutValidation | oui | AValider, Valide, Refuse ; l'outil écrit ensuite Applique, Erreur ou Restaure | Seules les lignes Valide entrent dans un plan |
| Commentaire | non | texte | Recopié dans le journal |

L'outil n'écrase jamais le CSV fourni : il écrit les statuts d'exécution dans une copie suffixée par l'identifiant du plan.

## Catalogue de règles, référentiels et scoring

Chaque règle est un fichier de métadonnées .psd1 relié à une fonction de détection. Le score global de risque, de 0 (aucun écart) à 100, est celui de la catégorie la plus exposée : un seul chemin critique suffit à compromettre le domaine, une moyenne le masquerait.

### Fiche de règle

Les onze attributs demandés par le cahier des charges deviennent des clés du fichier ; le statut de conformité n'y figure pas, il est calculé à chaque audit.

```powershell
@{
    Id                = 'ADSF-KRB-004'
    Version           = '1.0'
    Name              = 'Comptes de service sans clés AES'
    Category          = 'KRB'
    Severity          = 'High'          # Critical, High, Medium, Low, Info
    Points            = 15
    Description       = 'Comptes portant un SPN sans AES dans msDS-SupportedEncryptionTypes, ou dont le mot de passe date d''avant le niveau fonctionnel 2008.'
    References        = @(
        @{ Source = 'Microsoft'; Id = 'KB5073381 (CVE-2026-20833)'; Nature = 'AvisEditeur'
           Url = 'https://support.microsoft.com/topic/1ebcda33-720a-4da8-93c1-b0496e1910dc' }
    )
    Applicability     = @{ MinDomainLevel = '2012R2'; Modes = @('Audit', 'Hardening') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFKrbServiceAccountAesKey' }
    Remediation       = @{ Type = 'Plan'; Function = 'New-ADSFKrbAesRemediationPlan'
                           Manual = 'Renseigner AES dans msDS-SupportedEncryptionTypes puis réinitialiser le mot de passe du compte.' }
    Risks             = 'Une application qui n''accepte que RC4 cesse de s''authentifier.'
    Prerequisites     = 'Aucun événement KDCSVC 201 à 209 inexpliqué sur la période d''observation.'
    ExceptionsAllowed = $true
}
```

Identifiant : ADSF-\<CAT>-\<NNN>, stable à vie ; une règle retirée garde son identifiant, marqué Deprecated. Statuts possibles : Compliant, NonCompliant, NotApplicable, NotEvaluated (avec la cause), Exception (avec la dérogation et sa date d'expiration).

Chaque règle indique aussi les techniques MITRE ATT&CK qu'elle couvre (par exemple T1558.003 pour le Kerberoasting), pour que le SOC relie les constats d'audit à ses détections.

### Référentiels

La nature de chaque référence est stockée à part : Recommandation, AvisEditeur, BonnePratique (règle propre à ADSF) ou ExigenceReglementaire. Cette dernière valeur n'est utilisée que si un texte l'impose dans votre contexte ; aucune règle ne la porte par défaut.

| Référentiel | Version retenue | Nature | Ce que stocke le catalogue |
| --- | --- | --- | --- |
| [ANSSI-PA-099, administration sécurisée des SI reposant sur AD](https://messervices.cyber.gouv.fr/guides/recommandations-pour-ladministration-securisee-des-si-reposant-sur-ad) | v1.0 du 02/10/2023 | Recommandation | Numéro et intitulé de la recommandation (guide sous Licence Ouverte v2.0) |
| [ANSSI, points de contrôle Active Directory](https://cert.cyber.gouv.fr/uploads/ad_checklist.html) (CERTFR-2020-DUR-001, service ADS) | liste en ligne, évolutive | Point de contrôle, niveaux 1 à 5 | Identifiant du point et niveau, relevés sur la liste officielle |
| [ANSSI-PB-090, journalisation Windows en environnement AD](https://cyber.gouv.fr/sites/default/files/2022/01/anssi-guide-recommandations_securite_journalisation_systemes_microsoft_windows_environnement_active_directory.pdf) | 28/01/2022 | Recommandation | Politique d'audit cible des DC et serveurs |
| [ANSSI, remédiation du Tier 0 AD, volet technique](https://cyber.gouv.fr/sites/default/files/document/20231218_Volet_technique_cyberattaquesetremediation_a5_v1h.pdf) | décembre 2023 | Recommandation | Chemins de contrôle, cœur de confiance |
| [Microsoft Security Baseline Windows Server 2025](https://www.microsoft.com/en-us/download/details.aspx?id=55319) (Security Compliance Toolkit) | 2602 | Recommandation | Nom du paramètre et valeur recommandée ; baseline 2022 pour les serveurs 2022 |
| [Microsoft, tier model for AD DS](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/tier-model) | mai 2026, mis à jour en juillet 2026 | Recommandation | Classement des actifs et identités par tier |
| Microsoft, avis de sécurité (RC4, LDAP, NTLM) | KB5073381, KB4520412, avis NTLMv1 | AvisEditeur | Référence et calendrier d'application imposé par Microsoft |
| [CIS Microsoft Windows Server Benchmarks](https://www.cisecurity.org/insights/blog/cis-benchmarks-september-2026-update) | 2025 v2.1.0 ; 2022 v5.1.0 | Recommandation, profils L1 / L2, DC / serveur membre | Numéro, profil et intitulé court uniquement : le texte reste soumis à la licence CIS |
| ADSF | — | BonnePratique | Lien vers la source primaire (éditeur, chercheur) ; jamais présentée comme officielle |

La note technique ANSSI de 2014 (DAT-NT-17) n'est citée que lorsqu'aucun texte plus récent ne couvre le point.

### Scoring

Chaque catégorie reçoit un score de risque ; la règle en écart y ajoute ses points (par défaut Critical 40, High 15, Medium 5, Low 1, Info 0, modifiables règle par règle).

```latex
S_c = \min\Big(100,\ \sum_{r \in c,\ r\ \text{en écart}} p_r\Big) \qquad S_{global} = \max_c S_c
```

Le rapport affiche aussi un indice de conformité (règles conformes sur règles évaluées, hors NotApplicable) et un niveau ANSSI estimé : le niveau du point de contrôle ANSSI le plus bas encore en écart, calculé sur les seules règles rattachées à un point officiel. Il porte la mention « estimation ADSF » et n'est jamais présenté comme une note ADS de l'ANSSI.

Le rapport classe aussi les remédiations par gain de score et par risque d'application, pour faire ressortir les gains rapides, et trace l'évolution des scores d'un audit à l'autre à partir des snapshots conservés.

### Catégories et premiers contrôles

| Code | Catégorie | Exemples de contrôles |
| --- | --- | --- |
| PRIV | Comptes et groupes privilégiés | Membres de Domain, Enterprise et Schema Admins ; groupes opérateurs non vides ; DnsAdmins ; admins hors Protected Users ou délégables ; adminCount orphelins ; âge du mot de passe du compte RID 500 |
| ACC | Comptes | Inactifs ; mot de passe sans expiration ; PASSWD\_NOTREQD ; chiffrement réversible ; préauthentification Kerberos désactivée ; SIDHistory ; ms-DS-MachineAccountQuota ; Pre-Windows 2000 Compatible Access |
| KRB | Kerberos | Âge du mot de passe krbtgt ; délégation non contrainte hors DC ; délégation contrainte vers des services sensibles ; délégation par ressource sur des objets sensibles ; RC4 et comptes sans clés AES |
| NTLM | NTLM | LmCompatibilityLevel inférieur à 5 ; usage NTLMv1 ; audit NTLM absent |
| LDAP | LDAP | Signature non exigée ; liaison de canal non exigée ; accès anonyme via dsHeuristics |
| SMB | SMB | SMBv1 actif ; signature non exigée sur les DC et serveurs |
| DC | Contrôleurs de domaine | Version de Windows hors support ; Spouleur actif ; rôles ou logiciels non nécessaires ; gestion du compte DSRM |
| GPO | Stratégies de groupe | Non liées ; vides ; mots de passe GPP (cpassword) ; droits d'édition hors Tier 0 sur les GPO des DC et du Tier 0 ; incohérences entre AD et SYSVOL ; paramètres contradictoires |
| ACL | Permissions et délégations | Chemins de contrôle vers le Tier 0 ; droits DCSync hors DC ; ACL d'AdminSDHolder ; propriétaires des objets sensibles ; CreateChild sur les OU (dMSA) ; héritage bloqué |
| TRUST | Relations d'approbation | Filtrage SID désactivé ; délégation de TGT à travers une approbation de forêt ; approbations vers des domaines disparus |
| PKI | AD CS | Modèles où le demandeur fournit le sujet ; ACL des modèles et de l'autorité ; inscription web en HTTP ; magasin NTAuth |
| INFRA | Infrastructure | Niveaux fonctionnels ; erreurs et retard de réplication ; zones DNS à mises à jour non sécurisées ; sous-réseaux sans site ; corbeille AD ; dernière sauvegarde |
| AUDIT | Journalisation | Politique d'audit avancée des DC ; taille des journaux ; événements LDAP 2889 |
| LAPS | Windows LAPS | Couverture des postes et serveurs ; chiffrement ; lecteurs des mots de passe |
| TIER | Séparation des tiers | Comptes admin hors de leur OU ; imbrications entre tiers ; GPO de restriction absentes ou non liées ; connexions d'un compte Tier 0 sur un actif Tier 1 ou 2 (niveau hôte) |
| HYB | Hybride | Serveur Entra Connect hors Tier 0 ; droits du compte de synchronisation |

## Modèle de tiering cible

Le modèle par défaut place chaque tier dans sa propre OU de premier niveau, sépare les personnes (groupes de rôle) des droits (groupes de délégation), et livre toutes les GPO avec un lien désactivé. Tous les noms sont modifiables dans TierModel.\<nom>.psd1 ; les valeurs par défaut sont sans accent ni espace pour éviter les erreurs d'encodage dans les CSV et les filtres LDAP.

### Unités d'organisation

| OU | Contenu | Tier | GPO préparées | Droits délégués à |
| --- | --- | --- | --- | --- |
| Tier0\\Comptes, Groupes, ComptesService, ComptesTechniques | Comptes admin T0 nominatifs, groupes T0, gMSA et comptes techniques des actifs T0 | 0 | — | T0-R-AdminsAD |
| Tier0\\Serveurs | AD CS, Entra Connect, AD FS, sauvegarde et supervision du Tier 0 | 0 | ADSF-T0-RestrictionsConnexion, ADSF-T0-Serveurs-Base, ADSF-LAPS-T0 | T0-R-AdminsServeursT0 |
| Tier0\\PAW | Postes d'administration Tier 0 | 0 | ADSF-T0-PAW, ADSF-T0-RestrictionsConnexion | T0-R-AdminsAD |
| Domain Controllers (OU par défaut, jamais déplacée) | Contrôleurs de domaine | 0 | ADSF-DC-Durcissement, ADSF-Audit-DC, ADSF-T0-RestrictionsConnexion | T0-R-AdminsAD |
| Tier1\\Comptes, Groupes, ComptesService, ComptesTechniques | Comptes admin T1, groupes T1, comptes de service des serveurs | 1 | — | T0-R-AdminsAD |
| Tier1\\Serveurs (une sous-OU par rôle) | Serveurs membres | 1 | ADSF-T1-RestrictionsConnexion, ADSF-T1-Serveurs-Base, ADSF-Audit-Serveurs, ADSF-LAPS-T1 | T1-D-Serveurs-Gestion |
| Tier1\\Rebond | Serveurs de rebond et postes d'administration Tier 1 | 1 | ADSF-T1-PAW, ADSF-T1-RestrictionsConnexion | T1-D-Serveurs-Gestion |
| Tier2\\Comptes, Groupes, ComptesService, ComptesTechniques | Comptes admin T2 et support, groupes T2 | 2 | — | T0-R-AdminsAD |
| Tier2\\Postes | Postes de travail | 2 | ADSF-T2-RestrictionsConnexion, ADSF-T2-Postes-Base, ADSF-LAPS-T2 | T2-D-Postes-Gestion |
| Tier2\\PAW | Postes d'administration du support | 2 | ADSF-T2-PAW, ADSF-T2-RestrictionsConnexion | T2-D-Postes-Gestion |
| Utilisateurs\\Standard, Externes | Comptes bureautiques | U | — | T2-D-Utilisateurs-Gestion |
| Groupes\\Metier | Groupes métier et de ressources | U | — | T2-D-GroupesMetier-Gestion |
| Quarantaine\\Ordinateurs | Cible de redircmp : tout nouvel ordinateur y arrive | — | ADSF-Quarantaine | T2-D-Postes-Gestion |
| Quarantaine\\Comptes | Cible de redirusr ; comptes désactivés en attente de décision | — | — | T0-R-AdminsAD |

L'OU Tier0 ne reçoit pas l'héritage des ACL de la racine : ses ACE sont explicites et limitées aux groupes T0. L'héritage des GPO n'est pas bloqué (cela couperait les GPO de sécurité du domaine) ; un contrôle vérifie à la place que seules des identités T0 peuvent modifier les GPO liées à la racine.

### Groupes

Les personnes n'entrent que dans les groupes de rôle (R) ; les droits ne sont donnés qu'aux groupes de délégation (D), qui contiennent des rôles. Les groupes de liste (L) servent de cible aux refus d'ouverture de session.

| Groupe | Membres | Droits obtenus |
| --- | --- | --- |
| T0-R-AdminsAD | Comptes t0-\* | Membre de Domain Admins (protégé par AdminSDHolder) |
| T0-R-AdminsPKI | Comptes t0-\* | Administration d'AD CS |
| T0-R-AdminsServeursT0 | Comptes t0-\* | Administrateur local des serveurs Tier 0 |
| T0-D-GPO-Edition | T0-R-AdminsAD | Création et liaison des GPO sur tout le domaine |
| T0-L-Comptes | Tous les comptes T0, plus les groupes privilégiés intégrés résolus par SID | Cible des refus sur les actifs T1 et T2 |
| T1-R-AdminsServeurs | Comptes t1-\* | Membre des groupes T1-D-\* |
| T1-D-Serveurs-AdminLocal | T1-R-AdminsServeurs | Administrateur local des serveurs Tier 1 |
| T1-D-Serveurs-Gestion | T1-R-AdminsServeurs | Créer et déplacer des objets ordinateur dans Tier1\\Serveurs |
| T1-D-GPO-Edition | T1-R-AdminsServeurs | Modifier les GPO liées sous Tier1, sans droit de liaison ailleurs |
| T1-D-LAPS-Lecture | T1-R-AdminsServeurs | Déchiffrer les mots de passe LAPS des serveurs Tier 1 |
| T1-L-Comptes | Tous les comptes T1 | Cible des refus sur les actifs T0 et T2 |
| T2-R-AdminsPostes | Comptes t2-\* | Membre des groupes T2-D-Postes-\* |
| T2-R-Support | Comptes t2-\* du support | Membre de T2-D-Utilisateurs-Gestion |
| T2-D-Postes-AdminLocal, T2-D-Postes-Gestion, T2-D-LAPS-Lecture | T2-R-AdminsPostes | Administrateur local, gestion des objets ordinateur, LAPS des postes |
| T2-D-Utilisateurs-Gestion | T2-R-Support | Réinitialiser les mots de passe et déverrouiller les comptes de Utilisateurs |
| T2-D-GroupesMetier-Gestion | T2-R-Support | Gérer les membres des groupes de Groupes\\Metier |
| T2-L-Comptes | Tous les comptes T2 | Cible des refus sur les actifs T0 et T1 |

Enterprise Admins et Schema Admins restent vides ; un plan les remplit le temps d'une opération puis les vide, et les deux étapes sont journalisées. Le compte Administrateur intégré (RID 500) devient le compte de secours, mot de passe conservé hors ligne.

### Conventions de nommage

- Groupes : T\<n>-\<R|D|L>-\<Objet>\[-\<Droit>\].
- Comptes d'administration : t\<n>-\<identifiant> (t0-jdupont), un par personne et par tier, sans boîte aux lettres ni usage bureautique.
- GPO : ADSF-\<Cible>-\<Objet>.
- gMSA : g\<n>\<Service> (gT1SQL01), 15 caractères au plus.

### GPO préparées

Toutes sont créées avec un lien désactivé ; l'activation se fait OU par OU, sur un pilote d'abord, par un plan distinct.

| GPO | Portée | Objet | Criticité | Dépend de |
| --- | --- | --- | --- | --- |
| ADSF-T0-RestrictionsConnexion | Domain Controllers, Tier0\\Serveurs, Tier0\\PAW | Refus de l'ouverture de session locale, RDP, en tant que tâche et en tant que service pour T1-L et T2-L | Critique | Groupes L remplis, comptes de service classés |
| ADSF-T1-RestrictionsConnexion | Tier1\\Serveurs, Tier1\\Rebond | Les cinq refus, accès réseau compris, pour T0-L ; local, RDP, tâche et service pour T2-L | Critique | Idem |
| ADSF-T2-RestrictionsConnexion | Tier2\\Postes, Tier2\\PAW | Les cinq refus pour T0-L et T1-L | Critique | Idem |
| ADSF-T0-PAW, ADSF-T1-PAW, ADSF-T2-PAW | PAW du tier | Ouverture de session réservée aux comptes du tier, Credential Guard, protection LSA, pare-feu entrant fermé | Élevée | Matériel compatible |
| ADSF-DC-Durcissement | Domain Controllers | Signature LDAP et liaison de canal, signature SMB, SMBv1 retiré, Spouleur désactivé, Kerberos AES, audit NTLM, protection LSA | Critique | Observation des événements LDAP 2889, NTLM et KDCSVC |
| ADSF-Domaine-Authentification | Racine du domaine | NTLMv2 seul (LmCompatibilityLevel 5), types de chiffrement Kerberos, signature SMB et LDAP côté client, LLMNR et WPAD désactivés | Élevée | Inventaire de l'usage NTLM |
| ADSF-Audit-DC, ADSF-Audit-Serveurs | DC ; serveurs T0 et T1 | Stratégie d'audit avancée et taille des journaux selon ANSSI-PB-090 et la baseline Microsoft | Moyenne | Capacité du collecteur d'événements |
| ADSF-T0-Serveurs-Base, ADSF-T1-Serveurs-Base, ADSF-T2-Postes-Base | Serveurs et postes du tier | Baseline Microsoft adaptée, pare-feu Windows (entrant fermé sauf règles déclarées), services inutiles désactivés | Élevée | Tests applicatifs sur pilote |
| ADSF-LAPS-T0, ADSF-LAPS-T1, ADSF-LAPS-T2 | Serveurs et postes du tier | Windows LAPS, chiffrement, groupe de déchiffrement du tier | Moyenne | Schéma LAPS étendu (irréversible), niveau fonctionnel 2016 |
| ADSF-Quarantaine | Quarantaine\\Ordinateurs | Aucune ouverture de session interactive hors T2-R-AdminsPostes | Moyenne | Redirection redircmp |

Simulation d'impact des restrictions : avant d'activer une GPO de restriction, ADSF rejoue les ouvertures de session réelles des 30 derniers jours (événements 4624, avec leur type) contre les refus prévus, et liste les comptes, machines et services qui seraient bloqués. Une GPO dont la simulation bloque un compte de service non classé ne peut pas être activée.

Les stratégies de mot de passe et de verrouillage du domaine restent dans la Default Domain Policy, modifiée uniquement par un plan dédié ; les comptes admin de chaque tier et les comptes de service reçoivent des stratégies de mot de passe affinées (PSO). Chaque fichier Definition.psd1 documente l'objectif, les paramètres (chacun relié à une règle), la criticité, les dépendances, les risques et la procédure d'activation.

Côté technique, le module GroupPolicy écrit les paramètres de registre, les liens et les permissions. Les droits utilisateur, options de sécurité et audit avancé, qu'il ne sait pas écrire, sont posés par ADSF.GPO dans le dossier SYSVOL de la GPO (GptTmpl.inf, audit.csv), avec mise à jour de gPCMachineExtensionNames et du numéro de version ; les règles de pare-feu passent par une session GPO du module NetSecurity. ADSF.GPO ne modifie que les GPO qu'il a créées. Les baselines Microsoft peuvent être importées depuis un dossier du Security Compliance Toolkit téléchargé par vos soins ; le framework ne les redistribue pas.

### Cloisonnement Kerberos

Les GPO de refus ne suffisent pas seules ; trois mécanismes les complètent, tous réversibles :

- Attribut « compte sensible et non délégable » sur tous les comptes d'administration.
- Protected Users pour les comptes T0 (jamais les comptes de service ni les gMSA), puis T1 après validation.
- Silo d'authentification ADSF-T0-Silo et sa stratégie, qui limitent l'usage des comptes T0 aux actifs T0. Ils sont créés en mode audit, puis appliqués après lecture des événements ; ils exigent le blindage Kerberos (FAST) activé sur les DC et les clients concernés.

## Sécurité d'exécution

Le framework n'écrit rien tant qu'un plan n'est pas approuvé, vérifie juste avant d'agir que l'annuaire n'a pas changé, et conserve pour chaque opération réversible de quoi revenir en arrière.

### Modes

Les cinq modes demandés pour le durcissement s'appliquent à toutes les fonctionnalités qui modifient l'AD.

| Mode | Ce qui se passe | Écrit dans l'AD |
| --- | --- | --- |
| Audit | Collecte, évaluation, rapport | Non |
| Préparation | Plan limité à des objets sans effet : OU, groupes vides, GPO à lien désactivé, silos en mode audit | Oui, après approbation, sans changement de comportement |
| Simulation | Plan calculé et rejoué en -WhatIf, rapport d'impact (comptes, ordinateurs et applications touchés) | Non |
| Application contrôlée | Plan approuvé exécuté lot par lot | Oui |
| Vérification | Nouvel audit, comparaison avec l'état attendu | Non |

### Cycle de vie d'un plan

&#91;embedded content: cycle de vie d'un plan · 6 états\]

L'approbation fige l'empreinte du plan : toute modification du fichier après approbation l'invalide. Une dérive constatée juste avant l'application renvoie au brouillon ; un échec pendant un lot ou un écart à la vérification déclenche le plan inverse.

Garde-fou de tiering : en simulation, ADSF applique le plan au graphe de contrôle en mémoire. Un plan qui créerait un nouveau chemin d'un principal non Tier 0 vers le Tier 0 (délégation trop large, groupe imbriqué au mauvais tier) est refusé avant l'approbation.

### Avant chaque opération

1. Précondition : l'état réel de l'objet est celui que le plan attend, sinon arrêt du lot pour dérive.
2. Droits : le compte d'exécution possède le droit nécessaire, vérifié par ses groupes effectifs.
3. Sauvegarde : attributs, ACL (SDDL), appartenances, liens de GPO et GPO concernées sont copiés dans Backups/\<PlanId>, avec un manifeste d'empreintes.
4. Exécution, puis relecture de l'objet pour confirmer l'état obtenu.
5. Journal : une ligne par opération, succès ou échec.

### Journal

Chaque ligne JSONL porte : horodatage UTC, niveau, RunId, PlanId, BatchId, OpId, RuleId, module, action, cible (DN, objectGUID, SID), valeur avant et après (ou leur empreinte pour les données sensibles), résultat, code d'erreur, compte, poste et DC utilisés. Les événements importants sont dupliqués dans le journal Windows sous la source ADSecFramework, avec une plage d'identifiants par module, pour la collecte par un SIEM.

### Retour arrière et ses limites

Chaque opération porte son inverse, recalculé avec l'état réel juste avant exécution. Le retour arrière est un plan inverse, exécuté dans l'ordre opposé ; il est automatique pour le lot en cours en cas d'échec et approuvé dans tous les autres cas. Le seul cas où le framework supprime un objet est l'annulation d'un objet qu'il a lui-même créé et qui est resté vide.

Cinq opérations sont irréversibles : élévation d'un niveau fonctionnel, extension de schéma (Windows LAPS), activation de la corbeille AD, réinitialisation du mot de passe krbtgt, changement d'un mot de passe. Elles exigent un commutateur explicite -AcknowledgeIrreversible, une approbation dédiée et une sauvegarde de l'AD récente, contrôlée avant exécution.

### Droits nécessaires par opération

| Opération | Droit minimal | Poste d'exécution |
| --- | --- | --- |
| Audit niveau annuaire | Utilisateur du domaine authentifié | Poste du prestataire, même hors domaine, ou machine du client |
| Audit niveau hôte | Administration des DC ou lecture des journaux, WinRM | PAW Tier 0 |
| Audit de la qualité des mots de passe (DSInternals, opt-in) | Droits de réplication des secrets, équivalents à DCSync | PAW Tier 0 |
| Préparation et application du tiering | Domain Admins ou délégation équivalente | PAW Tier 0 |
| GPO | Création de GPO et droit de liaison sur les OU visées | PAW du tier des OU visées ; Tier 0 pour les DC et la racine |
| Migration | Déplacement d'objets et modification d'appartenances sur les OU et groupes concernés | PAW du tier concerné |
| Promotion de forêt | Administrateur local du serveur | Console du futur DC |

ADSF.Core vérifie que le poste d'exécution se trouve dans l'OU PAW du tier visé : simple avertissement en V1, blocage activable dans la configuration. Chez un client sans tiering, qui n'a pas encore de poste d'administration Tier 0, l'avertissement est acquitté explicitement et journalisé.

## Plan de développement et tests

Le développement suit onze lots, audit en tête : il est en lecture seule, utile dès le lot 2, et son snapshot et ses règles servent ensuite à valider chaque modification. Chaque lot commence par une note de conception courte (fonctions, paramètres, sorties) que vous validez, puis livre le code complet, ses tests Pester, un scénario de labo et la documentation du module.

| Lot | Contenu | Ce que vous pouvez utiliser à la fin | Critère de sortie |
| --- | --- | --- | --- |
| 0. Fondations | Core, Logging, Configuration ; squelette du dépôt, build, PSScriptAnalyzer, test statique de lecture seule | Base commune, rien d'autonome | Tests verts sous 5.1 et 7, analyse statique sans avertissement |
| 1. Connaissance | Discovery, Inventory, schéma du snapshot | Snapshot complet d'un domaine | Collecte du labo reproductible, manifeste haché |
| 2. Audit, première version | Rules, Audit, Reporting ; catégories PRIV, ACC, KRB, DC, GPO | Rapport HTML, CSV et JSON | Chaque règle testée sur un snapshot conforme et un non conforme |
| 3a. Audit : graphe et Tier 0 | Graphe de contrôle et catégorie ACL, serveurs Tier 0 hors AD (détection et déclaration), catégories TIER et HYB | Chemins de contrôle et équivalents Tier 0 dans le rapport | Tous les chemins semés au labo retrouvés ; temps de calcul mesuré sur un AD peuplé |
| 3b. Audit : PKI et protocoles | PKI (ESC1 à ESC16, liaison forte), Kerberos RC4, NTLM, LDAP, SMB, TRUST, INFRA, AUDIT, LAPS ; collecte niveau hôte ; comparaison de snapshots | Fonctionnalité 4 complète, inventaires des dépendances RC4 et NTLM | Toutes les failles semées au labo détectées, aucun faux positif sur le labo propre |
| 3c. Audit : compromission et résilience | Catégories COMP, SVC et REC, extension de la catégorie AUDIT à la couverture de détection, plan de restauration de forêt | Indices de compromission, inventaire des comptes de service, état des sauvegardes et de la journalisation dans le rapport | Toutes les traces de compromission semées au labo retrouvées, aucun faux positif sur le labo propre |
| 4. Moteur de changement | Plan, Rollback, Validation | Moteur testé, pas encore exposé | Plan appliqué, vérifié puis restauré sans écart résiduel |
| 5. Tiering et GPO | Tiering, GPO | Phase 2 de la transformation ; fonctionnalité 1 sans promotion | Aucun objet préexistant modifié (snapshots avant et après comparés) |
| 6. Durcissement | Hardening et ses cinq modes ; activation de la journalisation de sécurité des DC, comptes leurres facultatifs | Fonctionnalité 3 | Chaque remédiation a un inverse testé |
| 7. Migration et bascule | Migration, phases 3 à 5 ; migration des comptes de service vers les gMSA ; tests d'isolation entre tiers | Fonctionnalité 2 complète | Lot pilote migré puis entièrement restauré |
| 8. Assemblage | Bootstrap, Console, documentation, signature | Framework complet | Les quatre fonctionnalités de bout en bout sur un labo neuf |

Note de conception du lot 0 : Lot 0 — note de conception

### Tests

- Unitaires : Pester 5, cmdlets ActiveDirectory et GroupPolicy simulées par Mock.
- Règles : chaque règle exécutée contre des snapshots de test, sans AD.
- Statiques : PSScriptAnalyzer, absence de cmdlet d'écriture dans les modules en lecture seule, absence de nom de groupe localisé codé en dur.
- Intégration : scénarios rejoués au labo, résultats comparés à des résultats attendus.
- Compatibilité : PowerShell 5.1 et 7 ; DC 2016, 2019, 2022 et 2025 ; OS en français et en anglais.

### Laboratoire

Forme minimale proposée : une forêt de test avec un DC Windows Server 2025 et un DC 2016 ou 2019 (niveaux mixtes), un serveur membre 2022 portant AD CS, un poste Windows 11, et au moins une machine en français. Deux scripts de Tests/Lab préparent le terrain : l'un reconstitue un AD « classique » non tieré à transformer, l'autre sème des failles connues pour vérifier l'audit. Ils refusent de s'exécuter dans une forêt qui ne porte pas le marqueur de labo.

Je ne peux pas exécuter Windows ni Active Directory dans mon environnement de travail : je livre le code et les tests, vous les exécutez au labo et me renvoyez le journal JSONL et les résultats Pester, et je corrige à partir de ces sorties.

## Questions ouvertes

Plus aucune question ne bloque le lot 0 ; les suivantes peuvent attendre le lot indiqué. Sans réponse, la proposition par défaut s'applique.

| Question | Proposition par défaut | Nécessaire avant le lot |
| --- | --- | --- |
| Durée de conservation des snapshots et rapports | Fixée dans la fiche de mission ; par défaut, purge trois mois après la fin de la mission | 1 |
| Seuils par défaut (propositions ADSF, pas des valeurs officielles) | Inactivité 90 jours, mot de passe krbtgt 180 jours, mot de passe des comptes admin 365 jours | 2 |
| Langue des rapports | Français, chaînes externalisées pour un ajout de l'anglais | 2 |
| AD CS et Entra Connect sont-ils fréquents chez vos clients ? | Catégories PKI et HYB développées au lot 3 | 3 |
| Qui approuve un plan ? | Le client approuve ; deux personnes distinctes, dont une côté client, pour un plan de criticité Critique | 4 |
| Retour arrière automatique en cas d'échec pendant un lot ? | Oui pour le lot en cours ; tout autre retour arrière passe par un plan approuvé | 4 |
| Une convention de nommage existante doit-elle être reprise ? | Modèle de la section Modèle de tiering cible | 5 |
| Silos d'authentification Tier 0 dès la V1 ? | Oui, créés en mode audit | 5 |
| Le CSV peut-il créer les comptes admin séparés (t1-jdupont) ? | Oui : compte créé désactivé, mot de passe défini ensuite par un admin T0 hors de l'outil | 7 |
| Distribution du framework | Outil propriétaire du prestataire, utilisé chez ses clients ; conditions d'usage laissées au client à définir | 8 |

## Sources

Consultées le 21 novembre 2026.

- ANSSI — [Recommandations pour l'administration sécurisée des SI reposant sur AD (ANSSI-PA-099)](https://cyber.gouv.fr/publications/recommandations-pour-ladministration-securisee-des-si-reposant-sur-ad)
- ANSSI — [Liste des points de contrôle Active Directory](https://cert.cyber.gouv.fr/uploads/ad_checklist.html)
- ANSSI — [Journalisation des systèmes Windows en environnement AD (ANSSI-PB-090)](https://cyber.gouv.fr/sites/default/files/2022/01/anssi-guide-recommandations_securite_journalisation_systemes_microsoft_windows_environnement_active_directory.pdf)
- ANSSI — [Remédiation du Tier 0 Active Directory, volet technique](https://cyber.gouv.fr/sites/default/files/document/20231218_Volet_technique_cyberattaquesetremediation_a5_v1h.pdf)
- Microsoft — [Tier model for Active Directory Domain Services](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/tier-model)
- Microsoft — [ActiveDirectoryTierModel, guide de déploiement rapide](https://microsoft.github.io/ActiveDirectoryTierModel/quick-deployment-guide/) et [architecture des cmdlets](https://microsoft.github.io/ActiveDirectoryTierModel/cmdlet-architecture/)
- Microsoft — [Gestion de l'usage de RC4 par le KDC (CVE-2026-20833, KB5073381)](https://support.microsoft.com/topic/1ebcda33-720a-4da8-93c1-b0496e1910dc)
- Microsoft — [Advancing Windows security: Disabling NTLM by default](https://techcommunity.microsoft.com/blog/windows-itpro-blog/advancing-windows-security-disabling-ntlm-by-default/4489526)
- Microsoft — [Upcoming changes to NTLMv1 in Windows 11 24H2 and Windows Server 2025](https://support.microsoft.com/en-us/servicing/os/windows/docs/2025/08/upcoming-changes-to-ntlmv1-in-windows-11-version-24h2-and-windows-server-2025)
- Microsoft — [LDAP signing and channel binding](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/ldap-signing)
- Microsoft — [Windows LAPS et Windows Server Active Directory](https://learn.microsoft.com/en-us/windows-server/identity/laps/laps-scenarios-windows-server-active-directory)
- Microsoft — [Security Compliance Toolkit](https://www.microsoft.com/en-us/download/details.aspx?id=55319)
- Microsoft — [Planning ahead for Windows Server 2016 end of support](https://www.microsoft.com/en-us/windows-server/blog/2026/02/25/planning-ahead-for-windows-server-2016-end-of-support/)
- CIS — [CIS Benchmarks, mise à jour de septembre 2026](https://www.cisecurity.org/insights/blog/cis-benchmarks-september-2026-update)
- Akamai — [Analyse du correctif BadSuccessor (CVE-2025-53779)](https://www.akamai.com/blog/security-research/2025/aug/badsuccessor-is-dead-analyzing-badsuccessor-patch)
