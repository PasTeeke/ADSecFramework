# ADSF-DC-002 : DC dont le support se termine bientôt

| Catégorie | Gravité | Points | Version | Niveau de détection | Dérogation possible |
| --- | --- | --- | --- | --- | --- |
| DC | Low | 1 | 1.0 | Directory | oui |

Des DC fonctionnent sous une version de Windows Server dont le support étendu Microsoft se termine dans moins de EndOfSupportWarningDays jours après la date du snapshot.

## Références

- Microsoft Lifecycle, windows-server-2016 : « Windows Server 2016 » (Avis éditeur) : https://learn.microsoft.com/en-us/lifecycle/products/windows-server-2016, consulté le 2026-12-05
- Microsoft Lifecycle, windows-server-2019 : « Windows Server 2019 » (Avis éditeur) : https://learn.microsoft.com/en-us/lifecycle/products/windows-server-2019, consulté le 2026-12-05
- Microsoft Lifecycle, windows-server-2022 : « Windows Server 2022 » (Avis éditeur) : https://learn.microsoft.com/en-us/lifecycle/products/windows-server-2022, consulté le 2026-12-05
- Microsoft Lifecycle, windows-server-2025 : « Windows Server 2025 » (Avis éditeur) : https://learn.microsoft.com/en-us/lifecycle/products/windows-server-2025, consulté le 2026-12-05

## Détection

Fonction `Test-ADSFDcEndOfSupport`, sur les collections du snapshot : topology.

Paramètres par défaut : EndOfSupportWarningDays = 365.

## Remédiation

Planifier le remplacement de ces DC avant la fin du support.

Risques : Aucun dans l'immédiat : constat de planification.

Prérequis d'observation : Aucune : constat de configuration.
