#Requires -Version 5.1

function Read-ShellCommandFamilies {
    param([string]$Path)
    $json = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    if (-not $json.TrimStart().StartsWith('[')) { throw "Expected an array in $Path" }
    $commands = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($command in ($json | ConvertFrom-Json)) {
        if ($command -isnot [string] -or $command -cnotmatch '^(?:shell )?[A-Za-z0-9_][A-Za-z0-9_.-]*$' -or
            -not $commands.Add(($command -creplace '^shell ', ''))) { throw "Expected a unique top-level shell command in $Path" }
    }
    return ,$commands
}

function Read-AdbHelpCategories {
    param(
        [string]$AndroidListPath = (Join-Path $PSScriptRoot '../config/AndroidCommands.json'),
        [string]$CommonListPath = (Join-Path $PSScriptRoot '../config/CommonAndroidCommands.json')
    )
    $android = Read-ShellCommandFamilies $AndroidListPath
    $common = Read-ShellCommandFamilies $CommonListPath
    if (-not $common.IsSubsetOf($android)) {
        throw 'CommonAndroidCommands.json must contain only families from AndroidCommands.json.'
    }
    [pscustomobject]@{ android = $android; common = $common }
}

function Get-AdbHelpCategory {
    param([string]$Family, $Categories)
    $Family = $Family -creplace '^shell ', ''
    if ($Categories.common.Contains($Family)) { return 'android/common' }
    if ($Categories.android.Contains($Family)) { return 'android/specialized' }
    return 'other'
}

function ConvertTo-AdbHelpCatalogFolder {
    param([string]$Name)
    $folder = $Name -creplace '\.$', '~2E~'
    if ($folder -match '^(?:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\.|$)') { return "~$folder" }
    return $folder
}

Export-ModuleMember -Function Read-AdbHelpCategories, Get-AdbHelpCategory, ConvertTo-AdbHelpCatalogFolder
