@{
    Id                = 'ADSF-ACC-012'
    Version           = '1.0'
    Name              = 'Historique de SID suspect'
    Category          = 'ACC'
    Severity          = 'Critical'
    Points            = 40
    Description       = 'Des comptes ou groupes portent dans sIDHistory un SID du domaine lui-même ou un SID bien connu d''administration (RID inférieur à 1000, groupes intégrés) : signe d''une injection de SID.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_sidhistory_dangerous'; Title = 'Comptes ou groupes ayant un historique de SID d''apparence non conforme'; Nature = 'PointDeControle'; Level = 2; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1134.005')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFAccSidHistoryDangerous' }
    Collections       = @('users', 'computers', 'groups')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Traiter comme un incident : vider sIDHistory, enquêter sur l''origine, changer les secrets du domaine si l''injection est avérée.' }
    Risks             = 'Faible : un historique légitime ne porte pas ces SID.'
    Prerequisites     = 'Aucun : à traiter sans attendre.'
    ExceptionsAllowed = $false
}
