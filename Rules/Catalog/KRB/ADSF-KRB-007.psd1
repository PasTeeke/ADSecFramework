@{
    Id                = 'ADSF-KRB-007'
    Version           = '1.0'
    Name              = 'Comptes privilégiés avec SPN'
    Category          = 'KRB'
    Severity          = 'Critical'
    Points            = 40
    Description       = 'Des comptes utilisateurs privilégiés portent un SPN : leur mot de passe peut être attaqué hors ligne par tout utilisateur authentifié.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_spn_priv'; Title = 'Comptes privilégiés avec SPN'; Nature = 'PointDeControle'; Level = 1; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1558.003')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFKrbPrivilegedSpn' }
    Collections       = @('groups', 'users')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Retirer le SPN du compte privilégié, ou retirer le compte des groupes d''administration et le remplacer par un gMSA.' }
    Risks             = 'Le service qui utilise le SPN cesse de fonctionner.'
    Prerequisites     = 'Recenser le service rattaché au SPN.'
    ExceptionsAllowed = $true
}
