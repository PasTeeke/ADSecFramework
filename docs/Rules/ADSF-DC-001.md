# ADSF-DC-001 : DC sous un système hors support

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| DC | High | 15 | 1.0 | Directory | oui |

Des DC fonctionnent sous une version de Windows Server dont le support étendu Microsoft est terminé à la date du snapshot (les mises à jour de sécurité étendues payantes ne sont pas prises en compte).

## Références

- ANSSI, points de contrôle Active Directory, vuln_dc_obsolete : « DC/RODC ayant un système d'exploitation obsolète » (Point de contrôle, niveau 1) : https://cert.cyber.gouv.fr/uploads/ad_checklist.html, consulté le 2026-12-05
- Microsoft Lifecycle, windows-server-2008-r2 : « Windows Server 2008 R2 » (Avis éditeur) : https://learn.microsoft.com/en-us/lifecycle/products/windows-server-2008-r2, consulté le 2026-12-05
- Microsoft Lifecycle, windows-server-2012 : « Windows Server 2012 » (Avis éditeur) : https://learn.microsoft.com/en-us/lifecycle/products/windows-server-2012, consulté le 2026-12-05
- Microsoft Lifecycle, windows-server-2012-r2 : « Windows Server 2012 R2 » (Avis éditeur) : https://learn.microsoft.com/en-us/lifecycle/products/windows-server-2012-r2, consulté le 2026-12-05

## Détection

Fonction `Test-ADSFDcObsoleteSystem`, sur les collections du snapshot : topology.

## Remédiation

Remplacer ces DC par des DC sous une version supportée, puis les rétrograder.

Risques : La rétrogradation d'un DC qui porte des rôles FSMO ou des services (DNS, DHCP) demande de les transférer avant.

Prérequis d'observation : Inventaire des rôles et services portés par chaque DC.
