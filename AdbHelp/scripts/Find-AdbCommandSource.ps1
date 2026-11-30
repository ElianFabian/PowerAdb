#Requires -Version 5.1
<#
.SYNOPSIS
    Looks up reviewed command sources and optionally proposes additional AOSP files.
.DESCRIPTION
    DeepSeek can suggest files at the release revision for the requested API.
    Candidate paths and quoted source lines are verified against Gitiles.
    Candidates require review before they can become shared metadata.
    Examples extracts candidate usage text from the mapped implementation without running it.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^(?:(?:shell|emu) )?[A-Za-z0-9_.-]+(?:[ /][A-Za-z0-9_.-]+)*$')][string]$Command,
    [Parameter(Mandatory)][ValidatePattern('^\d+(?:\.\d+)?$')][string]$ApiLevel,
    [switch]$SearchWithDeepSeek,
    [switch]$Examples,
    [switch]$Offline,
    [switch]$Refresh,
    [string]$CacheDirectory = (Join-Path $PSScriptRoot '../.raw-adb-help/source-examples')
)

$ErrorActionPreference = 'Stop'
if (($Offline -or $Refresh) -and !$Examples) { throw 'Offline and Refresh require Examples.' }
if (($Offline -and $Refresh) -or ($Offline -and $SearchWithDeepSeek)) {
    throw 'Offline cannot be combined with Refresh or SearchWithDeepSeek.'
}
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.ExternalEvidence.psm1')

function Read-SourceExample([string]$Url, [string]$Name) {
    $result = [ordered]@{ sourceUrl = $Url; status = 'UNMAPPED'; exampleCandidates = @(); usageLines = @() }
    if (!$Url) { return [pscustomobject]$result }

    Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Generation.psm1') -WarningAction SilentlyContinue
    $path = ($Url -split '#', 2)[0]
    $cache = Join-Path $CacheDirectory "$(Get-AdbGenerationHash $path).json"
    # Earlier local caches keyed the same Gitiles tag using the +show URL spelling.
    $legacyPath = $path -creplace '/\+/refs/tags/', '/+show/'
    $legacyCache = Join-Path $CacheDirectory "$(Get-AdbGenerationHash $legacyPath).json"
    $cached = if (!$Refresh) {
        @($cache, $legacyCache) | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    }
    if ($cached) {
        try {
            $encoded = (Get-Content -LiteralPath $cached -Raw -Encoding UTF8 | ConvertFrom-Json).base64
        } catch {
            $result.status = 'INVALID_SOURCE'
            $result.error = $_.Exception.Message
            return [pscustomobject]$result
        }
    } elseif ($Offline) {
        $result.status = 'CACHE_MISS'
        return [pscustomobject]$result
    } else {
        try {
            $encoded = (Invoke-WebRequest -Uri "${path}?format=TEXT" -UseBasicParsing -TimeoutSec 20).Content
            if ($encoded -is [byte[]]) { $encoded = [Text.Encoding]::ASCII.GetString($encoded) }
        } catch {
            $result.status = 'FETCH_FAILED'
            $result.error = $_.Exception.Message
            return [pscustomobject]$result
        }
    }

    try {
        if ($encoded -isnot [string]) { throw 'Expected a Base64 source string.' }
        $text = [Text.UTF8Encoding]::new($false, $true).GetString([Convert]::FromBase64String($encoded))
    } catch {
        $result.status = 'INVALID_SOURCE'
        $result.error = $_.Exception.Message
        return [pscustomobject]$result
    }
    if (!$cached) { Write-AdbGenerationJson -Path $cache -Value @{ base64 = $encoded } }

    $lines = $text -split '\r\n|\n|\r'
    $commandPattern = [regex]::Escape($Name)
    $commentPattern = "^\s*(?:/\*|//)\s*(?<example>$commandPattern\s+\S.*?)\s*(?:\*/)?\s*$"
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $examples = [Collections.Generic.List[object]]::new()
    $usage = [Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -cmatch $commentPattern) {
            $example = $Matches.example.TrimEnd()
            if ($seen.Add($example)) { $examples.Add([pscustomobject]@{ line = $i + 1; text = $example }) }
        }
        if ($lines[$i] -match '\b(?:usage|use)\s*:') {
            $usage.Add([pscustomobject]@{ line = $i + 1; text = $lines[$i].Trim() })
        }
    }
    $result.status = if ($examples.Count -or $usage.Count) { 'CANDIDATES_FOUND' } else { 'NO_MATCHES' }
    $result.exampleCandidates = $examples.ToArray()
    $result.usageLines = $usage.ToArray()
    [pscustomobject]$result
}

$commandName = if ($Command -cmatch '^(shell|emu) ') { $Command } else { "shell $Command" }
$sources = Read-AdbCommandSources
$known = Get-AdbCommandSourceReference $commandName $ApiLevel $sources
$result = [ordered]@{
    command = $commandName
    apiLevel = $ApiLevel
    implementationSources = @($known.implementationSources | Where-Object { $_ })
    candidates = @()
}
if ($Examples) {
    $name = if ($commandName -clike 'shell toybox *') { $commandName.Substring('shell toybox '.Length) } else { $commandName -creplace '^(shell|emu) ', '' }
    $result.examples = Read-SourceExample $known.implementationSourceUrl $name
}
if (!$SearchWithDeepSeek) { return [pscustomobject]$result }

