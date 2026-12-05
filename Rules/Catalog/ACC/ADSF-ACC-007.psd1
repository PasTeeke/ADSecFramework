@{
    Id                = 'ADSF-ACC-007'
    Version           = '1.0'
    Name              = 'Ajout de machines au domaine non limité'
    Category          = 'ACC'
    Severity          = 'Medium'
    Points            = 5
    Description       = 'L''attribut ms-DS-MachineAccountQuota du domaine est supérieur à 0 : tout utilisateur authentifié peut créer des comptes ordinateur.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_user_accounts_machineaccountquota'; Title = 'Ajout de machines au domaine non limité'; Nature = 'PointDeControle'; Level = 4; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @()
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFAccMachineAccountQuota' }
    Collections       = @('topology')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Mettre ms-DS-MachineAccountQuota à 0 et déléguer la jonction au domaine à un groupe dédié sur les OU des postes.' }
    Risks             = 'Les utilisateurs ne peuvent plus joindre eux-mêmes un poste au domaine.'
    Prerequisites     = 'Recenser les processus de déploiement qui joignent des postes avec un compte non délégué.'
    ExceptionsAllowed = $true
}
