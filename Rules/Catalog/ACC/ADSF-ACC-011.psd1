@{
    Id                = 'ADSF-ACC-011'
    Version           = '1.0'
    Name              = 'Comptes privilégiés sans préauthentification Kerberos'
    Category          = 'ACC'
    Severity          = 'Critical'
    Points            = 40
    Description       = 'Des comptes privilégiés activés portent DONT_REQ_PREAUTH : leur mot de passe peut être attaqué hors ligne sans authentification préalable.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_kerberos_properties_preauth_priv'; Title = 'Comptes privilégiés sans préauthentification Kerberos'; Nature = 'PointDeControle'; Level = 1; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1558.004')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFAccPrivNoPreauth' }
    Collections       = @('groups', 'users')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Retirer l''indicateur, puis changer le mot de passe du compte.' }
    Risks             = 'Un client Kerberos ancien ne peut plus s''authentifier avec ce compte.'
    Prerequisites     = 'Aucune : constat de configuration.'
    ExceptionsAllowed = $true
}
