@{
    Id                = 'ADSF-HYB-001'
    Version           = '1.0'
    Name              = 'Serveur ou compte de synchronisation Entra exposé hors Tier 0'
    Category          = 'HYB'
    Severity          = 'Critical'
    Points            = 40
    Description       = 'Le serveur Entra Connect (nom lu dans la description du compte MSOL_) et les comptes de synchronisation détiennent les droits de réplication des secrets : ce sont des actifs Tier 0. Une identité hors Tier 0 a un chemin de contrôle vers eux. Le chemin est donné étape par étape.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_permissions_naming_context'; Title = 'Permissions dangereuses sur la racine des naming contexts (chemins de contrôle)'; Nature = 'PointDeControle'; Level = 1; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1556.007')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFHybSyncServerExposure' }
    Collections       = @('permissions', 'groups', 'users', 'computers', 'tier0hints')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Couper le chemin au premier droit, et administrer le serveur Entra Connect comme un contrôleur de domaine (OU, GPO et comptes du Tier 0).' }
    Risks             = 'Les équipes qui administraient le serveur de synchronisation perdent leur accès.'
    Prerequisites     = 'Recenser les comptes qui administrent le serveur Entra Connect et ses tâches planifiées.'
    ExceptionsAllowed = $true
}
