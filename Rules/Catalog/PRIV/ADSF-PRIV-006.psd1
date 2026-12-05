@{
    Id                = 'ADSF-PRIV-006'
    Version           = '1.0'
    Name              = 'Comptes privilégiés hors Protected Users'
    Category          = 'PRIV'
    Severity          = 'Medium'
    Points            = 5
    Description       = 'Des comptes utilisateurs privilégiés ne sont pas membres du groupe Protected Users (RID 525). Ce groupe interdit NTLM, la délégation, DES et RC4 pour ses membres et limite la durée des tickets.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_protected_users'; Title = 'Comptes privilégiés non membres du groupe Protected Users'; Nature = 'PointDeControle'; Level = 3; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1550.003')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFPrivProtectedUserGroup' }
    Collections       = @('groups', 'users')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Ajouter les comptes d''administration du Tier 0 à Protected Users, jamais les comptes de service ni les gMSA.' }
    Risks             = 'Un compte membre ne peut plus utiliser NTLM, RC4 ni la délégation : une application ancienne peut refuser la connexion.'
    Prerequisites     = 'Journaux NTLM et Kerberos (RC4) des comptes visés sans authentification bloquante sur la période d''observation.'
    ExceptionsAllowed = $true
}
