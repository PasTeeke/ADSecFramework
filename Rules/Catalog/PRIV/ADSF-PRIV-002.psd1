@{
    Id                = 'ADSF-PRIV-002'
    Version           = '1.0'
    Name              = 'Enterprise Admins non vide'
    Category          = 'PRIV'
    Severity          = 'High'
    Points            = 15
    Description       = 'Le groupe Enterprise Admins (RID 519 de la racine de forêt) contient au moins un membre. Les opérations à l''échelle de la forêt sont rares : le groupe doit rester vide hors de ces opérations.'
    References        = @()
    Mitre             = @('T1078.002')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFPrivEnterpriseAdminGroup' }
    Collections       = @('groups')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Retirer les membres du groupe Enterprise Admins et ne les y ajouter que pour une opération de forêt identifiée.' }
    Risks             = 'Une opération de forêt (ajout de domaine, site, approbation) échoue tant qu''aucun compte n''est remis dans le groupe.'
    Prerequisites     = 'Recenser les tâches planifiées et scripts qui utilisent un compte membre du groupe.'
    ExceptionsAllowed = $true
}
