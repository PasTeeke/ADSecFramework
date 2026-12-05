@{
    Id                = 'ADSF-KRB-004'
    Version           = '1.0'
    Name              = 'Comptes à SPN sans clés AES'
    Category          = 'KRB'
    Severity          = 'High'
    Points            = 15
    Description       = 'Des comptes portant un SPN n''annoncent pas AES dans msDS-SupportedEncryptionTypes, ou ont un mot de passe antérieur à la création du groupe Read-only Domain Controllers (indice d''un domaine passé au niveau 2008 sans changement du mot de passe, donc sans clé AES).'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_kerberos_properties_encryption'; Title = 'Algorithmes de chiffrement supportés par les comptes de service'; Nature = 'PointDeControle'; Level = 3; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1558.003')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFKrbServiceAccountAesKey' }
    Collections       = @('users', 'serviceaccounts', 'groups')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Renseigner AES dans msDS-SupportedEncryptionTypes puis réinitialiser le mot de passe du compte.' }
    Risks             = 'Une application qui n''accepte que RC4 cesse de s''authentifier.'
    Prerequisites     = 'Aucun événement KDCSVC 201 à 209 inexpliqué sur la période d''observation.'
    ExceptionsAllowed = $true
}
