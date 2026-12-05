#Requires -Version 5.1
# Encodage des sources : Windows PowerShell 5.1 lit un fichier sans BOM comme ANSI
# (Windows-1252) ; les accents des messages seraient alors altérés.

BeforeDiscovery {
    Import-Module -Name (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'Helpers/ADSF.TestHelpers.psm1') -Force
    $script:CodeFiles = @(Get-ADSFTestSourceFile -Scope All | ForEach-Object -Process {
            @{ Path = $_.FullName; Name = (Get-ADSFTestRelativePath -Path $_.FullName) }
        })
    $root = Get-ADSFTestRepositoryRoot
    $script:TextFiles = @(Get-ChildItem -LiteralPath $root -File -Recurse |
            Where-Object -FilterScript {
                @('.md', '.txt') -contains $_.Extension.ToLowerInvariant() -and
                $_.FullName.Substring($root.TrimEnd([char[]]@('\', '/')).Length) -notmatch '^[\\/](out|out-[^\\/]*|\.git)[\\/]'
            } |
            ForEach-Object -Process { @{ Path = $_.FullName; Name = (Get-ADSFTestRelativePath -Path $_.FullName) } })
}

Describe 'Encodage des fichiers PowerShell' {
    It '<Name> commence par un BOM UTF-8' -ForEach $script:CodeFiles {
        $bytes = [System.IO.File]::ReadAllBytes($Path)
        $bytes.Length | Should -BeGreaterThan 3
        ('{0:X2}{1:X2}{2:X2}' -f $bytes[0], $bytes[1], $bytes[2]) | Should -Be 'EFBBBF'
    }

    It '<Name> est un UTF-8 valide' -ForEach $script:CodeFiles {
        $strict = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $true, $true
        { $null = $strict.GetString([System.IO.File]::ReadAllBytes($Path)) } | Should -Not -Throw
    }

    It '<Name> ne contient ni tabulation ni espace insécable hors chaînes' -ForEach $script:CodeFiles {
        $text = [System.IO.File]::ReadAllText($Path)
        $text.Contains("`t") | Should -BeFalse -Because 'l''indentation se fait par quatre espaces'
        $text.Contains([string][char]0x00A0) | Should -BeFalse -Because 'un espace insécable casse l''analyse de certaines commandes'
    }
}

Describe 'Encodage des fichiers texte' {
    It '<Name> est un UTF-8 valide' -ForEach $script:TextFiles {
        $strict = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false, $true
        { $null = $strict.GetString([System.IO.File]::ReadAllBytes($Path)) } | Should -Not -Throw
    }
}
