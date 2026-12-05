@{
    Id                = 'ADSF-ACC-009'
    Version           = '1.0'
    Name              = 'Politique de mots de passe par défaut faible'
    Category          = 'ACC'
    Severity          = 'Medium'
    Points            = 5
    Description       = 'La politique de mots de passe du domaine impose une longueur minimale inférieure au seuil MinPasswordLength du profil client, ou n''impose pas la complexité.'
    References        = @()
    Mitre             = @('T1110.002')
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFAccDefaultPasswordPolicy' }
    Collections       = @('passwordpolicies')
    Parameters        = @{ MinPasswordLength = 12 }
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Relever la longueur minimale dans la GPO de domaine, ou appliquer des PSO plus strictes aux populations concernées.' }
    Risks             = 'Les utilisateurs doivent choisir un mot de passe plus long au prochain changement.'
    Prerequisites     = 'Prévenir les utilisateurs et le support avant l''entrée en vigueur.'
    ExceptionsAllowed = $true
}
