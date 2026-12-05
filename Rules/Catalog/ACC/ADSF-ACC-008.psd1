@{
    Id                = 'ADSF-ACC-008'
    Version           = '1.0'
    Name              = 'Pre-Windows 2000 Compatible Access ouvert à tous'
    Category          = 'ACC'
    Severity          = 'Medium'
    Points            = 5
    Description       = 'Le groupe Pre-Windows 2000 Compatible Access (S-1-5-32-554) contient Anonymous (S-1-5-7) ou Everyone (S-1-1-0) : des lectures de l''annuaire sont possibles sans authentification.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_compatible_2000_anonymous'; Title = 'Le groupe "Pre-Windows 2000 Compatible Access" contient "Anonymous"'; Nature = 'PointDeControle'; Level = 2; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1087.002')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFAccPreWindows2000' }
    Collections       = @('groups')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Retirer Anonymous et Everyone du groupe ; laisser Authenticated Users si des applications anciennes l''exigent.' }
    Risks             = 'Une application ancienne qui lit l''annuaire sans authentification cesse de fonctionner.'
    Prerequisites     = 'Journaux des connexions LDAP anonymes sur les DC sans application légitime.'
    ExceptionsAllowed = $true
}
