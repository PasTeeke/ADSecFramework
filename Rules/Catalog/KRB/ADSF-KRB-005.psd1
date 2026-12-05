@{
    Id                = 'ADSF-KRB-005'
    Version           = '1.0'
    Name              = 'Délégation par ressource sur un DC'
    Category          = 'KRB'
    Severity          = 'Critical'
    Points            = 40
    Description       = 'Un compte ordinateur de DC porte msDS-AllowedToActOnBehalfOfOtherIdentity : les comptes listés peuvent obtenir un accès au DC au nom de n''importe quel utilisateur.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_delegation_sourcedeleg'; Title = 'Délégation contrainte basée sur la ressource vers des services privilégiés'; Nature = 'PointDeControle'; Level = 1; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1558')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFKrbRbcdOnDc' }
    Collections       = @('computers')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Vider msDS-AllowedToActOnBehalfOfOtherIdentity sur les DC et enquêter sur l''origine de la valeur.' }
    Risks             = 'Faible : aucun usage légitime connu sur un DC.'
    Prerequisites     = 'Aucun : à traiter sans attendre.'
    ExceptionsAllowed = $false
}
