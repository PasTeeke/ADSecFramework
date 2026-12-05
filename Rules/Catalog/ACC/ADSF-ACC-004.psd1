@{
    Id                = 'ADSF-ACC-004'
    Version           = '1.0'
    Name              = 'Chiffrement réversible des mots de passe'
    Category          = 'ACC'
    Severity          = 'High'
    Points            = 15
    Description       = 'Des comptes portent ENCRYPTED_TEXT_PWD_ALLOWED, ou la politique par défaut ou une PSO active le chiffrement réversible : le mot de passe est stocké sous une forme récupérable.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_reversible_password_priv_uac'; Title = 'Comptes privilégiés ayant leur mot de passe stocké de manière réversible'; Nature = 'PointDeControle'; Level = 3; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1078.002')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFAccReversiblePassword' }
    Collections       = @('users', 'passwordpolicies')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Désactiver le chiffrement réversible (compte et politiques), puis faire changer le mot de passe des comptes concernés.' }
    Risks             = 'Une application qui exige le mot de passe en clair (authentification Digest, CHAP) cesse de fonctionner.'
    Prerequisites     = 'Identifier les applications qui utilisent l''authentification Digest ou CHAP.'
    ExceptionsAllowed = $true
}
