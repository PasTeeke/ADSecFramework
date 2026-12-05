@{
    Id                = 'ADSF-GPO-004'
    Version           = '1.0'
    Name              = 'Incohérence entre annuaire et SYSVOL pour une GPO'
    Category          = 'GPO'
    Severity          = 'Low'
    Points            = 1
    Description       = 'Des GPO ont des versions différentes dans l''annuaire et dans SYSVOL (GPT.INI), un dossier SYSVOL absent, ou un dossier SYSVOL sans objet dans l''annuaire.'
    References        = @()
    Mitre             = @()
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFGpoSysvolMismatch' }
    Collections       = @('gpos', 'sysvol')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Vérifier la réplication SYSVOL (DFSR), puis supprimer les dossiers orphelins et réenregistrer les GPO incohérentes.' }
    Risks             = 'La suppression d''un dossier orphelin est définitive : le sauvegarder avant.'
    Prerequisites     = 'État de la réplication DFSR entre les DC.'
    ExceptionsAllowed = $true
}
