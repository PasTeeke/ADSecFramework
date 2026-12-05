@{
    Id                = 'ADSF-PRIV-008'
    Version           = '1.0'
    Name              = 'adminCount sur un compte qui n''est plus privilégié'
    Category          = 'PRIV'
    Severity          = 'Low'
    Points            = 1
    Description       = 'Des comptes portent adminCount=1 sans être membres effectifs d''un groupe d''administration. Ils gardent les ACL d''AdminSDHolder, ce qui masque l''historique et gêne la délégation.'
    References        = @()
    Mitre             = @('T1078.002')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFPrivAdminCountOrphan' }
    Collections       = @('groups', 'users')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Remettre adminCount à 0 et réactiver l''héritage des permissions sur ces comptes.' }
    Risks             = 'Le compte reprend les permissions héritées de son OU : une délégation trop large sur l''OU s''applique alors à lui.'
    Prerequisites     = 'Vérifier les délégations de l''OU parente avant de réactiver l''héritage.'
    ExceptionsAllowed = $true
}
