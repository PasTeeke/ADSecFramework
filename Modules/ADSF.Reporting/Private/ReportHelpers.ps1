# Construction du rapport HTML et des lignes CSV.

function ConvertTo-ADSFHtmlText {
    <#
    .SYNOPSIS
        Encode une valeur pour l'insérer dans une page HTML (texte ou attribut).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()]
        [object]$Value
    )

    if ($null -eq $Value) {
        return ''
    }
    return [System.Net.WebUtility]::HtmlEncode([string]$Value)
}

function ConvertTo-ADSFCsvSafeValue {
    <#
    .SYNOPSIS
        Neutralise une valeur qui serait interprétée comme une formule par un tableur (=, +, -, @, tabulation).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()]
        [object]$Value
    )

    if ($null -eq $Value) {
        return ''
    }
    $text = [string]$Value
    if ($text.Length -gt 0 -and ('=+-@' + "`t`r").IndexOf($text[0]) -ge 0) {
        return "'" + $text
    }
    return $text
}

function Get-ADSFStatusLabel {
    <#
    .SYNOPSIS
        Libellé français d'un statut de constat.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowEmptyString()]
        [string]$Status
    )

    $key = 'Status' + $Status
    if ($script:Strings.ContainsKey($key)) {
        return $script:Strings[$key]
    }
    return $Status
}

function Get-ADSFSortedFinding {
    <#
    .SYNOPSIS
        Constats triés : statut (écarts d'abord), gravité, puis identifiant de règle.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [AllowEmptyCollection()]
        [object[]]$Finding
    )

    $keyed = @($Finding | ForEach-Object -Process {
            $status = 9
            if ($script:StatusOrder.ContainsKey([string]$_.Status)) { $status = $script:StatusOrder[[string]$_.Status] }
            $severity = 9
            if ($script:SeverityOrder.ContainsKey([string]$_.Severity)) { $severity = $script:SeverityOrder[[string]$_.Severity] }
            [pscustomobject]@{ Key = ('{0}{1}|{2}' -f $status, $severity, $_.RuleId); Finding = $_ }
        })
    return @($keyed | Sort-Object -Property Key | ForEach-Object -Process { $_.Finding })
}

function Get-ADSFReportValue {
    <#
    .SYNOPSIS
        Valeur d'une clé dans une table ou d'une propriété d'objet, $null si absente.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [AllowNull()]
        [object]$InputObject,

        [Parameter(Mandatory)]
        [string]$Name
    )

    if ($null -eq $InputObject) {
        return $null
    }
    if ($InputObject -is [System.Collections.IDictionary]) {
        if ($InputObject.Contains($Name)) { return $InputObject[$Name] }
        return $null
    }
    if ($null -ne $InputObject.PSObject.Properties[$Name]) {
        return $InputObject.$Name
    }
    return $null
}

function Get-ADSFReportLabel {
    <#
    .SYNOPSIS
        Libellé français d'une clé de la table des chaînes (préfixe + code), le code lui-même s'il n'y en a pas.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$Prefix,

        [AllowEmptyString()]
        [string]$Code
    )

    $key = $Prefix + $Code
    if ($script:Strings.ContainsKey($key)) {
        return $script:Strings[$key]
    }
    return $Code
}

