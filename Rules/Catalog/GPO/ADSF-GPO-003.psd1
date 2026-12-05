@{
    Id                = 'ADSF-GPO-003'
    Version           = '1.0'
    Name              = 'GPO vides'
    Category          = 'GPO'
    Severity          = 'Info'
    Points            = 0
    Description       = 'Des GPO n''ont aucune extension côté ordinateur ni côté utilisateur, et leurs versions sont à 0.'
    References        = @()
    Mitre             = @()
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFGpoEmpty' }
    Collections       = @('gpos')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Supprimer les GPO vides après vérification.' }
    Risks             = 'Aucun : la GPO ne porte aucun paramètre.'
    Prerequisites     = 'Aucune : constat de configuration.'
    ExceptionsAllowed = $true
}
