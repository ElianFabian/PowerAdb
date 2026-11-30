#Requires -Version 5.1
<#
.SYNOPSIS
    Prepare a reviewed help batch and write its staging snapshot.
.DESCRIPTION
    Use saved captures or select APIs for generation. Device and provider work
    have separate execution switches. Source-based review keeps disagreements
    pending in staging.
#>
[CmdletBinding(DefaultParameterSetName='Saved')]
param(
    [Parameter(Mandatory, ParameterSetName='Saved')][ValidateNotNullOrEmpty()][string[]]$SourceRoot,
    [Parameter(Mandatory, ParameterSetName='Generate')][ValidateNotNullOrEmpty()][string[]]$ApiLevels,
    [Parameter(ParameterSetName='Generate')][switch]$ExecuteGeneration,
    [Parameter(ParameterSetName='Generate')][switch]$StartNextAvd,
    [Parameter(Mandatory)][ValidatePattern('^shell [^\s]+(?: [^\s]+)*$')][string[]]$Command,
    [Parameter(Mandatory)][string]$WorkDirectory,
    [string[]]$ReplayDirectory = @(),
    [string]$AospScopes,
    [string]$FlashCacheDirectory,
    [string]$ProCacheDirectory,
    [ValidateScript({$_ -gt 0})][decimal]$FlashBudgetUsd = 0.20,
    [ValidateScript({$_ -gt 0})][decimal]$ReviewBudgetUsd = 0.50,
    [ValidateScript({$_ -gt 0})][decimal]$FallbackBudgetUsd = 0.05,
    [switch]$ExecuteProviders
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Generation.psm1') -WarningAction SilentlyContinue
$work = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($WorkDirectory)
$reference = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../commands'))
$referencePrefix = $reference + [IO.Path]::DirectorySeparatorChar
if ($work.TrimEnd([IO.Path]::DirectorySeparatorChar) -ieq $reference -or
    $work.StartsWith($referencePrefix, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Choose a work directory outside the reference catalog.'
}

if ($PSCmdlet.ParameterSetName -eq 'Generate') {
    $generated = Join-Path $work 'capture'
    $collection = @{
        Root = $generated; ApiLevels = $ApiLevels; ReadOnly = $true; Execute = $ExecuteGeneration; StartNextAvd = $StartNextAvd
        CommandFilter = @($Command | ForEach-Object { ($_ -split ' ')[1] } | Sort-Object -CaseSensitive -Unique)
        ChildFilter = @($Command | Where-Object { $_ -cmatch '^shell \S+ ' })
    }
    if ($collection.ChildFilter.Count) { $collection.MaxChildren = $collection.ChildFilter.Count }
    if (!$ExecuteGeneration) {
        & (Join-Path $PSScriptRoot 'Export-RawAdbData.ps1') @collection
        return
    }
    & (Join-Path $PSScriptRoot 'Export-RawAdbData.ps1') @collection | Out-Null
    $SourceRoot = @($generated)
}

$preview = Join-Path $work 'preview'
& (Join-Path $PSScriptRoot 'Build-AdbHelpPreview.ps1') -SourceRoot $SourceRoot -OutputDirectory $preview -DataOnly | Out-Null
$index = Get-Content -LiteralPath (Join-Path $preview 'index.json') -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($name in $Command) {
    if ($name -cnotin $index.observations.command) { throw "No verified capture for '$name'." }
}
$bundle = Join-Path $preview 'diffs.json'
if (!$FlashCacheDirectory) { $FlashCacheDirectory = Join-Path $work 'flash-cache' }
if (!$ProCacheDirectory) { $ProCacheDirectory = Join-Path $work 'pro-cache' }
$firstOptions = @{
    DiffBundle = $bundle; Command = $Command; Thinking = $true; MaxOutputTokens = 12000
    CacheDirectory = $FlashCacheDirectory; BudgetUsd = $FlashBudgetUsd; Execute = $ExecuteProviders
}
$first = & (Join-Path $PSScriptRoot 'Invoke-AdbHelpDeepSeek.ps1') @firstOptions
$firstPath = Join-Path $work 'flash.json'
Write-AdbGenerationJson $firstPath $first
$firstReplies = @($first.histories | Where-Object { $_.replayDirectory -or $_.status -ceq 'CACHED' } | ForEach-Object directory)
$replays = @($ReplayDirectory) + $firstReplies

$review = $null
$reviewPending = @()
$saved = @($first.histories | Where-Object { $_.status -cne 'PLANNED' })
if ($saved.Count) {
    $reviewInput = Join-Path $work 'review-input.json'
    Write-AdbGenerationJson $reviewInput @{ histories = $saved }
    $options = @{
        DiffBundle = $bundle; FirstPassReport = $reviewInput; CacheDirectory = $ProCacheDirectory
        ReportPath = Join-Path $work 'review.json'; BudgetUsd = $ReviewBudgetUsd; Execute = $ExecuteProviders
        FallbackOnTimeout = $true; FallbackBudgetUsd = $FallbackBudgetUsd
    }
    if ($AospScopes) {
        $options.AospScopes = $AospScopes
        $options.AospOutputDirectory = Join-Path $work 'aosp'
    }
    $review = & (Join-Path $PSScriptRoot 'Invoke-AdbHelpReview.ps1') @options
    $reviewPending = @($review.reviews | Where-Object status -cne 'AGREEMENT' | ForEach-Object diffId)
}
$stage = @{
    PreviewDirectory = $preview; Command = $Command; ReplayDirectory = $replays
    OutputDirectory = Join-Path $work 'staged'; ReviewPendingDiffId = $reviewPending
}
$snapshot = & (Join-Path $PSScriptRoot 'Publish-AdbHelpPilot.ps1') @stage
$manifest = Get-Content -LiteralPath $snapshot.manifest -Raw -Encoding UTF8 | ConvertFrom-Json
$commands = @(foreach ($name in ($Command | Sort-Object -CaseSensitive -Unique)) {
    $observed = @($manifest.observations | Where-Object command -ceq $name)
    $pending = @($manifest.pending | Where-Object { $_.command -ceq $name -or $name -cin $_.observations.command })
    $rootHelp = @($observed | Where-Object { $_.access -ceq 'root' -and $_.hasHelp })
    $blocked = @(foreach ($row in $observed) {
        if ($row.status -cnotin @('UNRESOLVED', 'EXECUTION_FAILED')) { continue }
        if ($row.status -ceq 'EXECUTION_FAILED' -and $row.access -ceq 'shell' -and
            @($rootHelp | Where-Object { $_.apiLevel -ceq $row.apiLevel -and $_.buildFingerprint -ceq $row.buildFingerprint }).Count) { continue }
        $row
    })
    $status = if ($pending.Count -or $blocked.Count) { 'PENDING' }
        elseif (@($observed | Where-Object hasHelp).Count) { 'READY' }
        else { 'NO_HELP_DOCUMENT' }
    [pscustomobject]@{ command = $name; status = $status; observedApis = @($observed.apiLevel | Sort-Object -Unique).Count
        pendingComparisons = $pending.Count; unresolvedCaptures = $blocked.Count }
})
$report = [pscustomobject][ordered]@{
    preview = $preview; manifest = $snapshot.manifest; stagingCacheHit = $snapshot.cacheHit
    flashReport = $firstPath
    reviewReport = $(if ($review) { Join-Path $work 'review.json' })
    providerCalls = [int]$first.sent + [int]$review.sent
    readyCommands = @($commands | Where-Object status -ceq 'READY').Count
    commands = $commands
}
Write-AdbGenerationJson (Join-Path $work 'batch.json') $report
$report
