@{
    Id                = 'ADSF-PRIV-007'
    Version           = '1.0'
    Name              = 'Comptes privilégiés délégables'
    Category          = 'PRIV'
    Severity          = 'High'
    Points            = 15
    Description       = 'Des comptes utilisateurs privilégiés n''ont pas l''indicateur « le compte est sensible et ne peut pas être délégué » (NOT_DELEGATED) : un service en délégation peut usurper leur identité.'
    References        = @()
    Mitre             = @('T1558')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFPrivDelegable' }
    Collections       = @('groups', 'users')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Cocher « le compte est sensible et ne peut pas être délégué » sur tous les comptes d''administration.' }
    Risks             = 'Une application qui délègue l''identité d''un administrateur cesse de fonctionner pour ce compte.'
    Prerequisites     = 'Vérifier qu''aucun service en délégation n''est utilisé avec un compte d''administration.'
    ExceptionsAllowed = $true
}
