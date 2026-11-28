function Stop-ADSFLogSession {
    <#
    .SYNOPSIS
        Ferme le journal de la session courante et calcule son empreinte finale.
    .DESCRIPTION
        Écrit une dernière ligne (Session.Stop), puis un fichier de clôture
        <journal>.final.json contenant le nombre de lignes et l'empreinte finale.
        Ce fichier permet à Test-ADSFLogIntegrity de détecter un journal tronqué
        ou prolongé après sa fermeture. L'empreinte finale est à reprendre dans le
        rapport remis au client.
    .EXAMPLE
        $session = Stop-ADSFLogSession
        $session.FinalHash
    .OUTPUTS
        ADSF.LogSession
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType('ADSF.LogSession')]
    param()

    $session = $script:ADSFLogSession
    if ($null -eq $session) {
        Write-Warning -Message $script:Strings.NoSessionToStop
        return
    }
    if (-not $PSCmdlet.ShouldProcess($session.Path, $script:Strings.ShouldProcessStop)) {
        return
    }

    $data = [ordered]@{
        Lines = $session.Seq + 1
    }
    $null = Add-ADSFLogLine -Level 'Info' -Message $script:Strings.SessionStopMessage -Module 'ADSF.Logging' -Action 'Session.Stop' -Data $data

    $session.Closed = $true
    $session.FinalHash = $session.LastHash

    $final = [ordered]@{
        RunId     = $session.RunId
        Lines     = $session.Seq
        FinalHash = $session.FinalHash
        ClosedAt  = Get-ADSFUtcTimestamp
    }
    $finalJson = ConvertTo-Json -InputObject $final -Depth 3
    [System.IO.File]::WriteAllText($session.Path + '.final.json', $finalJson, $script:Utf8NoBom)

    Write-Verbose -Message ($script:Strings.SessionStopped -f $session.Path, $session.Seq, $session.FinalHash)
    $script:ADSFLogSession = $null
    return $session
}
