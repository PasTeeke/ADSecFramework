@{
    Id                = 'ADSF-PRIV-005'
    Version           = '1.0'
    Name              = 'DnsAdmins non vide'
    Category          = 'PRIV'
    Severity          = 'High'
    Points            = 15
    Description       = 'Le groupe DnsAdmins contient des membres. Ses membres peuvent faire charger une DLL par le service DNS des DC, donc prendre le contrôle du domaine.'
    References        = @()
    Mitre             = @('T1078.002')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFPrivDnsAdminGroup' }
    Collections       = @('groups', 'users')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Vider DnsAdmins ; confier l''administration DNS aux administrateurs du Tier 0.' }
    Risks             = 'Les équipes réseau perdent la gestion des zones DNS.'
    Prerequisites     = 'Recenser les personnes qui administrent le DNS et prévoir un autre mode de délégation.'
    ExceptionsAllowed = $true
}
