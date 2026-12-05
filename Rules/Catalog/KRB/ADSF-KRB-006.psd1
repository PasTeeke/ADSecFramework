@{
    Id                = 'ADSF-KRB-006'
    Version           = '1.0'
    Name              = 'Comptes utilisateurs avec SPN'
    Category          = 'KRB'
    Severity          = 'Medium'
    Points            = 5
    Description       = 'Des comptes utilisateurs activés portent un SPN : n''importe quel utilisateur authentifié peut demander un ticket de service et casser le mot de passe hors ligne (Kerberoasting).'
    References        = @()
    Mitre             = @('T1558.003')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFKrbUserSpn' }
    Collections       = @('users')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Remplacer ces comptes par des gMSA, ou leur donner un mot de passe long et aléatoire changé régulièrement.' }
    Risks             = 'La migration vers un gMSA demande l''arrêt et la reconfiguration du service.'
    Prerequisites     = 'Recenser les services qui utilisent chaque compte.'
    ExceptionsAllowed = $true
}
