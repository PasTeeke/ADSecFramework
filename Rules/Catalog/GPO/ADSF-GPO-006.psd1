@{
    Id                = 'ADSF-GPO-006'
    Version           = '1.0'
    Name              = 'Paramètres contradictoires entre GPO liées au même conteneur'
    Category          = 'GPO'
    Severity          = 'Low'
    Points            = 1
    Description       = 'Des GPO liées (liens activés) au même conteneur définissent la même clé de GptTmpl.inf avec des valeurs différentes : seul l''ordre des liens décide de la valeur appliquée.'
    References        = @()
    Mitre             = @()
    Applicability     = @{ MinDomainLevel = $null; Modes = @('Audit') }
    Detection         = @{ Level = 'Directory'; Function = 'Test-ADSFGpoConflict' }
    Collections       = @('sysvol', 'gpolinks')
    Parameters        = @{}
    Remediation       = @{ Type = 'Manual'; Function = $null; Manual = 'Regrouper le paramètre dans une seule GPO et le retirer des autres.' }
    Risks             = 'La valeur effective change si la GPO conservée n''est pas celle qui gagnait.'
    Prerequisites     = 'Relever la valeur effective (gpresult) sur un poste de chaque population.'
    ExceptionsAllowed = $true
}
