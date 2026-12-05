@{
    Id                = 'ADSF-PRIV-001'
    Version           = '1.0'
    Name              = 'Schema Admins non vide'
    Category          = 'PRIV'
    Severity          = 'High'
    Points            = 15
    Description       = 'Le groupe Schema Admins (RID 518 de la racine de forêt) contient au moins un membre. Ce groupe ne sert qu''aux extensions de schéma ; il doit rester vide en dehors de ces opérations.'
    References        = @()
    Mitre             = @('T1078.002')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFPrivSchemaAdminGroup' }
    Collections       = @('groups')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Retirer les membres du groupe Schema Admins ; les y remettre le temps d''une extension de schéma, puis les retirer.' }
    Risks             = 'Une extension de schéma prévue (Exchange, Windows LAPS) échoue tant qu''aucun compte n''est remis dans le groupe.'
    Prerequisites     = 'Vérifier avec l''équipe d''exploitation qu''aucune extension de schéma n''est en cours.'
    ExceptionsAllowed = $true
}
