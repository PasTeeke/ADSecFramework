# Snapshots de test

`corp.exemple.fr/` est un snapshot produit par `New-ADSFSnapshot` sur l'annuaire et le SYSVOL
simulés de `Tests/Helpers/ADSF.TestDirectory.ps1`. Aucune donnée ne vient d'un client : noms,
SID et GUID sont fictifs.

Les règles d'audit du lot 2 se testent sur ce snapshot, sans AD. Il doit rester intègre :
`Test-ADSFSnapshot -Path Tests/Fixtures/Snapshots/corp.exemple.fr` le vérifie à chaque build.
Ne modifiez pas ses fichiers à la main ; régénérez-le si le schéma change.
