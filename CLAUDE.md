# ADSecFramework : audit, durcissement et migration d'un Active Directory (tiering)

Framework PowerShell construit à partir d'un cahier des charges. Il audite un annuaire en lecture seule,
prépare la séparation en tiers et applique les changements uniquement par plans approuvés.
Lire RECAP.md pour l'historique et l'état d'avancement. Le dossier d'architecture est dans
`docs/Dossier-architecture.md` (découpage en 17 modules et en lots, formats, règles) : le relire avant
toute décision de conception. Chaque lot commence par une note de conception validée par l'utilisateur.
Le cahier des charges d'origine reste à verser dans `docs/`.

## Flux en 5 étapes (cible)
À la version 0.4.2 (lots 0 à 3a), ADSF.Logging, ADSF.Configuration, ADSF.Core, ADSF.Discovery,
ADSF.Inventory, ADSF.Rules (avec le graphe des chemins de contrôle), ADSF.Reporting et ADSF.Audit
sont livrés. L'étape 1 est complète
(`Invoke-ADSFAudit -Client <client>`, en une commande) ; les fonctions des étapes 2 à 5 restent à
écrire. Voir RECAP.md.

1. Audit et découverte : `Invoke-ADSFAudit` (instantané et rapport d'état initial).
2. Préparation : `New-ADSFTierPlan -Stage Preparation` (OU, groupes vides, GPO avec liens désactivés).
3. Règles de sécurité : `Compare-ADSFTargetState` (écarts, conflits, incompatibilités ; rien n'est appliqué).
4. Migration : `Export-ADSFMigrationTemplate` (CSV), `Test-ADSFMigrationFile`, `New-ADSFMigrationPlan`.
5. Bascule : `Invoke-ADSFPlan` (par lots), puis `Test-ADSFTierSeparation`.

## Principes non négociables
1. **Aucun changement sans validation.** `Invoke-ADSFPlan` exige un plan approuvé (statut + empreinte
   SHA-256). Si le fichier du plan a été modifié après approbation, il est refusé (`ADSF.CORE.041`).
2. **Audit en lecture seule.** Les modules de collecte et d'analyse ne contiennent aucune cmdlet d'écriture,
   ce qu'un test statique vérifie.
3. **Simulation d'abord.** `SupportsShouldProcess` et `ConfirmImpact High` sur chaque fonction d'écriture,
   mode Simulation sur les plans.
4. **Sauvegarde et retour arrière.** Sauvegarde des objets, ACL et GPO touchés, opération inverse calculée
   pour chaque opération. Le lot s'arrête à la première erreur d'écriture.
5. **Contrôle de dérive.** Comparaison état cible / état réel, et nouveau contrôle juste avant application.
6. **Prérequis vérifiés.** `Test-ADSFPrerequisite` avant chaque opération : modules, versions, niveau
   fonctionnel, droits effectifs, contrôleur de domaine joignable.
7. **Ne jamais appliquer aveuglément.** Chaque remédiation déclare ses risques et ses prérequis
   d'observation (par exemple journaux NTLM ou RC4 sans événement bloquant).
8. **Traçabilité.** Journal JSONL par exécution, chaîné par empreintes SHA-256 (`Hash = SHA-256(PrevHash +
   ligne)`, champ `Hash` toujours en dernier), journal d'événements Windows, identifiants RunId, PlanId,
   OpId, RuleId.
9. **Validation des CSV.** Schéma de colonnes, identité par objectGUID, cohérence de tier, doublons.

## Conventions techniques
- Compatibilité : PowerShell 5.1 et 7, Windows Server 2016 à 2025, OS français et anglais (matrice de tests).
- Pas d'API .NET Core ni de variable PowerShell 6+ dans le code partagé (un test statique le contrôle).
- Erreurs typées avec codes `ADSF.<MODULE>.<nnn>`.
- Fiche de mission et profil client : nom de client réservé, dates incohérentes, domaine ou OU hors
  périmètre = erreurs. Profil Privilégié sans référence d'autorisation = avertissement.
- Dérogations : au-delà de 12 mois = erreur ; expirée ou en double = avertissement.
- Chaque règle et chaque paramètre de GPO référence une fiche du catalogue, générée automatiquement.
- Documentation et messages en français.

## Vérifications avant de conclure
- Lancer les tests Pester et les tests statiques sous PowerShell 5.1 puis 7.
- Ne jamais annoncer qu'un code fonctionne sans l'avoir exécuté sur un labo Active Directory.
