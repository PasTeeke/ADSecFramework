@{
    # --- ADSF.Logging ---------------------------------------------------------
    'ADSF.LOG.001'  = @{ Category = 'InvalidOperation'; Message = 'Aucune session de journal n''est ouverte.' }
    'ADSF.LOG.002'  = @{ Category = 'WriteError'; Message = 'Impossible d''écrire dans le journal ''{0}'' : {1}' }
    'ADSF.LOG.003'  = @{ Category = 'ObjectNotFound'; Message = 'Journal introuvable : ''{0}''.' }
    'ADSF.LOG.004'  = @{ Category = 'ResourceExists'; Message = 'Une session de journal est déjà ouverte (RunId {0}). Fermez-la ou utilisez -Force.' }
    'ADSF.LOG.005'  = @{ Category = 'InvalidData'; Message = 'Ligne {0} du journal ''{1}'' illisible : {2}' }

    # --- ADSF.Configuration ---------------------------------------------------
    'ADSF.CFG.001'  = @{ Category = 'ObjectNotFound'; Message = 'Fichier de configuration introuvable : ''{0}''.' }
    'ADSF.CFG.002'  = @{ Category = 'InvalidData'; Message = 'Le fichier ''{0}'' n''est pas conforme à son schéma ({1} erreur(s)) : {2}' }
    'ADSF.CFG.003'  = @{ Category = 'ReadError'; Message = 'Le fichier ''{0}'' n''a pas pu être lu : {1}' }
    'ADSF.CFG.004'  = @{ Category = 'InvalidArgument'; Message = 'Schéma inconnu : ''{0}''.' }
    'ADSF.CFG.005'  = @{ Category = 'ObjectNotFound'; Message = 'Profil client introuvable pour ''{0}'' (chemin attendu : ''{1}''). Créez-le avec New-ADSFClientProfile -Client ''{0}''.' }
    'ADSF.CFG.006'  = @{ Category = 'ResourceExists'; Message = 'Le fichier ''{0}'' existe déjà. Utilisez -Force pour le remplacer.' }
    'ADSF.CFG.007'  = @{ Category = 'InvalidData'; Message = 'Les données fournies ne sont pas conformes au schéma ''{0}'' ({1} erreur(s)) : {2}' }

    # --- ADSF.Core : session et contexte --------------------------------------
    'ADSF.CORE.001' = @{ Category = 'NotInstalled'; Message = 'Module requis absent : ''{0}''.' }
    'ADSF.CORE.002' = @{ Category = 'ConnectionError'; Message = 'Aucun contrôleur de domaine joignable pour ''{0}'' : {1}' }
    'ADSF.CORE.003' = @{ Category = 'InvalidOperation'; Message = 'Aucune session de mission ouverte. Utilisez Enter-ADSFMission.' }
    'ADSF.CORE.004' = @{ Category = 'ResourceExists'; Message = 'Une session de mission est déjà ouverte (RunId {0}). Fermez-la avec Exit-ADSFMission.' }
    'ADSF.CORE.005' = @{ Category = 'InvalidOperation'; Message = 'Ouverture de la session refusée : {0}' }

    # --- ADSF.Core : contrôles de mission -------------------------------------
    'ADSF.CORE.010' = @{ Category = 'PermissionDenied'; Message = 'Date du jour hors de la période de mission ({0} au {1}).' }
    'ADSF.CORE.011' = @{ Category = 'PermissionDenied'; Message = 'Le profil Privilégié exige la référence d''une autorisation écrite du client (Mission.PrivilegedApproval).' }
    'ADSF.CORE.012' = @{ Category = 'PermissionDenied'; Message = 'Le mode ''{0}'' n''est pas autorisé avec le profil d''exécution Standard.' }
    'ADSF.CORE.013' = @{ Category = 'PermissionDenied'; Message = 'Le domaine ''{0}'' est hors du périmètre de la mission ({1}).' }
    'ADSF.CORE.014' = @{ Category = 'SecurityError'; Message = 'Profil Privilégié depuis une machine qui n''est ni un poste d''administration Tier 0 ni un contrôleur de domaine du client ({0}). {1}' }
    'ADSF.CORE.015' = @{ Category = 'PermissionDenied'; Message = 'Le profil d''exécution demandé (''{0}'') dépasse celui autorisé par la fiche de mission (''{1}'').' }

    # --- ADSF.Core : intégrité ------------------------------------------------
    'ADSF.CORE.020' = @{ Category = 'SecurityError'; Message = 'Intégrité du framework compromise : {0}' }
    'ADSF.CORE.021' = @{ Category = 'ObjectNotFound'; Message = 'Aucun catalogue ni manifeste d''intégrité dans ''{0}'' : intégrité non vérifiable.' }

    # --- ADSF.Core : annuaire -------------------------------------------------
    'ADSF.CORE.030' = @{ Category = 'ObjectNotFound'; Message = 'SID non résolu : ''{0}''.' }
    'ADSF.CORE.031' = @{ Category = 'InvalidOperation'; Message = 'Le contexte ne contient pas le SID du domaine : ouvrez une session avec Enter-ADSFMission.' }

    # --- ADSF.Core : plans ----------------------------------------------------
    'ADSF.CORE.040' = @{ Category = 'InvalidData'; Message = 'Plan invalide : {0}' }
    'ADSF.CORE.041' = @{ Category = 'SecurityError'; Message = 'Empreinte du plan ''{0}'' incorrecte : attendue {1}, calculée {2}. Le plan a été modifié après son approbation.' }
    'ADSF.CORE.042' = @{ Category = 'ResourceExists'; Message = 'Le fichier ''{0}'' existe déjà. Utilisez -Force pour le remplacer.' }
    'ADSF.CORE.043' = @{ Category = 'InvalidOperation'; Message = 'Le plan ''{0}'' n''est plus modifiable (statut {1}).' }
    'ADSF.CORE.044' = @{ Category = 'InvalidData'; Message = 'Valeur refusée dans le plan ({0}) : {1}' }

    # --- ADSF.Core : données de mission ---------------------------------------
    'ADSF.CORE.050' = @{ Category = 'SecurityError'; Message = 'Chemin hors du dossier de sortie d''ADSF ou protégé : ''{0}''.' }
    'ADSF.CORE.051' = @{ Category = 'ObjectNotFound'; Message = 'Données de mission introuvables : ''{0}''.' }
    'ADSF.CORE.052' = @{ Category = 'ResourceBusy'; Message = 'Impossible de purger ''{0}'' : une session de mission y est ouverte.' }

    # --- ADSF.Discovery : topologie ------------------------------------------
    'ADSF.DISC.001' = @{ Category = 'ConnectionError'; Message = 'Lecture de la topologie impossible sur ''{0}'' : {1}' }
    'ADSF.DISC.002' = @{ Category = 'NotImplemented'; Message = 'Le contrôleur de domaine {0} fonctionne sous Windows Server {1} : les modes d''écriture exigent 2016 ou ultérieur.' }
    'ADSF.DISC.003' = @{ Category = 'NotImplemented'; Message = 'Niveau fonctionnel {0} ({1}) inférieur à 2016 : les modes d''écriture sont refusés.' }
    'ADSF.DISC.004' = @{ Category = 'NotSpecified'; Message = 'Le contrôleur de domaine {0} fonctionne sous Windows Server 2016, hors support à partir du 12 janvier 2027.' }
    'ADSF.DISC.005' = @{ Category = 'InvalidData'; Message = 'Version de Windows du contrôleur de domaine {0} non reconnue (''{1}'').' }

    # --- ADSF.Inventory : collecte et snapshots -------------------------------
    'ADSF.INV.001'  = @{ Category = 'ReadError'; Message = 'Collection {0} non évaluée : {1}' }
    'ADSF.INV.002'  = @{ Category = 'ObjectNotFound'; Message = 'Snapshot introuvable : {0}.' }
    'ADSF.INV.003'  = @{ Category = 'SecurityError'; Message = 'Snapshot altéré ou non conforme ''{0}'' : {1}' }
    'ADSF.INV.004'  = @{ Category = 'InvalidData'; Message = 'Manifeste de snapshot illisible ''{0}'' : {1}' }

    # --- ADSF.Rules : catalogue et évaluation ---------------------------------
    'ADSF.RULE.001' = @{ Category = 'InvalidData'; Message = 'Catalogue de règles non conforme : {0}' }
    'ADSF.RULE.002' = @{ Category = 'InvalidData'; Message = 'Fiche de règle ignorée ''{0}'' : {1}' }
    'ADSF.RULE.004' = @{ Category = 'InvalidData'; Message = 'Fichier de dérogations absent ou non conforme ''{0}'' : {1}' }
    'ADSF.RULE.005' = @{ Category = 'ObjectNotFound'; Message = 'Aucune règle ne correspond à la sélection : {0}.' }
    'ADSF.RULE.007' = @{ Category = 'InvalidData'; Message = 'Fichier d''actifs Tier 0 absent ou non conforme ''{0}'' : {1}' }
    'ADSF.RULE.006' = @{ Category = 'InvalidData'; Message = 'Le snapshot {0} ne contient pas la collection permissions : relancez la collecte avec ADSecFramework 0.4.0 ou plus pour calculer les chemins de contrôle.' }

    # --- ADSF.Audit : audit en une commande -----------------------------------
    'ADSF.AUD.001'  = @{ Category = 'ResourceBusy'; Message = 'Une session est déjà ouverte pour le client ''{0}'' : fermez-la (Exit-ADSFMission) avant d''auditer le client ''{1}''.' }
    'ADSF.AUD.002'  = @{ Category = 'AuthenticationError'; Message = 'Aucun identifiant fourni : saisissez le compte d''audit, ou utilisez -CurrentUser pour le compte de la session Windows.' }
    'ADSF.AUD.003'  = @{ Category = 'ObjectNotFound'; Message = 'Résultat d''audit introuvable : ''{0}''.' }
    'ADSF.AUD.004'  = @{ Category = 'SecurityError'; Message = 'Résultat d''audit altéré ''{0}'' : {1}' }

    # --- ADSF.Reporting : rapports --------------------------------------------
    'ADSF.REP.001'  = @{ Category = 'WriteError'; Message = 'Écriture du rapport impossible ''{0}'' : {1}' }
}
