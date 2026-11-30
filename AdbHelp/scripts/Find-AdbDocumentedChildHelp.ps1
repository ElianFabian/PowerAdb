#Requires -Version 5.1
<#
.SYNOPSIS
    Finds child help invocations documented in saved parent help.
.DESCRIPTION
    Reads verified publication manifests and their original help documents.
    Includes unchanged help and produces review candidates without invoking adb.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string[]]$ManifestPath,
    [string]$OutputPath
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Generation.psm1') -WarningAction SilentlyContinue

function Find-DocumentedChild($Command, [string]$Text) {
    $lines = $Text -split '\r?\n'
    $commandPrefix = [regex]::Escape($Command)
    $extractor = if ($Command -ceq 'shell svc') { 'Svc' } else { 'Generic' }
    $svcHelp = if ($extractor -ceq 'Svc') {
        $lines | Where-Object { $_ -match '^[ \t]*help[ \t]+.*\bsubcommands\b' } | Select-Object -First 1
    }
    foreach ($entry in Find-AdbGenerationSubcommands -Text $Text -Parent $Command -Extractor $extractor) {
        if ($entry.kind -cne 'CANDIDATE') { continue }
        if ($entry.evidence -match '^\s*\S+\s+\[?--help(?=[\s|\]]|$)') {
            [pscustomobject]@{ name=$entry.name; helpArguments=@($entry.name,'--help'); evidence=$entry.evidence; line=$entry.line }
        } elseif ($svcHelp -and $entry.helpEvidence -ceq 'GLOBAL_HELP') {
            [pscustomobject]@{ name=$entry.name; helpArguments=@('help',$entry.name); evidence=$entry.evidence; line=$entry.line; supportingEvidence=$svcHelp }
        }
    }
    $namePattern = '(?<Name>(?!help\b)[a-zA-Z0-9_][a-zA-Z0-9_.-]*)'
    $example = "(?<Quote>['`"])adb $commandPrefix $namePattern (?<Action>--help|-h|help)\k<Quote>"
    for ($index = 0; $index -lt $lines.Count; $index++) {
        if ($lines[$index] -cmatch $example) {
            [pscustomobject]@{ name=$Matches.Name; helpArguments=@($Matches.Name,$Matches.Action); evidence=$lines[$index]; line=$index + 1 }
        }
    }

    $synopsis = '(?m)^[Uu]sage:[ \t]+' + [regex]::Escape($Command.Substring(6)) +
        '[ \t]+(?:\[[^\r\n\]]+\][ \t]+)?(?<Placeholder>[A-Z][A-Z_-]+)[ \t]+\{[ \t]*COMMAND[ \t]*\|[ \t]*help[ \t]*\}'
    $syntax = [regex]::Match($Text, $synopsis)
    if (!$syntax.Success) { return }
    $syntaxLine = ($Text.Substring(0,$syntax.Index) -split '\r?\n').Count
    $placeholder = [regex]::Escape($syntax.Groups['Placeholder'].Value)
    $definition = "(?m)^[ \t]*(?:where[ \t]+)?$placeholder[ \t]*:=[ \t]*(?<Values>\{[^}]+\}|[^\r\n]+)"
    if ($Text -cnotmatch $definition) { return }
    $list = $Matches[0]
    $values = @($Matches.Values.Trim().Trim('{','}').Split('|') | ForEach-Object { $_.Trim() })
    if (@($values | Where-Object { $_ -cnotmatch "^$namePattern$" }).Count) { return }
    foreach ($value in $values) {
        [pscustomobject]@{ name=$value; helpArguments=@($value,'help'); evidence=$syntax.Value; line=$syntaxLine; supportingEvidence=$list }
    }
}

$observations = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
foreach ($path in $ManifestPath) {
    $manifest = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
    $receiptPath = Join-Path (Split-Path -Parent $path) 'completed.json'
    $receipt = Get-Content -LiteralPath $receiptPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($manifest.schemaVersion -ne 1 -or $receipt.cacheKey -cne $manifest.cacheKey -or
        $receipt.manifestHash -cne (Get-FileHash -LiteralPath $path).Hash) { throw "Invalid publication receipt for $path." }
    foreach ($row in $manifest.observations) {
        $key = "$($row.command)|$($row.access)|$($row.apiLevel)"
        if ($observations.ContainsKey($key)) {
            $prior = $observations[$key]
            if ($row.documentHash -cne $prior.documentHash -or $row.status -cne $prior.status) {
                throw "Conflicting saved observations for $key."
            }
            continue
        }
        $observations.Add($key,$row)
    }
}

$documentCount = 0
$cases = @(foreach ($group in $observations.Values | Where-Object hasHelp | Group-Object command,documentHash -CaseSensitive) {
    $first = $group.Group[0]
    $text = [IO.File]::ReadAllText($first.document)
    if ((Get-AdbGenerationHash $text) -cne $first.documentHash) { throw "Help hash mismatch for $($first.document)." }
    $documentCount++
    foreach ($candidate in Find-DocumentedChild $first.command $text) {
        foreach ($source in $group.Group) {
            $childKey = "$($source.command) $($candidate.name)|$($source.access)|$($source.apiLevel)"
            $child = $observations[$childKey]
            $row = [ordered]@{
                command=$source.command; name=$candidate.name; helpArguments=$candidate.helpArguments
                apiLevel=$source.apiLevel; access=$source.access; evidence=$candidate.evidence; line=$candidate.line
                documentHash=$source.documentHash
                childStatus=if ($null -eq $child) { 'UNOBSERVED' } else { $child.status }
            }
            if ($candidate.supportingEvidence) { $row.supportingEvidence = $candidate.supportingEvidence }
            if ($null -ne $child.helpSwitch) { $row.capturedHelpSwitch = $child.helpSwitch }
            [pscustomobject]$row
        }
    }
})
$report = [pscustomobject]@{ schemaVersion=1; scannedDocuments=$documentCount
    candidates=@($cases | Sort-Object command,name,access,apiLevel,@{Expression={$_.helpArguments -join ' '}} -CaseSensitive -Unique) }
if ($OutputPath) { Write-AdbGenerationJson -Path $OutputPath -Value $report }
$report
