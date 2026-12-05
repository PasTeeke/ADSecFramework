@{
    Id                = 'ADSF-ACL-006'
    Version           = '1.0'
    Name              = 'Héritage des GPO bloqué sur une OU qui contient des comptes privilégiés'
    Category          = 'ACL'
    Severity          = 'Medium'
    Points            = 5
    Description       = 'Une OU dont l''héritage des GPO est bloqué contient, directement ou dans ses sous-OU, des comptes privilégiés. Les GPO de sécurité liées plus haut (racine du domaine) ne s''y appliquent pas, sauf si elles sont appliquées de force (Enforced).'
    References        = @()
    Mitre             = @('T1484.001')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFAclBlockedInheritance' }
    Collections       = @('ous', 'groups', 'users')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Rétablir l''héritage sur l''OU, ou appliquer de force (Enforced) les GPO de sécurité nécessaires.' }
    Risks             = 'Des GPO jusque-là bloquées s''appliquent aux objets de l''OU et peuvent changer leur configuration.'
    Prerequisites     = 'Lister les GPO qui s''appliqueraient (gpresult ou modélisation de stratégie de groupe) avant de rétablir l''héritage.'
    ExceptionsAllowed = $true
}
