@{
    Id                = 'ADSF-TIER-002'
    Version           = '1.0'
    Name              = 'Groupe d''un tier imbriqué dans un groupe d''un autre tier'
    Category          = 'TIER'
    Severity          = 'High'
    Points            = 15
    Description       = 'Un groupe rattaché à un tier est membre d''un groupe d''un autre tier : ses membres reçoivent des droits hors de leur tier. Règle du modèle de tiering : Non applicable tant qu''aucun modèle de tiering n''est déclaré pour le client (lot 5).'
    References        = @()
    Mitre             = @('T1078.002')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFTierCrossNesting' }
    Collections       = @('groups')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Retirer l''imbrication et accorder les droits nécessaires par un groupe du bon tier.' }
    Risks             = 'Les membres perdent les droits qu''ils tenaient de l''imbrication.'
    Prerequisites     = 'Recenser l''usage des droits donnés par l''imbrication.'
    ExceptionsAllowed = $true
}
