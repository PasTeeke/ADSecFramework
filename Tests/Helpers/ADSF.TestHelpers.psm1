#Requires -Version 5.1
<#
    Fonctions communes aux tests Pester d'ADSecFramework.
    Compatibles Windows PowerShell 5.1 et PowerShell 7.x, sous Windows comme sous Linux.
#>
Set-StrictMode -Version Latest

$script:RepositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
$script:Utf8NoBom = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
$script:SavedWarningPreference = $null

# Modules qui ne doivent jamais écrire dans l'annuaire ni dans les GPO.
# Seul ADSF.Plan (lot ultérieur) appliquera les plans approuvés.
$script:ReadOnlyModules = @('ADSF.Logging', 'ADSF.Configuration', 'ADSF.Core', 'ADSF.Discovery', 'ADSF.Inventory', 'ADSF.Rules', 'ADSF.Reporting', 'ADSF.Audit')

function Disable-ADSFTestWarning {
    <#
    .SYNOPSIS
        Masque les avertissements pendant les tests unitaires.
    .DESCRIPTION
        Les tests jouent exprès des situations qui produisent des avertissements (intégrité non
        vérifiable, compte sans privilège, machine non approuvée) : affichés, ils font croire à
        un problème. La préférence globale $WarningPreference passe à SilentlyContinue ; elle est
        vue par les fonctions des modules (contrairement à $PSDefaultParameterValues, dont chaque
        module garde sa copie). -WarningVariable capture toujours les avertissements, et un
        -WarningAction explicite reste prioritaire. Enable-ADSFTestWarning rétablit la valeur.
    #>
    [CmdletBinding()]
    param()
    $script:SavedWarningPreference = Get-Variable -Name 'WarningPreference' -Scope Global -ValueOnly
    Set-Variable -Name 'WarningPreference' -Scope Global -Value 'SilentlyContinue'
}

function Enable-ADSFTestWarning {
    <#
    .SYNOPSIS
        Rétablit l'affichage des avertissements masqués par Disable-ADSFTestWarning.
    #>
    [CmdletBinding()]
    param()
    if ($null -ne $script:SavedWarningPreference) {
        Set-Variable -Name 'WarningPreference' -Scope Global -Value $script:SavedWarningPreference
    }
}

function Get-ADSFTestRepositoryRoot {
    <#
    .SYNOPSIS
        Racine du dépôt ADSecFramework.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    return $script:RepositoryRoot
}

function Get-ADSFTestReadOnlyModule {
    <#
    .SYNOPSIS
        Noms des modules en lecture seule vis-à-vis de l'annuaire.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()
    return $script:ReadOnlyModules
}

function Get-ADSFTestSourceFile {
    <#
    .SYNOPSIS
        Fichiers PowerShell du dépôt.
    .PARAMETER Scope
        Product : fichiers livrés (racine, Modules, Rules, Config).
        All     : fichiers livrés, Build et Tests.
    .PARAMETER Extension
        Extensions à retenir.
    #>
    [CmdletBinding()]
    [OutputType([System.IO.FileInfo])]
    param(
        [ValidateSet('Product', 'All')]
        [string]$Scope = 'All',

        [string[]]$Extension = @('.ps1', '.psm1', '.psd1')
    )

    $folders = @('Modules', 'Rules', 'Config')
    if ($Scope -eq 'All') {
        $folders += @('Build', 'Tests')
    }
    $files = [System.Collections.Generic.List[System.IO.FileInfo]]::new()
    foreach ($file in Get-ChildItem -LiteralPath $script:RepositoryRoot -File) {
        if ($Extension -contains $file.Extension.ToLowerInvariant()) {
            $files.Add($file)
        }
    }
    foreach ($folder in $folders) {
        $folderPath = Join-Path -Path $script:RepositoryRoot -ChildPath $folder
        if (-not (Test-Path -LiteralPath $folderPath)) {
            continue
        }
        foreach ($file in Get-ChildItem -LiteralPath $folderPath -File -Recurse) {
            if ($Extension -contains $file.Extension.ToLowerInvariant()) {
                $files.Add($file)
            }
        }
    }
    return $files.ToArray()
}

function Get-ADSFTestRelativePath {
    <#
    .SYNOPSIS
        Chemin relatif à la racine du dépôt, avec des « / ».
    .PARAMETER Path
        Chemin complet.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )
    $root = $script:RepositoryRoot.TrimEnd([char[]]@('\', '/'))
    return $Path.Substring($root.Length + 1).Replace('\', '/')
}

function Get-ADSFTestAst {
    <#
    .SYNOPSIS
        Analyse un fichier PowerShell et renvoie son AST, ses jetons et ses erreurs.
    .PARAMETER Path
        Fichier à analyser.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )
    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$errors)
    return [pscustomobject]@{
        Path   = $Path
        Ast    = $ast
        Tokens = $tokens
        Errors = $errors
    }
}

