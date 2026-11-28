@{
    # --- Collecte ---------------------------------------------------------------
    ShouldProcessCollect    = 'Collecter l''annuaire et écrire l''instantané'
    CoreModuleMissing       = 'ADSF.Collect : le module ADSF.Core n''est pas chargé.'
    CollectStart            = 'Collecte {0} : {1} collecteur(s) sur {2}.'
    CollectorDone           = 'Collecteur {0} : {1} enregistrement(s) en {2} ms.'
    CollectorFailed         = 'Collecteur {0} en échec : {1}'
    CollectComplete         = 'Instantané {0} écrit ({1} enregistrement(s), statut {2}, SHA-256 {3}).'
    CollectScope            = 'Périmètre limité aux OU : {0}.'

    # --- Contrôle d'intégrité ---------------------------------------------------
    SnapshotIntact          = 'Instantané {0} intègre : {1} enregistrement(s), SHA-256 {2}.'
    SnapshotBroken          = 'Instantané altéré : {0} constat(s).'
    ReasonFormat            = 'Version de format non prise en charge : {0}.'
    ReasonDataMissing       = 'Fichier de données introuvable : {0}.'
    ReasonHash              = 'Empreinte SHA-256 incorrecte : attendue {0}, calculée {1}.'
    ReasonLineCount         = 'Nombre de lignes incorrect : attendu {0}, lu {1}.'
    ReasonLine              = 'Ligne {0} illisible ou sans Type ni Id.'
    ReasonTypeCount         = 'Nombre d''enregistrements {0} incorrect : attendu {1}, lu {2}.'
    ReasonLogBroken         = 'Journal de la session altéré : {0}'
    ReasonLogMissing        = 'Le journal ne contient pas la fin de collecte de l''instantané {0}.'
    ReasonLogHash           = 'L''empreinte journalisée ({0}) diffère de celle du manifeste ({1}).'

    # --- Description des collecteurs -------------------------------------------
    CollectorForest              = 'Forêt : niveau fonctionnel, domaines, maîtres d''opérations, version du schéma, dSHeuristics, durée de vie des objets supprimés, fonctionnalités facultatives (corbeille AD, PAM).'
    CollectorDomain              = 'Domaine : niveau fonctionnel, maîtres d''opérations, quota de comptes machines, politique de mots de passe par défaut, liens de GPO de la racine.'
    CollectorDomainControllers   = 'Contrôleurs de domaine : système, site, rôles FSMO, catalogue global, lecture seule.'
    CollectorTrusts              = 'Approbations : sens, type, filtrage des SID, authentification sélective, délégation TGT, types de chiffrement.'
    CollectorPasswordPolicies    = 'Stratégies de mots de passe affinées (PSO) lisibles par le compte de collecte.'
    CollectorOrganizationalUnits = 'OU du périmètre et OU des contrôleurs de domaine : blocage de l''héritage et liens de GPO.'
    CollectorUsers               = 'Comptes utilisateurs : état, indicateurs userAccountControl, SPN, délégations, chiffrement, historique de SID, dernières connexion et modification du mot de passe.'
    CollectorComputers           = 'Comptes ordinateurs : système, délégations (dont RBCD), chiffrement, couverture LAPS (date d''expiration seulement).'
    CollectorGroups              = 'Groupes : étendue, type, membres directs, groupes privilégiés bien connus.'
    CollectorServiceAccounts     = 'Comptes de service gérés (gMSA, sMSA) : SPN, délégations, comptes autorisés à lire le mot de passe (sans le mot de passe).'
    CollectorGroupPolicies       = 'Conteneurs de GPO dans l''annuaire : état, versions, extensions, filtre WMI.'
    CollectorSites               = 'Sites et sous-réseaux, liens de GPO des sites.'
    CollectorAcl                 = 'Descripteurs de sécurité (propriétaire et DACL en SDDL) des objets sensibles : racine du domaine, AdminSDHolder, Configuration, Schéma, OU, GPO, objets protégés.'
}
