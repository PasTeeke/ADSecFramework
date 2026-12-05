@{
    Id                = 'ADSF-ACC-005'
    Version           = '1.0'
    Name              = 'Préauthentification Kerberos désactivée'
    Category          = 'ACC'
    Severity          = 'High'
    Points            = 15
    Description       = 'Des comptes activés portent DONT_REQ_PREAUTH : n''importe qui peut demander une réponse chiffrée avec leur mot de passe et la casser hors ligne (AS-REP Roasting).'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_kerberos_properties_preauth'; Title = 'Comptes sans préauthentification Kerberos'; Nature = 'PointDeControle'; Level = 2; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1558.004')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFAccNoPreauth' }
    Collections       = @('users')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Retirer l''indicateur « ne pas demander la préauthentification Kerberos ».' }
    Risks             = 'Un client Kerberos ancien qui ne gère pas la préauthentification ne peut plus s''authentifier.'
    Prerequisites     = 'Vérifier l''usage du compte (client non Windows, appliance).'
    ExceptionsAllowed = $true
}
