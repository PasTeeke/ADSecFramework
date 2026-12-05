@{
    Id                = 'ADSF-ACC-010'
    Version           = '1.0'
    Name              = 'Comptes privilégiés dont le mot de passe n''expire jamais'
    Category          = 'ACC'
    Severity          = 'High'
    Points            = 15
    Description       = 'Des comptes privilégiés activés portent DONT_EXPIRE_PASSWORD.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_dont_expire_priv'; Title = 'Comptes privilégiés dont le mot de passe n''expire jamais'; Nature = 'PointDeControle'; Level = 1; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1078.002')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFAccPrivPasswordNoExpiry' }
    Collections       = @('groups', 'users')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Retirer l''indicateur et imposer la rotation du mot de passe des comptes d''administration.' }
    Risks             = 'Le mot de passe expire à l''échéance de la politique : un service qui utilise le compte s''arrête.'
    Prerequisites     = 'Vérifier qu''aucun service n''utilise un compte d''administration.'
    ExceptionsAllowed = $true
}