$script:ReportCss = @'
:root{color-scheme:light;--ink:#1c2733;--muted:#5b6673;--rule:#d5dae0;--paper:#fff;--wash:#f2f4f6;--link:#1f5a8a;--ok:#2e7d4f;
--sev-Critical:#6e0f1a;--sev-High:#b42318;--sev-Medium:#b54708;--sev-Low:#7a6a00;--sev-Info:#667085;
--head:Bahnschrift,"DIN Alternate","Segoe UI",system-ui,sans-serif;--body:"Segoe UI",system-ui,-apple-system,Roboto,sans-serif;--mono:Consolas,"Cascadia Mono","DejaVu Sans Mono",monospace}
*{box-sizing:border-box}
html{background:var(--paper)}
body{margin:0 auto;max-width:1120px;padding:40px 32px 56px;color:var(--ink);background:var(--paper);font:15px/1.55 var(--body)}
a{color:var(--link)}a:focus-visible{outline:2px solid var(--link);outline-offset:2px}
h1,h2,h3{font-family:var(--head);font-weight:600;line-height:1.2;margin:0}
h1{font-size:34px;letter-spacing:-.01em;font-weight:700}
h2{font-size:22px;margin:56px 0 6px}
h3{font-size:18px}
p{margin:0 0 10px;max-width:72ch}
.lede{font-size:17px;color:var(--muted);margin:6px 0 0}
.meta{display:grid;grid-template-columns:max-content 1fr;gap:2px 20px;margin:20px 0 0;font-size:13.5px}
.meta dt{color:var(--muted)}.meta dd{margin:0;overflow-wrap:anywhere}
.intro{color:var(--muted);font-size:14px}
.map{margin:18px 0 0;border-top:1px solid var(--rule)}
.row{display:grid;grid-template-columns:240px 56px 1fr;align-items:center;gap:16px;padding:12px 0;border-bottom:1px solid var(--rule)}
.row .cat{font-family:var(--head);font-size:15px}.row .cat small{display:block;color:var(--muted);font-family:var(--body);font-size:12px}
.row .pts{font-family:var(--head);font-size:26px;font-weight:700;text-align:right;font-variant-numeric:tabular-nums}
.row .pts.zero{color:var(--muted);font-weight:400}
.tiles{display:flex;flex-wrap:wrap;gap:5px;list-style:none;margin:0;padding:0}
.tile{display:flex;align-items:center;justify-content:center;width:44px;height:34px;font:600 13px/1 var(--head);font-stretch:condensed;text-decoration:none;border:1.5px solid transparent;border-radius:2px}
.t-NonCompliant{color:#fff}
.t-Compliant{color:var(--ok);border-color:var(--ok)}
.t-NotEvaluated{color:var(--muted);border:1.5px dashed #98a2b3}
.t-NotApplicable{color:#98a2b3;background:var(--wash)}
.t-Exception{color:var(--ink);border-color:currentColor}
.legend{display:flex;flex-wrap:wrap;gap:6px 22px;margin:14px 0 0;padding:0;list-style:none;font-size:13px;color:var(--muted)}
.legend li{display:flex;align-items:center;gap:8px}.legend .tile{width:22px;height:16px;font-size:0}
.figures{display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:20px 32px;margin:28px 0 0}
.figures div{border-left:3px solid var(--ink);padding:2px 0 2px 14px}
.figures dt{font-size:13.5px;color:var(--muted)}
.figures dd{margin:2px 0 0;font:700 26px/1.15 var(--head);font-variant-numeric:tabular-nums}
.figures dd small{display:block;font:400 12.5px/1.45 var(--body);color:var(--muted);margin-top:4px}
.issue{margin:0;padding:22px 0 22px 22px;border-left:5px solid var(--sev);border-bottom:1px solid var(--rule);break-inside:avoid-page}
.issue+.issue{margin-top:0}
.issue header{display:flex;flex-wrap:wrap;align-items:baseline;gap:4px 14px;margin-bottom:10px}
.issue .id{font:600 13px var(--head);color:var(--muted)}
.issue .sev{font:600 13px var(--head);color:var(--sev)}
.issue .count{font-size:13px;color:var(--muted)}
.fix{display:grid;grid-template-columns:max-content 1fr;gap:6px 18px;margin:12px 0;font-size:14px}
.fix dt{font-weight:600}.fix dd{margin:0;max-width:80ch}
table{border-collapse:collapse;width:100%;font-size:13.5px;margin:10px 0 0}
th{font:600 12.5px var(--head);text-align:left;color:var(--muted);border-bottom:1.5px solid var(--ink);padding:6px 10px 6px 0}
td{border-bottom:1px solid var(--rule);padding:6px 10px 6px 0;vertical-align:top}
td.id,td.code{font-family:var(--mono);font-size:12.5px;word-break:break-all}
td.nw{white-space:nowrap}td.obj{min-width:9em}td.num{text-align:right;font-variant-numeric:tabular-nums}
.sv{font-weight:600;color:var(--sev)}
.st-NonCompliant{font-weight:600}.st-Compliant{color:var(--ok)}.st-NotEvaluated,.st-NotApplicable{color:var(--muted)}
.exc{font-size:13.5px;margin:12px 0 0;padding-left:18px}
.trunc{margin-top:22px}
.paths{list-style:none;margin:10px 0 0;padding:0;border-top:1px solid var(--rule)}
.cp{display:grid;grid-template-columns:240px 1fr;gap:6px 16px;padding:12px 0;border-bottom:1px solid var(--rule);break-inside:avoid-page}
.cp .who b{display:block;font:600 15px var(--head);overflow-wrap:anywhere}.cp .who small{color:var(--muted);font-size:12.5px}
.hops{list-style:none;margin:0;padding:0;display:flex;flex-wrap:wrap;align-items:center;gap:6px 4px;font-size:14px}
.hops li{display:inline-flex;align-items:center;gap:4px;flex-wrap:wrap}
.edge{font:600 12px/1 var(--head);font-stretch:condensed;color:var(--sev-High);background:#fdeceb;padding:5px 13px 5px 8px;clip-path:polygon(0 0,calc(100% - 8px) 0,100% 50%,calc(100% - 8px) 100%,0 100%);-webkit-print-color-adjust:exact;print-color-adjust:exact}
.hops .to{overflow-wrap:anywhere;margin-right:4px}
.hops .t0 .to{background:var(--ink);color:var(--paper);padding:3px 8px;border-radius:2px;-webkit-print-color-adjust:exact;print-color-adjust:exact}
.hops .t0 small{flex-basis:100%;color:var(--muted);font-size:12.5px}
.none{padding:18px 0;color:var(--muted)}
footer{margin-top:56px;padding-top:12px;border-top:1px solid var(--rule);color:var(--muted);font-size:12.5px}
.s-Critical{--sev:var(--sev-Critical)}.s-High{--sev:var(--sev-High)}.s-Medium{--sev:var(--sev-Medium)}.s-Low{--sev:var(--sev-Low)}.s-Info{--sev:var(--sev-Info)}
.t-NonCompliant{background:var(--sev)}
.t-Exception{background:repeating-linear-gradient(135deg,var(--paper) 0 4px,var(--wash) 4px 8px);color:var(--sev);border-color:var(--sev)}
@media (max-width:720px){body{padding:24px 16px 40px}h1{font-size:27px}.row{grid-template-columns:1fr auto;gap:8px 12px}.cp{grid-template-columns:1fr}.row .tiles{grid-column:1/-1}.meta,.fix{grid-template-columns:1fr}.meta dd,.fix dd{margin-bottom:6px}table{display:block;overflow-x:auto}}
@media print{body{max-width:none;padding:0;font-size:10.5pt}h2{break-after:avoid}a{color:inherit;text-decoration:none}.tile{-webkit-print-color-adjust:exact;print-color-adjust:exact}@page{margin:16mm 14mm}}
'@

function New-ADSFHtmlControlSection {
    <#
    .SYNOPSIS
        Sections du rapport tirées du graphe : chemins de contrôle vers le Tier 0 (les plus courts d'abord, MaxPath au plus) et actifs Tier 0 hors administration.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit une chaîne en mémoire.')]
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [object]$ControlGraph,

        [int]$MaxPath = 200
    )

    $s = $script:Strings
    $h = { param($v) ConvertTo-ADSFHtmlText -Value $v }
    $sb = [System.Text.StringBuilder]::new()
    $paths = @(@(Get-ADSFReportValue -InputObject $ControlGraph -Name 'Paths') | Where-Object -FilterScript { $null -ne $_ } |
            Sort-Object -Property @{ Expression = { [int]$_.Hops } }, @{ Expression = { [string]$_.Principal } })

    $null = $sb.AppendLine(('<section id="chemins"><h2>{0}</h2><p class="intro">{1}</p>' -f (& $h $s.PathsTitle), (& $h $s.PathsIntro)))
    if ($paths.Count -eq 0) {
        $null = $sb.AppendLine(('<p class="none">{0}</p>' -f (& $h $s.PathsNone)))
    }
    else {
        $groups = @($paths | Where-Object -FilterScript { [string]$_.PrincipalType -eq 'Group' })
        $members = 0
        foreach ($group in $groups) {
            if ($null -ne $group.MemberCount) { $members += [int]$group.MemberCount }
        }
        $targets = @($paths | ForEach-Object -Process { [string]$_.Target } | Sort-Object -Unique)
        $entriesNote = $s.PathsEntriesNoGroup
        if ($groups.Count -gt 0 -and $members -gt 0) { $entriesNote = $s.PathsEntriesNote -f $groups.Count, $members }
        elseif ($groups.Count -gt 0) { $entriesNote = $s.PathsEntriesGroups -f $groups.Count }
        $shortest = $s.PathsShortestOne
        if ([int]$paths[0].Hops -gt 1) { $shortest = $s.PathsShortestValue -f [int]$paths[0].Hops }
        $null = $sb.AppendLine('<dl class="figures">')
        foreach ($figure in @(
                @($s.PathsEntries, $paths.Count, $entriesNote),
                @($s.PathsShortest, $shortest, $s.PathsShortestNote),
                @($s.PathsTargets, $targets.Count, $s.PathsTargetsNote))) {
            $null = $sb.AppendLine(('<div><dt>{0}</dt><dd>{1}<small>{2}</small></dd></div>' -f (& $h $figure[0]), (& $h $figure[1]), (& $h $figure[2])))
        }
        $null = $sb.AppendLine('</dl>')
        if ($paths.Count -gt $MaxPath) {
            $null = $sb.AppendLine(('<p class="intro trunc">{0}</p>' -f (& $h ($s.PathsTruncated -f $MaxPath, $paths.Count))))
        }
        else {
            $null = $sb.AppendLine(('<p class="intro trunc">{0}</p>' -f (& $h $s.PathsFiles)))
        }
        $null = $sb.AppendLine('<ul class="paths">')
        foreach ($path in @($paths | Select-Object -First $MaxPath)) {
            $about = Get-ADSFReportLabel -Prefix 'Principal' -Code ([string]$path.PrincipalType)
            if ($null -ne $path.MemberCount -and [int]$path.MemberCount -gt 0) {
                $about = '{0}, {1}' -f $about, ($s.PathMembers -f $path.MemberCount)
            }
            $null = $sb.AppendLine(('<li class="cp"><div class="who"><b>{0}</b><small>{1}</small></div><ol class="hops" aria-label="{2}">' -f (& $h $path.Principal), (& $h $about), (& $h $path.Explanation)))
            $steps = @(@($path.Steps) | Where-Object -FilterScript { $null -ne $_ })
            for ($i = 0; $i -lt $steps.Count; $i++) {
                $step = $steps[$i]
                $edge = [string]$step.Kind
                if (-not [string]::IsNullOrEmpty([string]$step.Detail)) {
                    $edge = '{0} ({1})' -f $step.Kind, $step.Detail
                }
                if ($i -eq $steps.Count - 1) {
                    $null = $sb.AppendLine(('<li class="t0"><span class="edge">{0}</span><b class="to">{1}</b><small>{2}</small></li>' -f (& $h $edge), (& $h $step.To), (& $h ($s.PathTarget -f $path.TargetReason))))
                }
                else {
                    $null = $sb.AppendLine(('<li><span class="edge">{0}</span><span class="to">{1}</span></li>' -f (& $h $edge), (& $h $step.To)))
                }
            }
            $null = $sb.AppendLine('</ol></li>')
        }
        $null = $sb.AppendLine('</ul>')
    }
    $null = $sb.AppendLine('</section>')

    $assets = @(@(Get-ADSFReportValue -InputObject $ControlGraph -Name 'Assets') | Where-Object -FilterScript { $null -ne $_ })
    $null = $sb.AppendLine(('<section id="actifs"><h2>{0}</h2><p class="intro">{1}</p>' -f (& $h $s.AssetsTitle), (& $h $s.AssetsIntro)))
    if ($assets.Count -eq 0) {
        $null = $sb.AppendLine(('<p class="none">{0}</p>' -f (& $h $s.AssetsNone)))
    }
    else {
        $null = $sb.AppendLine(('<table><thead><tr><th>{0}</th><th>{1}</th><th>{2}</th><th>{3}</th></tr></thead><tbody>' -f (& $h $s.AssetName), (& $h $s.AssetRole), (& $h $s.AssetSource), (& $h $s.AssetState)))
        foreach ($asset in @($assets | Sort-Object -Property @{ Expression = { [bool]$_.Resolved } }, @{ Expression = { [string]$_.Source } }, @{ Expression = { [string]$_.Name } })) {
            $state = $s.AssetResolved
            $class = 'st-Compliant'
            if ($asset.Resolved -ne $true) {
                $state = $s.AssetUnresolved
                $class = 'st-NonCompliant'
            }
            $null = $sb.AppendLine(('<tr><td class="obj">{0}</td><td>{1}</td><td class="nw">{2}</td><td class="nw {3}">{4}</td></tr>' -f (& $h $asset.Name), (& $h $asset.Role), (& $h (Get-ADSFReportLabel -Prefix 'AssetSource' -Code ([string]$asset.Source))), $class, (& $h $state)))
        }
        $null = $sb.AppendLine('</tbody></table>')
    }
    $null = $sb.AppendLine('</section>')
    return $sb.ToString()
}

function New-ADSFHtmlReport {
    <#
    .SYNOPSIS
        Page HTML autonome du rapport : en-tête, carte des règles, chiffres clés, écarts à traiter, liste des constats.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Construit une chaîne en mémoire.')]
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowEmptyCollection()]
        [object[]]$Finding,

        [AllowNull()]
        [object]$Score,

        [AllowNull()]
        [System.Collections.IDictionary]$Metadata,

        [AllowNull()]
        [hashtable]$RuleById,

        [AllowNull()]
        [object]$ControlGraph
    )

    $s = $script:Strings
    $h = { param($v) ConvertTo-ADSFHtmlText -Value $v }
    $sorted = @(Get-ADSFSortedFinding -Finding $Finding)
    $hasDetail = @{}
    foreach ($item in $sorted) {
        if (@('NonCompliant', 'Exception') -contains [string]$item.Status -or @($item.ExpiredExceptions).Count -gt 0) {
            $hasDetail[[string]$item.RuleId] = $true
        }
    }
    $domain = Get-ADSFReportValue -InputObject $Metadata -Name 'Domain'
    $client = Get-ADSFReportValue -InputObject $Metadata -Name 'Client'

    $sb = [System.Text.StringBuilder]::new()
    $null = $sb.AppendLine('<!DOCTYPE html>')
    $null = $sb.AppendLine('<html lang="fr"><head><meta charset="utf-8">')
    $null = $sb.AppendLine('<meta http-equiv="Content-Security-Policy" content="default-src ''none''; style-src ''unsafe-inline''">')
    $null = $sb.AppendLine('<meta name="viewport" content="width=device-width, initial-scale=1">')
    $null = $sb.AppendLine(('<title>{0} - {1}</title>' -f (& $h $s.Title), (& $h $domain)))
    $null = $sb.AppendLine('<style>')
    $null = $sb.AppendLine($script:ReportCss)
    $null = $sb.AppendLine('</style></head><body>')

    # En-tête : le domaine audité est le sujet du document.
    $null = $sb.AppendLine('<header>')
    $null = $sb.AppendLine(('<h1>{0}</h1>' -f (& $h $s.Title)))
    if (-not [string]::IsNullOrEmpty([string]$domain)) {
        $lede = $domain
        if (-not [string]::IsNullOrEmpty([string]$client)) { $lede = $s.Lede -f $domain, $client }
        $null = $sb.AppendLine(('<p class="lede">{0}</p>' -f (& $h $lede)))
    }
    $null = $sb.AppendLine('<dl class="meta">')
    foreach ($pair in @(@('Mission', 'Mission'), @('Snapshot', 'SnapshotId'), @('CollectedAt', 'CollectedAt'), @('Audit', 'AuditId'), @('Catalog', 'Catalog'))) {
        $value = Get-ADSFReportValue -InputObject $Metadata -Name $pair[1]
        if ($null -ne $value -and -not [string]::IsNullOrEmpty([string]$value)) {
            $null = $sb.AppendLine(('<dt>{0}</dt><dd>{1}</dd>' -f (& $h $s[$pair[0]]), (& $h $value)))
        }
    }
    $null = $sb.AppendLine('</dl></header>')

    # Carte des règles : une ligne par catégorie, une case par règle.
    $byCategory = [ordered]@{}
    foreach ($code in $script:CategoryOrder) { $byCategory[$code] = [System.Collections.Generic.List[object]]::new() }
    foreach ($item in @($Finding | Sort-Object -Property { [string]$_.RuleId })) {
        $code = [string]$item.Category
        if (-not $byCategory.Contains($code)) { $byCategory[$code] = [System.Collections.Generic.List[object]]::new() }
        $byCategory[$code].Add($item)
    }
    $categories = Get-ADSFReportValue -InputObject $Score -Name 'Categories'
    $null = $sb.AppendLine(('<section><h2>{0}</h2><p class="intro">{1}</p><div class="map">' -f (& $h $s.MapTitle), (& $h $s.MapIntro)))
    foreach ($code in $byCategory.Keys) {
        $items = $byCategory[$code]
        if ($items.Count -eq 0) { continue }
        $entry = Get-ADSFReportValue -InputObject $categories -Name $code
        $points = [int](Get-ADSFReportValue -InputObject $entry -Name 'Score')
        $failing = @($items | Where-Object -FilterScript { [string]$_.Status -eq 'NonCompliant' }).Count
        $zero = ''
        if ($points -eq 0) { $zero = ' zero' }
        $null = $sb.AppendLine(('<div class="row"><div class="cat">{0}<small>{1}</small></div><div class="pts{2}" title="{3}">{4}</div><ul class="tiles">' -f (& $h (Get-ADSFReportLabel -Prefix 'Category' -Code $code)), (& $h ($s.MapRowNote -f $failing, $items.Count)), $zero, (& $h $s.CategoryScore), $points))
        foreach ($item in $items) {
            $id = [string]$item.RuleId
            $target = 't-' + $id
            if ($hasDetail.ContainsKey($id)) { $target = $id }
            $short = $id.Substring($id.LastIndexOf('-') + 1)
            $tip = '{0} : {1} ({2}, {3})' -f $id, $item.Name, (Get-ADSFStatusLabel -Status ([string]$item.Status)), (Get-ADSFReportLabel -Prefix 'Severity' -Code ([string]$item.Severity))
            $null = $sb.AppendLine(('<li><a class="tile t-{0} s-{1}" href="#{2}" title="{3}">{4}</a></li>' -f (& $h $item.Status), (& $h $item.Severity), (& $h $target), (& $h $tip), (& $h $short)))
        }
        $null = $sb.AppendLine('</ul></div>')
    }
    $null = $sb.AppendLine('</div><ul class="legend">')
    foreach ($legend in @(@('NonCompliant', 'High', 'LegendNonCompliant'), @('Exception', 'High', 'LegendException'), @('Compliant', 'Info', 'LegendCompliant'), @('NotEvaluated', 'Info', 'LegendNotEvaluated'), @('NotApplicable', 'Info', 'LegendNotApplicable'))) {
        $null = $sb.AppendLine(('<li><span class="tile t-{0} s-{1}"></span>{2}</li>' -f $legend[0], $legend[1], (& $h $s[$legend[2]])))
    }
    $null = $sb.AppendLine('</ul>')

    # Chiffres clés.
    if ($null -ne $Score) {
        $anssi = Get-ADSFReportValue -InputObject $Score -Name 'AnssiLevel'
        $anssiText = $s.AnssiNone
        if ($null -ne $anssi) { $anssiText = [string]$anssi }
        $percent = {
            param($v)
            if ($null -eq $v) { return $s.NotAvailable }
            return ('{0} %' -f ([double]$v).ToString('0.#', [System.Globalization.CultureInfo]::GetCultureInfo('fr-FR')))
        }
        $null = $sb.AppendLine('<dl class="figures">')
        $figures = @(
            @($s.GlobalScore, ('{0} / 100' -f (Get-ADSFReportValue -InputObject $Score -Name 'Global')), $s.GlobalScoreNote),
            @($s.ComplianceIndex, (& $percent (Get-ADSFReportValue -InputObject $Score -Name 'ComplianceIndex')), $s.ComplianceNote),
            @($s.Coverage, (& $percent (Get-ADSFReportValue -InputObject $Score -Name 'Coverage')), $s.CoverageNote),
            @($s.AnssiLevel, $anssiText, $s.AnssiNote)
        )
        foreach ($figure in $figures) {
            $null = $sb.AppendLine(('<div><dt>{0}</dt><dd>{1}<small>{2}</small></dd></div>' -f (& $h $figure[0]), (& $h $figure[1]), (& $h $figure[2])))
        }
        $null = $sb.AppendLine('</dl>')
    }
    $null = $sb.AppendLine('</section>')

    # Écarts à traiter.
    $null = $sb.AppendLine(('<section><h2>{0}</h2><p class="intro">{1}</p>' -f (& $h $s.Details), (& $h $s.DetailsIntro)))
    if ($hasDetail.Count -eq 0) {
        $null = $sb.AppendLine(('<p class="none">{0}</p>' -f (& $h $s.NoIssue)))
    }
    foreach ($item in $sorted) {
        if (-not $hasDetail.ContainsKey([string]$item.RuleId)) {
            continue
        }
        $null = $sb.AppendLine(('<article class="issue s-{0}" id="{1}"><header><span class="id">{1}</span><h3>{2}</h3><span class="sev">{3}</span><span class="count">{4}</span></header>' -f (& $h $item.Severity), (& $h $item.RuleId), (& $h $item.Name), (& $h (Get-ADSFReportLabel -Prefix 'Severity' -Code ([string]$item.Severity))), (& $h ($s.IssueCount -f (Get-ADSFStatusLabel -Status ([string]$item.Status)), $item.AffectedCount, $item.ExceptionCount))))
        if ($null -ne $RuleById -and $RuleById.ContainsKey([string]$item.RuleId)) {
            $rule = $RuleById[[string]$item.RuleId]
            $null = $sb.AppendLine(('<p>{0}</p>' -f (& $h $rule.Description)))
            $null = $sb.AppendLine(('<dl class="fix"><dt>{0}</dt><dd>{1}</dd><dt>{2}</dt><dd>{3}</dd><dt>{4}</dt><dd>{5}</dd></dl>' -f (& $h $s.Remediation), (& $h $rule.Remediation.Manual), (& $h $s.Risks), (& $h $rule.Risks), (& $h $s.Prerequisites), (& $h $rule.Prerequisites)))
        }
        if (-not [string]::IsNullOrEmpty([string]$item.Cause)) {
            $null = $sb.AppendLine(('<p class="intro">{0}</p>' -f (& $h $item.Cause)))
        }
        if (@($item.Affected).Count -gt 0) {
            $null = $sb.AppendLine(('<table><thead><tr><th>{0}</th><th>DN</th><th>SID</th><th>{1}</th></tr></thead><tbody>' -f (& $h $s.Object), (& $h $s.Detail)))
            foreach ($affected in @($item.Affected)) {
                $null = $sb.AppendLine(('<tr><td class="obj">{0}</td><td class="code">{1}</td><td class="code">{2}</td><td>{3}</td></tr>' -f (& $h (Get-ADSFReportValue -InputObject $affected -Name 'Name')), (& $h (Get-ADSFReportValue -InputObject $affected -Name 'DistinguishedName')), (& $h (Get-ADSFReportValue -InputObject $affected -Name 'Sid')), (& $h (Get-ADSFReportValue -InputObject $affected -Name 'Detail'))))
            }
            $null = $sb.AppendLine('</tbody></table>')
        }
        foreach ($pair in @(@('Exceptions', 'ExceptionsApplied'), @('ExpiredExceptions', 'ExceptionsExpired'))) {
            $list = @($item.($pair[0]))
            if ($list.Count -eq 0) { continue }
            $null = $sb.AppendLine(('<p class="exc"><b>{0}</b></p><ul class="exc">' -f (& $h $s[$pair[1]])))
            foreach ($exception in $list) {
                $null = $sb.AppendLine(('<li>{0}</li>' -f (& $h ($s.ExceptionLine -f (Get-ADSFReportValue -InputObject $exception -Name 'Scope'), (Get-ADSFReportValue -InputObject $exception -Name 'Owner'), (Get-ADSFReportValue -InputObject $exception -Name 'ApprovedBy'), (Get-ADSFReportValue -InputObject $exception -Name 'ExpiresOn')))))
            }
            $null = $sb.AppendLine('</ul>')
        }
        $null = $sb.AppendLine('</article>')
    }
    $null = $sb.AppendLine('</section>')

    if ($null -ne $ControlGraph) {
        $null = $sb.Append((New-ADSFHtmlControlSection -ControlGraph $ControlGraph))
    }

    # Liste complète.
    $null = $sb.AppendLine(('<section><h2>{0}</h2><table><thead><tr><th>{1}</th><th>{2}</th><th>{3}</th><th>{4}</th><th>{5}</th><th>{6}</th></tr></thead><tbody>' -f (& $h $s.Findings), (& $h $s.Rule), (& $h $s.Name), (& $h $s.Severity), (& $h $s.Status), (& $h $s.Objects), (& $h $s.Cause)))
    foreach ($item in $sorted) {
        $id = [string]$item.RuleId
        $link = & $h $id
        if ($hasDetail.ContainsKey($id)) { $link = '<a href="#{0}">{0}</a>' -f (& $h $id) }
        $null = $sb.AppendLine(('<tr id="t-{0}"><td class="nw">{1}</td><td>{2}</td><td class="nw sv s-{3}">{4}</td><td class="nw st-{5}">{6}</td><td class="num">{7}</td><td>{8}</td></tr>' -f (& $h $id), $link, (& $h $item.Name), (& $h $item.Severity), (& $h (Get-ADSFReportLabel -Prefix 'Severity' -Code ([string]$item.Severity))), (& $h $item.Status), (& $h (Get-ADSFStatusLabel -Status ([string]$item.Status))), (& $h $item.AffectedCount), (& $h $item.Cause)))
    }
    $null = $sb.AppendLine('</tbody></table></section>')
    $null = $sb.AppendLine(('<footer>{0}</footer>' -f (& $h ($s.Footer -f (Get-ADSFReportValue -InputObject $Metadata -Name 'FrameworkVersion')))))
    $null = $sb.AppendLine('</body></html>')
    return $sb.ToString()
}
