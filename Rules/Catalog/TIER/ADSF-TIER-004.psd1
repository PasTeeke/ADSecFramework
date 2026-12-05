@{
    Id                = 'ADSF-TIER-004'
    Version           = '1.0'
    Name              = 'Connexions d''un compte Tier 0 sur un actif Tier 1 ou Tier 2'
    Category          = 'TIER'
    Severity          = 'Critical'
    Points            = 40
    Description       = 'Un compte d''administration du Tier 0 a ouvert une session sur un serveur ou un poste d''un tier inférieur : ses secrets sont exposés sur cet actif. Règle de niveau hôte : Non évaluée jusqu''à la collecte des journaux (lot 3b).'
    References        = @()
    Mitre             = @('T1078.002', 'T1003')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Host'; Function = $null }
    Collections       = @()
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Interdire l''ouverture de session des comptes Tier 0 sur les actifs Tier 1 et Tier 2 (GPO de restriction) et utiliser des postes d''administration dédiés.' }
    Risks             = 'Les procédures d''administration qui reposaient sur ces connexions doivent passer par un compte du bon tier.'
    Prerequisites     = 'Journaux d''ouverture de session (4624) des comptes Tier 0 sur la période d''observation.'
    ExceptionsAllowed = $true
}
