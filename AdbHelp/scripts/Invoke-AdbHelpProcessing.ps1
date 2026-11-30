#Requires -Version 5.1
<#
.SYNOPSIS
    Builds processed shell help from saved captures and classifier replies.
.DESCRIPTION
    Use SourceRoot to build a verified preview first. Omit it to reuse an
    existing preview. The processing entry point does not use adb or emulators.
#>
[CmdletBinding()]
param(
    [string[]]$SourceRoot = @(),
    [Parameter(Mandatory)][string]$PreviewDirectory,
    [string[]]$Command = @(),
    [string[]]$ReplayDirectory = @(),
    [Parameter(Mandatory)][string]$OutputDirectory,
    [switch]$DeepSeek,
    [switch]$ExecuteDeepSeek,
    [string]$DeepSeekCacheDirectory,
    [ValidateSet('deepseek-flash', 'deepseek-v4-pro')][string]$DeepSeekModel = 'deepseek-flash',
    [switch]$DeepSeekThinking,
    [ValidateRange(1, 393216)][int]$DeepSeekMaxOutputTokens,
    [ValidateScript({ $_ -gt 0 })][decimal]$DeepSeekBudgetUsd = 0.50
)

$ErrorActionPreference = 'Stop'
if ($ExecuteDeepSeek -and (!$DeepSeek -or !$Command.Count)) {
    throw 'ExecuteDeepSeek requires DeepSeek and an explicit Command list.'
}
if ($SourceRoot.Count) {
    & (Join-Path $PSScriptRoot 'Build-AdbHelpPreview.ps1') -SourceRoot $SourceRoot -OutputDirectory $PreviewDirectory -DataOnly | Out-Null
}
if (!$Command.Count -or $DeepSeek) {
    $index = Get-Content -LiteralPath (Join-Path $PreviewDirectory 'index.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $available = @($index.observations.command | Where-Object { $_ -clike 'shell *' } | Sort-Object -CaseSensitive -Unique)
    if (!$available.Count) { throw 'The verified preview contains no shell commands.' }
    if (!$Command.Count) { $Command = $available }
    foreach ($name in $Command) {
        if ($name -cnotin $available) { throw "Expected a shell command from the verified preview: $name" }
    }
}

$providerResult = $null
if ($DeepSeek) {
    $options = @{
        DiffBundle = (Join-Path $PreviewDirectory 'diffs.json'); Command = $Command; Model = $DeepSeekModel
        Thinking = $DeepSeekThinking; BudgetUsd = $DeepSeekBudgetUsd; Execute = $ExecuteDeepSeek
    }
    if ($DeepSeekCacheDirectory) { $options.CacheDirectory = $DeepSeekCacheDirectory }
    if ($DeepSeekMaxOutputTokens) { $options.MaxOutputTokens = $DeepSeekMaxOutputTokens }
    $providerResult = & (Join-Path $PSScriptRoot 'Invoke-AdbHelpDeepSeek.ps1') @options
    if (!$ExecuteDeepSeek) { return $providerResult }
    $ReplayDirectory += $providerResult.replayDirectories
}
$published = & (Join-Path $PSScriptRoot 'Publish-AdbHelpPilot.ps1') -PreviewDirectory $PreviewDirectory -Command $Command -ReplayDirectory $ReplayDirectory -OutputDirectory $OutputDirectory
if ($providerResult) { $published | Add-Member -NotePropertyName deepSeek -NotePropertyValue $providerResult }
$published
