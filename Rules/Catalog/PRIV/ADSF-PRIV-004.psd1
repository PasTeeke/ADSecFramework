@{
    Id                = 'ADSF-PRIV-004'
    Version           = '1.0'
    Name              = 'Groupes opérateurs non vides'
    Category          = 'PRIV'
    Severity          = 'Medium'
    Points            = 5
    Description       = 'Les groupes Account Operators, Server Operators, Print Operators ou Backup Operators contiennent des comptes. Ces groupes donnent des droits sur les DC ou sur les comptes, et doivent rester vides.'
    References        = @()
    Mitre             = @('T1078.002')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFPrivOperatorGroup' }
    Collections       = @('groups', 'users')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Vider les groupes opérateurs et remplacer leur usage par des délégations ciblées.' }
    Risks             = 'Une sauvegarde ou une tâche d''exploitation qui repose sur ces groupes échoue.'
    Prerequisites     = 'Identifier les logiciels de sauvegarde et scripts qui utilisent ces comptes.'
    ExceptionsAllowed = $true
}
