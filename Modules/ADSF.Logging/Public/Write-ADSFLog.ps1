function Write-ADSFLog {
    <#
    .SYNOPSIS
        Écrit un événement dans le journal chaîné de la session courante.
    .DESCRIPTION
        Ajoute une ligne JSONL chaînée (empreinte SHA-256 liée à la ligne précédente).
        Les valeurs de -Data et -Target sont normalisées : dates en UTC, secrets masqués
        (clés dont le nom contient Password, Pwd, Secret, Credential, Token ou Key ;
        objets PSCredential et SecureString).
        Le message est aussi émis en Verbose. Sans session ouverte, rien n'est écrit dans un
        fichier : le message n'est émis qu'en Verbose.
        Cette fonction écrit toujours, y compris quand l'appelant s'exécute avec -WhatIf :
        une simulation doit laisser une trace.
    .PARAMETER Message
        Message en français.
    .PARAMETER Level
        Debug, Info (défaut), Warning ou Error. Les niveaux inférieurs au niveau minimal de la
        session ne sont pas écrits.
    .PARAMETER Module
        Module émetteur, par exemple ADSF.Core.
    .PARAMETER Action
        Action journalisée, par exemple Mission.Enter ou Plan.Export.
    .PARAMETER Target
        Objet concerné (DN, SID, chemin...).
    .PARAMETER Data
        Données complémentaires (dictionnaire).
    .PARAMETER PlanId
        Identifiant du plan concerné.
    .PARAMETER OpId
        Identifiant de l'opération concernée.
    .PARAMETER RuleId
        Identifiant de la règle concernée.
    .PARAMETER PassThru
        Renvoie l'entrée écrite.
    .EXAMPLE
        Write-ADSFLog -Level Info -Module 'ADSF.Core' -Action 'Context.Create' -Message 'Contexte créé' -Data @{ Server = 'dc01.corp.exemple.fr' }
    .OUTPUTS
        ADSF.LogEntry, avec -PassThru.
    #>
    [CmdletBinding()]
    [OutputType('ADSF.LogEntry')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [AllowEmptyString()]
        [string]$Message,

        [ValidateSet('Debug', 'Info', 'Warning', 'Error')]
        [string]$Level = 'Info',

        [string]$Module = 'ADSF',

        [string]$Action,

        [AllowNull()]
        [object]$Target,

        [System.Collections.IDictionary]$Data,

        [string]$PlanId,

        [string]$OpId,

        [string]$RuleId,

        [switch]$PassThru
    )

    Write-Verbose -Message ('[ADSF][{0}][{1}] {2}' -f $Level, $Module, $Message)

    $session = $script:ADSFLogSession
    if ($null -eq $session) {
        Write-Debug -Message $script:Strings.NoActiveSession
        return
    }
    if ($script:LevelRank[$Level] -lt $script:LevelRank[$session.MinimumLevel]) {
        return
    }

    $lineParameters = @{
        Level   = $Level
        Message = $Message
        Module  = $Module
    }
    if ($PSBoundParameters.ContainsKey('Action')) { $lineParameters['Action'] = $Action }
    if ($PSBoundParameters.ContainsKey('Target')) { $lineParameters['Target'] = $Target }
    if ($PSBoundParameters.ContainsKey('Data')) { $lineParameters['Data'] = $Data }
    if ($PSBoundParameters.ContainsKey('PlanId')) { $lineParameters['PlanId'] = $PlanId }
    if ($PSBoundParameters.ContainsKey('OpId')) { $lineParameters['OpId'] = $OpId }
    if ($PSBoundParameters.ContainsKey('RuleId')) { $lineParameters['RuleId'] = $RuleId }

    $entry = Add-ADSFLogLine @lineParameters
    if ($PassThru) {
        return $entry
    }
}
