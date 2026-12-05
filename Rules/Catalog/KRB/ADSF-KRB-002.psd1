@{
    Id                = 'ADSF-KRB-002'
    Version           = '1.0'
    Name              = 'Délégation non contrainte hors DC'
    Category          = 'KRB'
    Severity          = 'High'
    Points            = 15
    Description       = 'Des comptes utilisateurs ou ordinateurs, autres que les DC, portent TRUSTED_FOR_DELEGATION : un attaquant qui contrôle la machine récupère les TGT des comptes qui s''y connectent.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_delegation_t4d'; Title = 'Délégation d''authentification non contrainte'; Nature = 'PointDeControle'; Level = 1; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1558')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFKrbUnconstrainedDelegation' }
    Collections       = @('users', 'computers')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Remplacer la délégation non contrainte par une délégation contrainte vers les seuls services nécessaires.' }
    Risks             = 'L''application qui délègue l''identité des utilisateurs cesse de fonctionner si la liste des services est incomplète.'
    Prerequisites     = 'Recenser les services réellement appelés par l''application (journaux Kerberos 4769 sur la période d''observation).'
    ExceptionsAllowed = $true
}
