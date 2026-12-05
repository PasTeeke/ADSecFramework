@{
    Id                = 'ADSF-PRIV-003'
    Version           = '1.0'
    Name              = 'Trop de comptes d''administration du domaine'
    Category          = 'PRIV'
    Severity          = 'Medium'
    Points            = 5
    Description       = 'Le nombre de comptes membres effectifs (récursifs ou par groupe principal) de Domain Admins dépasse le seuil MaxDomainAdmins du profil client.'
    References        = @()
    Mitre             = @('T1078.002')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFPrivDomainAdminCount' }
    Collections       = @('groups', 'users')
    Parameters        = @{ MaxDomainAdmins = 10 }
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Réduire les membres de Domain Admins aux seuls comptes d''administration du Tier 0 ; déléguer les autres tâches par des groupes dédiés.' }
    Risks             = 'Un compte retiré perd des droits utilisés par une tâche planifiée ou un service.'
    Prerequisites     = 'Recenser l''usage de chaque compte (connexions, services, tâches planifiées) avant retrait.'
    ExceptionsAllowed = $true
}
