@{
    Id                = 'ADSF-GPO-001'
    Version           = '1.0'
    Name              = 'Mot de passe dans les préférences de GPO'
    Category          = 'GPO'
    Severity          = 'Critical'
    Points            = 40
    Description       = 'Des fichiers de préférences de GPO dans SYSVOL contiennent un attribut cpassword. La clé de chiffrement est publique : tout utilisateur authentifié peut lire le mot de passe. Le correctif MS14-025 empêche d''en créer de nouveaux mais ne supprime pas les anciens.'
    References        = @(
        @{ Source = 'Microsoft, bulletin de sécurité'; Id = 'MS14-025 (KB2962486)'; Title = 'Vulnerability in Group Policy Preferences Could Allow Elevation of Privilege'; Nature = 'AvisEditeur'; Level = $null; Url = 'https://learn.microsoft.com/en-us/security-updates/securitybulletins/2014/ms14-025'; Consulted = '2026-12-05' }
    )
    Mitre             = @('T1552.006')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFGpoCpassword' }
    Collections       = @('sysvol')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Supprimer les préférences qui contiennent un mot de passe, puis changer le mot de passe des comptes concernés : il doit être considéré comme connu.' }
    Risks             = 'Le paramètre porté par la préférence (compte local, tâche planifiée, lecteur) n''est plus appliqué.'
    Prerequisites     = 'Aucun : à traiter sans attendre.'
    ExceptionsAllowed = $false
}
