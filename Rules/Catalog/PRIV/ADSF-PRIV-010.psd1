@{
    Id                = 'ADSF-PRIV-010'
    Version           = '1.0'
    Name              = 'Boucles d''imbrication de groupes'
    Category          = 'PRIV'
    Severity          = 'Low'
    Points            = 1
    Description       = 'Des groupes sont membres d''eux-mêmes par imbrication (A dans B, B dans A). Ces boucles rendent le calcul des droits effectifs difficile et masquent des chemins d''accès.'
    References        = @(
        @{ Source = 'ANSSI, points de contrôle Active Directory'; Id = 'vuln_group_loop'; Title = 'Présences de boucles d''imbrication de groupes'; Nature = 'PointDeControle'; Level = 4; Url = 'https://cert.cyber.gouv.fr/uploads/ad_checklist.html'; Consulted = '2026-12-05' }
    )
    Mitre             = @()
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFPrivGroupLoop' }
    Collections       = @('groups')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Retirer l''appartenance qui ferme la boucle, après analyse des droits donnés par chaque groupe.' }
    Risks             = 'Des membres perdent les droits qu''ils tenaient de la boucle.'
    Prerequisites     = 'Aucune : constat de configuration.'
    ExceptionsAllowed = $true
}
