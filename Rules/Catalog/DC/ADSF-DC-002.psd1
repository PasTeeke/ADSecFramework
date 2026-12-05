@{
    Id                = 'ADSF-DC-002'
    Version           = '1.0'
    Name              = 'DC dont le support se termine bientôt'
    Category          = 'DC'
    Severity          = 'Low'
    Points            = 1
    Description       = 'Des DC fonctionnent sous une version de Windows Server dont le support étendu Microsoft se termine dans moins de EndOfSupportWarningDays jours après la date du snapshot.'
    References        = @(
        @{ Source = 'Microsoft Lifecycle'; Id = 'windows-server-2016'; Title = 'Windows Server 2016'; Nature = 'AvisEditeur'; Level = $null; Url = 'https://learn.microsoft.com/en-us/lifecycle/products/windows-server-2016'; Consulted = '2026-12-05' }
        @{ Source = 'Microsoft Lifecycle'; Id = 'windows-server-2019'; Title = 'Windows Server 2019'; Nature = 'AvisEditeur'; Level = $null; Url = 'https://learn.microsoft.com/en-us/lifecycle/products/windows-server-2019'; Consulted = '2026-12-05' }
        @{ Source = 'Microsoft Lifecycle'; Id = 'windows-server-2022'; Title = 'Windows Server 2022'; Nature = 'AvisEditeur'; Level = $null; Url = 'https://learn.microsoft.com/en-us/lifecycle/products/windows-server-2022'; Consulted = '2026-12-05' }
        @{ Source = 'Microsoft Lifecycle'; Id = 'windows-server-2025'; Title = 'Windows Server 2025'; Nature = 'AvisEditeur'; Level = $null; Url = 'https://learn.microsoft.com/en-us/lifecycle/products/windows-server-2025'; Consulted = '2026-12-05' }
    )
    Mitre             = @()
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFDcEndOfSupport' }
    Collections       = @('topology')
    Parameters        = @{ EndOfSupportWarningDays = 365 }
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Planifier le remplacement de ces DC avant la fin du support.' }
    Risks             = 'Aucun dans l''immédiat : constat de planification.'
    Prerequisites     = 'Aucune : constat de configuration.'
    ExceptionsAllowed = $true
}
