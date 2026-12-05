@{
    Id                = 'ADSF-ACC-002'
    Version           = '1.0'
    Name              = 'Comptes dont le mot de passe n''expire jamais'
    Category          = 'ACC'
    Severity          = 'Low'
    Points            = 1
    Description       = 'Des comptes utilisateurs activés portent l''indicateur DONT_EXPIRE_PASSWORD.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_dont_expire'; Title = 'Comptes dont le mot de passe n''expire jamais'; Nature = 'PointDeControle'; Level = 2; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1078.002')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFAccPasswordNoExpiry' }
    Collections       = @('users')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Retirer l''indicateur ; pour les comptes de service, passer à des gMSA.' }
    Risks             = 'Le mot de passe expire à la prochaine échéance de la politique : un service qui l''utilise s''arrête.'
    Prerequisites     = 'Recenser les comptes de service concernés et prévoir la rotation de leur mot de passe.'
    ExceptionsAllowed = $true
}
