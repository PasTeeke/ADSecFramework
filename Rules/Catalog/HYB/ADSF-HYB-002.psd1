@{
    Id                = 'ADSF-HYB-002'
    Version           = '1.0'
    Name              = 'Droits de réplication des comptes de synchronisation Entra'
    Category          = 'HYB'
    Severity          = 'Medium'
    Points            = 5
    Description       = 'Les comptes de synchronisation (MSOL_ d''Entra Connect, provAgentgMSA d''Entra Cloud Sync) détiennent les droits de réplication des secrets, nécessaires à la synchronisation des hachages de mots de passe. Ces droits sont légitimes mais font de ces comptes des secrets Tier 0 : le constat sert à les porter en dérogation et à vérifier que leurs permissions ont été restreintes (Set-ADSyncRestrictedPermissions, Set-AADCloudSyncRestrictedPermissions).'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_permissions_naming_context'; Title = 'Permissions dangereuses sur la racine des naming contexts (chemins de contrôle)'; Nature = 'PointDeControle'; Level = 1; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
        @{ Source = 'Microsoft Learn'; Id = 'how-to-connect-configure-ad-ds-connector-account'; Title = 'Microsoft Entra Connect: Configure AD DS Connector Account Permissions (cité par le point de contrôle ANSSI)'; Nature = 'AvisEditeur'; Level = $null; Url = 'https://docs.microsoft.com/en-us/azure/active-directory/hybrid/how-to-connect-configure-ad-ds-connector-account'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1003.006')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFHybSyncReplication' }
    Collections       = @('permissions', 'tier0hints', 'users', 'serviceaccounts')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Restreindre les permissions du compte (Set-ADSyncRestrictedPermissions ou Set-AADCloudSyncRestrictedPermissions), puis porter le constat en dérogation.' }
    Risks             = 'La restriction des permissions retire l''héritage sur le compte : la vérifier sur un compte de test.'
    Prerequisites     = 'Aucune : constat de configuration.'
    ExceptionsAllowed = $true
}
