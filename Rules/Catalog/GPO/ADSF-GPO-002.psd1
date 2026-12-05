@{
    Id                = 'ADSF-GPO-002'
    Version           = '1.0'
    Name              = 'GPO liées nulle part'
    Category          = 'GPO'
    Severity          = 'Info'
    Points            = 0
    Description       = 'Des GPO ne sont liées à aucun site, domaine ni OU : elles ne s''appliquent pas mais encombrent l''inventaire.'
    References        = @()
    Mitre             = @()
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFGpoUnlinked' }
    Collections       = @('gpos', 'gpolinks')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Sauvegarder puis supprimer les GPO inutiles.' }
    Risks             = 'Une GPO liée dans un autre domaine de la forêt (lien hors du périmètre) serait supprimée à tort.'
    Prerequisites     = 'Vérifier les liens dans les autres domaines de la forêt.'
    ExceptionsAllowed = $true
}
