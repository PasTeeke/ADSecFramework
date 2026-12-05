@{
    Id                = 'ADSF-KRB-008'
    Version           = '1.0'
    Name              = 'Comptes limités à DES'
    Category          = 'KRB'
    Severity          = 'High'
    Points            = 15
    Description       = 'Des comptes activés portent USE_DES_KEY_ONLY, ou n''annoncent que des types de chiffrement DES dans msDS-SupportedEncryptionTypes.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_kerberos_properties_deskey'; Title = 'Comptes utilisateurs avec un chiffrement Kerberos faible'; Nature = 'PointDeControle'; Level = 2; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1558')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFKrbDesOnly' }
    Collections       = @('users', 'computers')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Retirer USE_DES_KEY_ONLY et annoncer AES, puis changer le mot de passe du compte.' }
    Risks             = 'Une application qui n''accepte que DES cesse de fonctionner (DES est désactivé par défaut depuis Windows 7 et 2008 R2).'
    Prerequisites     = 'Identifier l''application qui utilise le compte.'
    ExceptionsAllowed = $true
}
