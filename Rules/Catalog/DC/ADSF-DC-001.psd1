@{
    Id                = 'ADSF-DC-001'
    Version           = '1.0'
    Name              = 'DC sous un système hors support'
    Category          = 'DC'
    Severity          = 'High'
    Points            = 15
    Description       = 'Des DC fonctionnent sous une version de Windows Server dont le support étendu Microsoft est terminé à la date du snapshot (les mises à jour de sécurité étendues payantes ne sont pas prises en compte).'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_dc_obsolete'; Title = 'DC/RODC ayant un système d''exploitation obsolète'; Nature = 'PointDeControle'; Level = 1; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
        @{ Source = 'Microsoft Lifecycle'; Id = 'windows-server-2008-r2'; Title = 'Windows Server 2008 R2'; Nature = 'AvisEditeur'; Level = $null; Url = 'https://learn.microsoft.com/en-us/lifecycle/products/windows-server-2008-r2'; Consulted = '2026-12-05' }
        @{ Source = 'Microsoft Lifecycle'; Id = 'windows-server-2012'; Title = 'Windows Server 2012'; Nature = 'AvisEditeur'; Level = $null; Url = 'https://learn.microsoft.com/en-us/lifecycle/products/windows-server-2012'; Consulted = '2026-12-05' }
        @{ Source = 'Microsoft Lifecycle'; Id = 'windows-server-2012-r2'; Title = 'Windows Server 2012 R2'; Nature = 'AvisEditeur'; Level = $null; Url = 'https://learn.microsoft.com/en-us/lifecycle/products/windows-server-2012-r2'; Consulted = '2026-12-05' }
    )
    Mitre             = @()
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFDcObsoleteSystem' }
    Collections       = @('topology')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Remplacer ces DC par des DC sous une version supportée, puis les rétrograder.' }
    Risks             = 'La rétrogradation d''un DC qui porte des rôles FSMO ou des services (DNS, DHCP) demande de les transférer avant.'
    Prerequisites     = 'Inventaire des rôles et services portés par chaque DC.'
    ExceptionsAllowed = $true
}