function Find-ADSFTestAst {
    <#
    .SYNOPSIS
        Recherche dans un AST les nœuds qui satisfont un prédicat.
    .PARAMETER Ast
        AST racine.
    .PARAMETER Predicate
        Bloc recevant le nœud en $args[0].
    .PARAMETER NoNested
        Ne descend pas dans les blocs de script imbriqués.
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.Language.Ast])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.Ast]$Ast,

        [Parameter(Mandatory)]
        [scriptblock]$Predicate,

        [switch]$NoNested
    )
    $predicateFunction = [System.Func[System.Management.Automation.Language.Ast, bool]] {
        param($node)
        return [bool](& $Predicate $node)
    }.GetNewClosure()
    return @($Ast.FindAll($predicateFunction, (-not $NoNested.IsPresent)))
}

function New-ADSFTestEnvironment {
    <#
    .SYNOPSIS
        Crée sous un dossier de test un fichier de paramètres et un profil client valides.
    .DESCRIPTION
        Le dossier contient Settings.psd1 (sorties et profils sous ce dossier) et le profil
        Profiles\<Client>.psd1. La variable d'environnement ADSF_SETTINGS_PATH n'est pas
        modifiée : passez SettingsPath explicitement.
    .PARAMETER Root
        Dossier de test (par exemple $TestDrive).
    .PARAMETER Client
        Nom du client.
    .PARAMETER ExecutionProfile
        Standard ou Privileged.
    .PARAMETER PrivilegedApproval
        Référence de l'autorisation du client pour le profil Privilégié.
    .PARAMETER StartDate
        Début de mission ; par défaut, hier.
    .PARAMETER EndDate
        Fin de mission ; par défaut, dans dix jours.
    .PARAMETER PawEnforcement
        Warn ou Block.
    .PARAMETER RequireIntegrityForWrite
        Valeur du paramètre Security.RequireIntegrityForWrite.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Fonction de test : écrit uniquement dans le dossier de test.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [string]$Client = 'ClientA',

        [ValidateSet('Standard', 'Privileged')]
        [string]$ExecutionProfile = 'Standard',

        [string]$PrivilegedApproval,

        [datetime]$StartDate = (Get-Date).Date.AddDays(-1),

        [datetime]$EndDate = (Get-Date).Date.AddDays(10),

        [ValidateSet('Warn', 'Block')]
        [string]$PawEnforcement = 'Warn',

        [bool]$RequireIntegrityForWrite = $true
    )

    $outputRoot = Join-Path -Path $Root -ChildPath 'out'
    $profilesPath = Join-Path -Path $Root -ChildPath 'Profiles'
    $null = New-Item -Path $profilesPath -ItemType Directory -Force
    $settingsPath = Join-Path -Path $Root -ChildPath 'Settings.psd1'
    $integrityText = '$false'
    if ($RequireIntegrityForWrite) {
        $integrityText = '$true'
    }
    $settingsText = @(
        '@{'
        "    SchemaVersion = '1.0'"
        ("    OutputRoot    = '{0}'" -f $outputRoot.Replace("'", "''"))
        ("    ProfilesPath  = '{0}'" -f $profilesPath.Replace("'", "''"))
        "    Logging       = @{ MinimumLevel = 'Debug'; EnableEventLog = `$false }"
        ("    Security      = @{{ RequireIntegrityForWrite = {0}; PawEnforcement = '{1}' }}" -f $integrityText, $PawEnforcement)
        '}'
    ) -join "`n"
    [System.IO.File]::WriteAllText($settingsPath, $settingsText, (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $true))

    $approvalText = '$null'
    if (-not [string]::IsNullOrEmpty($PrivilegedApproval)) {
        $approvalText = "'{0}'" -f $PrivilegedApproval.Replace("'", "''")
    }
    $profileText = @(
        '@{'
        "    SchemaVersion = '1.0'"
        ("    Client        = '{0}'" -f $Client)
        '    Mission       = @{'
        "        Reference             = 'M-2026-014'"
        "        Mandate               = 'BC-2026-0457'"
        ("        StartDate             = '{0}'" -f $StartDate.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture))
        ("        EndDate               = '{0}'" -f $EndDate.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture))
        ("        ExecutionProfile      = '{0}'" -f $ExecutionProfile)
        ('        PrivilegedApproval    = {0}' -f $approvalText)
        '        PasswordAuditApproval = $null'
        "        Scope                 = @{ Domains = @('corp.exemple.fr'); OUs = @() }"
        '        RetentionDays         = 30'
        '    }'
        "    Domain        = @{ Fqdn = 'corp.exemple.fr'; PreferredDC = `$null }"
        '    Thresholds    = @{ InactiveDays = 90; KrbtgtPasswordMaxAgeDays = 180; AdminPasswordMaxAgeDays = 365 }'
        '    Naming        = @{}'
        '    ExceptionsPath = $null'
        '}'
    ) -join "`n"
    $profilePath = Join-Path -Path $profilesPath -ChildPath ('{0}.psd1' -f $Client)
    [System.IO.File]::WriteAllText($profilePath, $profileText, (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $true))

    return [pscustomobject]@{
        Root         = $Root
        SettingsPath = $settingsPath
        OutputRoot   = $outputRoot
        ProfilesPath = $profilesPath
        ProfilePath  = $profilePath
        Client       = $Client
        Mission      = 'M-2026-014'
    }
}

