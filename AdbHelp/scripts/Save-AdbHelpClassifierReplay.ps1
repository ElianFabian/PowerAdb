#Requires -Version 5.1
[CmdletBinding(DefaultParameterSetName = 'Save')]
param(
    [Parameter(Mandatory, ParameterSetName = 'Save')][string]$ReplayDirectory,
    [Parameter(Mandatory, ParameterSetName = 'Relabel')][switch]$Relabel,
    [Parameter(Mandatory, ParameterSetName = 'Format')][switch]$FormatRequests,
    [string]$Library = (Join-Path $PSScriptRoot '../cache/classifier')
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Generation.psm1') -WarningAction SilentlyContinue
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Json.psm1')
$Library = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Library)

function Get-ReplayName($Request) {
    $commands = @($Request.diffs.command | Sort-Object -CaseSensitive -Unique)
    $apis = @($Request.diffs.comparisons | ForEach-Object { $_.fromApi; $_.toApi } |
        Sort-Object -Unique { [version]($_ -replace '^(\d+)$', '$1.0') })
    if ($commands.Count -ne 1 -or !$apis.Count) {
        throw 'A shared replay must contain exactly one command and its API comparisons.'
    }
    $name = (ConvertTo-AdbHelpPathName $commands[0]) -creplace '^shell ', ''
    if ($name.Length -gt 100) { $name = $name.Substring(0, 100).TrimEnd() }
    if ($name -match '^(?:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])\.') { $name = "command $name" }
    $access = @($Request.diffs.access | Sort-Object -Unique)
    if ($access -ccontains 'root') {
        if ($access.Count -eq 1) { $name += ' (root)' } else { $name += ' (shell and root)' }
    }
    if ($apis.Count -eq 1) { return "$name API $($apis[0])" }
    "$name API $($apis[0])-$($apis[-1])"
}

function Read-ReplayPair([string]$Directory) {
    $requestPath = Join-Path $Directory 'request.json'
    $responsePath = Join-Path $Directory 'response.json'
    $request = Get-Content -LiteralPath $requestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $response = Get-Content -LiteralPath $responsePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($request.requestId -cnotmatch '^[a-f0-9]{64}$' -or $response.requestId -cne $request.requestId) {
        throw "Request and response IDs disagree in $Directory."
    }
    [pscustomobject]@{ id = $request.requestId; name = Get-ReplayName $request; requestPath = $requestPath; responsePath = $responsePath }
}

function Get-FreeReplayPath([string]$Name) {
    $path = Join-Path $Library $Name
    for ($index = 2; Test-Path -LiteralPath $path; $index++) {
        $path = Join-Path $Library "$Name (replay $index)"
    }
    $path
}

function Format-ReplayRequest([string]$Text) {
    $request = ConvertFrom-AdbJson $Text
    $formatted = ConvertTo-Json -InputObject $request -Depth 100
    $roundTrip = ConvertFrom-AdbJson $formatted
    if ((ConvertTo-AdbCompactJson $request -Depth 100) -cne (ConvertTo-AdbCompactJson $roundTrip -Depth 100)) {
        throw 'Formatting changed the classifier request.'
    }
    ($formatted -replace '\r\n', "`n") + "`n"
}

if ($FormatRequests) {
    $changed = 0
    foreach ($dir in Get-ChildItem -LiteralPath $Library -Directory) {
        if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Expected a regular replay directory: $($dir.FullName)" }
        $path = Join-Path $dir.FullName 'request.json'
        $original = [IO.File]::ReadAllText($path)
        $formatted = Format-ReplayRequest $original
        if ($original -ceq $formatted) { continue }
        $temporary = "$path.$([guid]::NewGuid().ToString('N')).tmp"
        try {
            [IO.File]::WriteAllText($temporary, $formatted, [Text.UTF8Encoding]::new($false))
            [IO.File]::Replace($temporary, $path, [NullString]::Value)
        } finally {
            if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) }
        }
        $changed++
    }
    Write-Output "Formatted $changed classifier requests."
    return
}

if ($Relabel) {
    $old = @(Get-ChildItem -LiteralPath $Library -Directory | Where-Object Name -CMatch '^[a-f0-9]{64}$' | Sort-Object Name)
    $plan = @(foreach ($dir in $old) {
        if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Expected a regular replay directory: $($dir.FullName)" }
        $pair = Read-ReplayPair $dir.FullName
        if ($dir.Name -cne $pair.id) { throw "Unexpected request ID in $($dir.FullName)." }
        [pscustomobject]@{ source = $dir.FullName; name = $pair.name }
    })
    foreach ($item in $plan) {
        [IO.Directory]::Move($item.source, (Get-FreeReplayPath $item.name))
    }
    Write-Output "Relabeled $($plan.Count) classifier replays."
    return
}

$replay = Read-ReplayPair (Resolve-Path -LiteralPath $ReplayDirectory).ProviderPath
& (Join-Path $PSScriptRoot 'Invoke-AdbHelpClassifier.ps1') -RequestPath $replay.requestPath -ResponsePath $replay.responsePath | Out-Null
$request = Get-Content -LiteralPath $replay.requestPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($request.role -ceq 'reviewer') { throw 'Reviewer replies belong in the review workflow.' }
[void][IO.Directory]::CreateDirectory($Library)
foreach ($dir in Get-ChildItem -LiteralPath $Library -Directory -Filter "$($replay.name)*") {
    $stored = Read-ReplayPair $dir.FullName
    if ($stored.id -ceq $replay.id -and (Get-FileHash -LiteralPath $stored.responsePath).Hash -ceq (Get-FileHash -LiteralPath $replay.responsePath).Hash) {
        return $dir.FullName
    }
}
$temporary = Join-Path (Split-Path -Parent $Library) ('classifier-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($temporary)
try {
    $formatted = Format-ReplayRequest ([IO.File]::ReadAllText($replay.requestPath))
    [IO.File]::WriteAllText((Join-Path $temporary 'request.json'), $formatted, [Text.UTF8Encoding]::new($false))
    Copy-Item -LiteralPath $replay.responsePath -Destination $temporary
    $target = Get-FreeReplayPath $replay.name
    [IO.Directory]::Move($temporary, $target)
    $target
} finally {
    if ([IO.Directory]::Exists($temporary)) {
        foreach ($name in 'request.json','response.json') { [IO.File]::Delete((Join-Path $temporary $name)) }
        [IO.Directory]::Delete($temporary)
    }
}
