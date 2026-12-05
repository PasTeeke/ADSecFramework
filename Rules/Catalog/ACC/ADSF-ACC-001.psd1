@{
    Id                = 'ADSF-ACC-001'
    Version           = '1.0'
    Name              = 'Comptes activés inactifs'
    Category          = 'ACC'
    Severity          = 'Low'
    Points            = 1
    Description       = 'Des comptes utilisateurs ou ordinateurs activés n''ont pas ouvert de session depuis plus de InactiveDays jours (lastLogonTimestamp, répliqué avec un retard possible de 14 jours), ou n''en ont jamais ouvert depuis leur création.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_user_accounts_dormant'; Title = 'Nombre important de comptes actifs inutilisés'; Nature = 'PointDeControle'; Level = 1; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1078.002')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFAccInactive' }
    Collections       = @('users', 'computers')
    Parameters        = @{ InactiveDays = 90 }
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Désactiver les comptes inactifs, les déplacer dans une OU dédiée, puis les supprimer après le délai convenu.' }
    Risks             = 'Un compte utilisé rarement (compte de secours, service saisonnier) est désactivé.'
    Prerequisites     = 'Confirmer avec les propriétaires des comptes ; tenir compte du retard de réplication de lastLogonTimestamp.'
    ExceptionsAllowed = $true
}