function New-ADSFTestCredential {
    <#
    .SYNOPSIS
        Identifiants de test (mot de passe vide, jamais utilisé hors des simulations).
    .PARAMETER UserName
        Nom du compte.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit un objet en mémoire.')]
    [CmdletBinding()]
    [OutputType([System.Management.Automation.PSCredential])]
    param(
        [string]$UserName = 'CORP\audit'
    )
    $secure = New-Object -TypeName System.Security.SecureString
    $secure.MakeReadOnly()
    return (New-Object -TypeName System.Management.Automation.PSCredential -ArgumentList $UserName, $secure)
}

function Get-ADSFTestDirectoryData {
    <#
    .SYNOPSIS
        Objets d'annuaire simulés pour le domaine corp.exemple.fr.
    .PARAMETER DomainMode
        Niveau fonctionnel du domaine simulé.
    .PARAMETER PrivilegedRid
        RID des groupes privilégiés dont le compte simulé est membre.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string]$DomainMode = 'Windows2016Domain',

        [int[]]$PrivilegedRid = @()
    )
    $domainSid = 'S-1-5-21-1004336348-1177238915-682003330'
    $groups = [System.Collections.Generic.List[object]]::new()
    $groups.Add(('{0}-513' -f $domainSid))
    foreach ($rid in $PrivilegedRid) {
        # Groupes intégrés (CN=Builtin) : SID S-1-5-32-<RID> ; les autres sont du domaine.
        if (@(544, 548, 549, 550, 551) -contains $rid) {
            $groups.Add(('S-1-5-32-{0}' -f $rid))
        }
        else {
            $groups.Add(('{0}-{1}' -f $domainSid, $rid))
        }
    }
    # Formes identiques à celles des fonctions privées de DirectoryAccess.ps1 (ADSF.Core).
    return [pscustomobject]@{
        DomainSid        = $domainSid
        Domain           = [pscustomobject]@{
            DNSRoot           = 'corp.exemple.fr'
            NetBIOSName       = 'CORP'
            DomainSid         = $domainSid
            PdcEmulator       = 'dc01.corp.exemple.fr'
            DomainMode        = $DomainMode
            Forest            = 'corp.exemple.fr'
            DistinguishedName = 'DC=corp,DC=exemple,DC=fr'
        }
        Forest           = [pscustomobject]@{
            Name       = 'corp.exemple.fr'
            RootDomain = 'corp.exemple.fr'
            ForestMode = 'Windows2016Forest'
        }
        DomainController = 'dc01.corp.exemple.fr'
        Account          = [pscustomobject]@{
            SamAccountName    = 'audit'
            UserPrincipalName = 'audit@corp.exemple.fr'
            DistinguishedName = 'CN=audit,OU=Prestataires,DC=corp,DC=exemple,DC=fr'
            Sid               = ('{0}-4101' -f $domainSid)
            GroupSids         = $groups.ToArray()
            GroupSource       = 'tokenGroups'
        }
    }
}

Export-ModuleMember -Function @(
    'Disable-ADSFTestWarning'
    'Enable-ADSFTestWarning'
    'Get-ADSFTestRepositoryRoot'
    'Get-ADSFTestReadOnlyModule'
    'Get-ADSFTestSourceFile'
    'Get-ADSFTestRelativePath'
    'Get-ADSFTestAst'
    'Find-ADSFTestAst'
    'New-ADSFTestEnvironment'
    'New-ADSFTestCredential'
    'Get-ADSFTestDirectoryData'
)