$release = (Get-AdbHelpExternalEvidenceKey 'shell am' $ApiLevel).Split('|')[1]
$am = $sources.primary["shell am|$release"]
if ($am -cmatch '/\+/(refs/tags/[^/]+)/') { $revision = $Matches[1] }
elseif ($release -ceq '36.1') { $revision = 'refs/heads/android16-qpr2-release' }
else { throw "No public AOSP release revision is configured for API $ApiLevel." }

$question = [ordered]@{
    command = $commandName
    apiLevel = $ApiLevel
    aospRevision = $revision
    knownSources = $result.implementationSources
}
$body = [ordered]@{
    model = 'deepseek-flash'
    thinking = @{ type = 'disabled' }
    temperature = 0
    max_tokens = 1500
    response_format = @{ type = 'json_object' }
    messages = @(
        @{ role = 'system'; content = @'
Identify up to four AOSP source files for the requested shell command at the supplied release. Follow the actual entry point, dispatcher, IPC handler and native implementation only where they handle this invocation. Avoid known files, unrelated libraries, tests, examples, generated files and invented paths. Return JSON with a candidates array or an empty array if uncertain. Each candidate has repository (omit the platform/ prefix), path within that repository, role (ENTRY_POINT, DISPATCHER, HANDLER or IMPLEMENTATION), and anchor (one complete, verbatim source line identifying the relevant implementation or delegation, 12 to 250 characters). Do not return URLs, revisions or line numbers in candidates. Example shape: {"candidates":[{"repository":"frameworks/base","path":"path/to/Handler.java","role":"HANDLER","anchor":"public int onCommand(String command) {"}]}
'@ }
        @{ role = 'user'; content = ConvertTo-Json -InputObject $question -Depth 8 -Compress }
    )
}
$payload = ConvertTo-Json -InputObject $body -Depth 10 -Compress
$apiKey = $env:DEEPSEEK_API_KEY
if ([string]::IsNullOrWhiteSpace($apiKey)) { $apiKey = [Environment]::GetEnvironmentVariable('DEEPSEEK_API_KEY', 'User') }
if ([string]::IsNullOrWhiteSpace($apiKey) -or $apiKey -match '\s') { throw 'Set DEEPSEEK_API_KEY to a valid key before requesting candidates.' }
$reply = Invoke-RestMethod -Uri 'https://api.deepseek.com/chat/completions' -Method Post -TimeoutSec 60 `
    -Headers @{ Authorization = "Bearer $apiKey" } -ContentType 'application/json' -Body $payload
if ($reply.choices.Count -ne 1 -or $reply.choices[0].finish_reason -cne 'stop') { throw 'DeepSeek did not return a complete candidate response.' }
$proposal = ConvertFrom-Json -InputObject $reply.choices[0].message.content
if ($proposal.candidates -isnot [array] -or $proposal.candidates.Count -gt 4) { throw 'Invalid DeepSeek candidate list.' }

$seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach ($source in $result.implementationSources) { [void]$seen.Add(($source.url -split '#', 2)[0]) }
$candidates = [Collections.Generic.List[object]]::new()
foreach ($item in $proposal.candidates) {
    if ($item.repository -isnot [string] -or $item.repository -cnotmatch '^[a-zA-Z0-9_-]+(?:/[a-zA-Z0-9_-]+)+$' -or
        $item.path -isnot [string] -or $item.path -cnotmatch '^[a-zA-Z0-9_.+@/-]+$' -or
        ($item.path.Split('/') | Where-Object { $_ -cin '', '.', '..' }) -or
        $item.role -cnotin 'ENTRY_POINT','DISPATCHER','HANDLER','IMPLEMENTATION' -or
        $item.anchor -isnot [string] -or $item.anchor.Trim().Length -lt 12 -or
        $item.anchor.Trim().Length -gt 250 -or $item.anchor -match '[\r\n]') {
        throw 'Invalid DeepSeek source candidate.'
    }
    $repo = "https://android.googlesource.com/platform/$($item.repository)/+/"
    $ref = $revision
    try {
        if ($ref.StartsWith('refs/heads/', [StringComparison]::Ordinal)) {
            $commit = (Invoke-WebRequest -Uri "${repo}${ref}?format=JSON" -UseBasicParsing -TimeoutSec 15).Content
            if ($commit -is [byte[]]) { $commit = [Text.Encoding]::UTF8.GetString($commit) }
            $ref = (ConvertFrom-Json -InputObject $commit.Substring(4)).commit
            if ($ref -cnotmatch '^[a-f0-9]{40}$') { throw 'Gitiles did not return a commit ID.' }
        }
        $path = ($item.path.Split('/') | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'
        $url = "$repo$ref/$path"
        if ($seen.Contains($url)) { continue }
        $encoded = (Invoke-WebRequest -Uri "${url}?format=TEXT" -UseBasicParsing -TimeoutSec 15).Content
        if ($encoded -is [byte[]]) { $encoded = [Text.Encoding]::ASCII.GetString($encoded) }
        $lines = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($encoded)) -split '\r?\n'
    } catch {
        Write-Verbose "Could not verify $($item.repository)/$($item.path) in $revision."
        continue
    }
    $anchors = @(for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i].Trim() -ceq $item.anchor.Trim()) { $i + 1 }
    })
    if ($anchors.Count -eq 1 -and $seen.Add($url)) {
        $candidates.Add([pscustomobject]@{ role = $item.role; url = "$url#$($anchors[0])"; anchor = $item.anchor.Trim() })
    }
}
$result.candidates = $candidates.ToArray()
[pscustomobject]$result
