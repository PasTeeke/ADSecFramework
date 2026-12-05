@{
    Id                = 'ADSF-ACC-003'
    Version           = '1.0'
    Name              = 'Comptes sans mot de passe obligatoire'
    Category          = 'ACC'
    Severity          = 'Medium'
    Points            = 5
    Description       = 'Des comptes activés portent l''indicateur PASSWD_NOTREQD : ils peuvent recevoir un mot de passe vide, quelle que soit la politique.'
    References        = @()
    Mitre             = @('T1078.002')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFAccPasswordNotRequired' }
    Collections       = @('users', 'computers')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Retirer l''indicateur PASSWD_NOTREQD, puis vérifier que le compte a un mot de passe conforme.' }
    Risks             = 'Faible : le compte garde son mot de passe actuel tant qu''il n''est pas changé.'
    Prerequisites     = 'Aucune : constat de configuration.'
    ExceptionsAllowed = $true
}
