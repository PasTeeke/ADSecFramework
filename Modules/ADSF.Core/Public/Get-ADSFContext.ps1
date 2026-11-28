function Get-ADSFContext {
    <#
    .SYNOPSIS
        Renvoie le contexte de la session de mission ouverte.
    .DESCRIPTION
        Le contexte est créé par Enter-ADSFMission et transmis à tous les autres modules :
        client, mission, mode, profil d'exécution, domaine, DC de référence, compte, machine
        d'exécution, dossier de sortie et résultats des contrôles d'ouverture.
        Les identifiants passés à Enter-ADSFMission n'y figurent pas : ils restent en mémoire
        dans le module et ne sont jamais écrits.
        Sans session ouverte, émet l'erreur non bloquante ADSF.CORE.003.
    .EXAMPLE
        (Get-ADSFContext).OutputPath
    .OUTPUTS
        ADSF.Context
    #>
    [CmdletBinding()]
    [OutputType('ADSF.Context')]
    param()

    if ($null -eq $script:ADSFContext) {
        $record = New-ADSFErrorRecord -Code 'ADSF.CORE.003'
        $PSCmdlet.WriteError($record)
        return
    }
    return $script:ADSFContext
}
