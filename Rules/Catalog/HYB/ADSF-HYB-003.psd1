@{
    Id                = 'ADSF-HYB-003'
    Version           = '1.0'
    Name              = 'Clé Kerberos du compte AZUREADSSOACC ancienne'
    Category          = 'HYB'
    Severity          = 'Medium'
    Points            = 5
    Description       = 'Le mot de passe du compte ordinateur AZUREADSSOACC, qui porte la clé de déchiffrement Kerberos du SSO transparent Entra ID, n''a pas changé depuis plus de SsoKeyMaxAgeDays jours. Microsoft recommande de renouveler cette clé au moins tous les 30 jours (Update-AzureADSSOForest).'
    References        = @(
        @{ Source = 'Microsoft Learn'; Id = 'how-to-connect-sso-faq'; Title = 'Microsoft Entra seamless single sign-on: Frequently asked questions'; Nature = 'AvisEditeur'; Level = $null; Url = 'https://learn.microsoft.com/en-us/entra/identity/hybrid/connect/how-to-connect-sso-faq'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1558')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFHybSsoKeyAge' }
    Collections       = @('tier0hints')
    Parameters        = @{ SsoKeyMaxAgeDays = 30 }
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Renouveler la clé avec Update-AzureADSSOForest, depuis le serveur Entra Connect, et planifier ce renouvellement.' }
    Risks             = 'Les tickets Kerberos émis avec l''ancienne clé restent valides jusqu''à leur expiration ; aucune coupure attendue.'
    Prerequisites     = 'Aucune : constat de configuration.'
    ExceptionsAllowed = $true
}
