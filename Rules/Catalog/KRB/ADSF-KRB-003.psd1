@{
    Id                = 'ADSF-KRB-003'
    Version           = '1.0'
    Name              = 'Délégation contrainte vers un service d''un DC'
    Category          = 'KRB'
    Severity          = 'High'
    Points            = 15
    Description       = 'Des comptes peuvent déléguer vers un service d''un DC (msDS-AllowedToDelegateTo), avec ou sans transition de protocole : le compte peut obtenir un accès au DC au nom de n''importe quel utilisateur.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_delegation_a2d2'; Title = 'Délégation d''authentification contrainte vers un service privilégié'; Nature = 'PointDeControle'; Level = 1; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_delegation_t2a4d'; Title = 'Délégation d''authentification contrainte avec transition de protocole vers un service privilégié'; Nature = 'PointDeControle'; Level = 1; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1558')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFKrbConstrainedDelegationToDc' }
    Collections       = @('users', 'computers', 'serviceaccounts', 'topology')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Retirer les services des DC de msDS-AllowedToDelegateTo ; si le besoin est réel, classer le compte au Tier 0.' }
    Risks             = 'L''application qui déléguait vers le DC cesse de fonctionner.'
    Prerequisites     = 'Identifier l''application et le besoin avec son propriétaire.'
    ExceptionsAllowed = $true
}
