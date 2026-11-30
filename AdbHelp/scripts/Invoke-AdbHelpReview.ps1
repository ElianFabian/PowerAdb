#Requires -Version 5.1
<#
.SYNOPSIS
    Plans or runs an independent Pro review of saved DeepSeek classifications.
.DESCRIPTION
    Review missing or flagged decisions by default. Use ReviewAll to audit the
    entire first-pass scope or ReviewDiffId to add specific diffs. Pro receives
    the full history and selected diff identities without the first pass's labels.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$DiffBundle,
    [Parameter(Mandatory)][string]$FirstPassReport,
    [string[]]$ReviewDiffId = @(),
    [switch]$ReviewAll,
    [switch]$BlindReview,
    [string]$AospScopes,
    [string]$AospOutputDirectory,
    [string]$CacheDirectory = (Join-Path $PSScriptRoot '../.raw-adb-help/deepseek-review-cache'),
    [string]$ReportPath,
    [ValidateScript({ $_ -gt 0 })][decimal]$BudgetUsd = 0.50,
    [switch]$FallbackOnTimeout,
    [ValidateScript({ $_ -gt 0 })][decimal]$FallbackBudgetUsd = 0.05,
    [switch]$Execute
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Generation.psm1') -WarningAction SilentlyContinue
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Json.psm1')
$classifier = Join-Path $PSScriptRoot 'Invoke-AdbHelpClassifier.ps1'
$provider = Join-Path $PSScriptRoot 'Invoke-AdbHelpDeepSeek.ps1'

function Read-ReviewJson([string]$Path) {
    Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-AdbJson
}

function Read-ValidatedReview($History) {
    if (!$History.replayDirectory -and $History.status -cne 'CACHED') { return }
    $requestPath = Join-Path $History.directory 'request.json'
    $responsePath = Join-Path $History.directory 'response.json'
    & $classifier -RequestPath $requestPath -ResponsePath $responsePath | Out-Null
    if ((Read-ReviewJson $requestPath).requestId -cne $History.requestId) {
        throw "The cached reviewer request differs from the plan for '$($History.command)'."
    }
    (Read-ReviewJson $responsePath).classifications
}

$first = Read-ReviewJson $FirstPassReport
if ($first.deepSeek) { $first = $first.deepSeek }
if (!$first.Contains('histories')) { throw 'Expected a saved DeepSeek first-pass receipt.' }
$bundle = Read-ReviewJson $DiffBundle
if ($bundle.schemaVersion -ne 2) { throw 'Expected a schema-2 diff bundle.' }
$bundleDiffs = @{}
foreach ($diff in $bundle.diffs) { $bundleDiffs.Add($diff.id, $diff) }

$eligible = [ordered]@{}
$firstDecisions = @{}
$firstProblems = @{}
foreach ($history in $first.histories) {
    $firstProblems[$history.command] = $history.problem
    $requestPath = Join-Path $history.directory 'request.json'
    if (!(Test-Path -LiteralPath $requestPath -PathType Leaf)) {
        throw "No saved first-pass request for '$($history.command)'. Run the first pass with Execute before reviewing it."
    }
    $request = Read-ReviewJson $requestPath
    if ($request.requestId -cne $history.requestId -or $request.role -ceq 'reviewer') {
        throw "Expected the original first-pass request for '$($history.command)'."
    }
    foreach ($diff in $request.diffs) {
        $original = $bundleDiffs[$diff.diffId]
        $pairs = ($diff.comparisons | ForEach-Object { "$($_.fromApi):$($_.toApi)" } | Sort-Object) -join ','
        $originalPairs = ($original.comparisons | ForEach-Object { "$($_.fromApi):$($_.toApi)" } | Sort-Object) -join ','
        if ($diff.command -cne $history.command -or !$original -or $diff.command -cne $original.command -or
            $diff.access -cne $original.access -or $diff.hunks -cne $original.hunks -or $pairs -cne $originalPairs) {
            throw "First-pass request does not match the supplied bundle: $($diff.diffId)"
        }
        if (!$diff.Contains('reviewedClassification')) { $eligible.Add($diff.diffId, $diff) }
    }
    $responsePath = Join-Path $history.directory 'response.json'
    if ($history.replayDirectory -or ($history.status -ceq 'CACHED' -and (Test-Path -LiteralPath $responsePath -PathType Leaf))) {
        & $classifier -RequestPath $requestPath -ResponsePath $responsePath | Out-Null
        foreach ($decision in (Read-ReviewJson $responsePath).classifications) {
            $firstDecisions.Add($decision.diffId, $decision)
        }
    }
}
foreach ($id in $ReviewDiffId) {
    if (!$eligible.Contains($id)) { throw "Diff is outside the first-pass review scope: $id" }
}
$evidenceIds = @{}
$unresolvedEvidence = @{}
$evidencePath = $null
$enrichedBundle = $DiffBundle
if ($AospOutputDirectory -and !$AospScopes) { throw 'AospOutputDirectory requires AospScopes.' }
if ($AospScopes) {
    if (!$AospOutputDirectory) { throw 'Specify AospOutputDirectory with AospScopes.' }
    $output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($AospOutputDirectory)
    $enrichedBundle = Join-Path $output 'enriched-diffs.json'
    $evidencePath = Join-Path $output 'aosp-evidence.json'
    $baseBundlePath = (Resolve-Path -LiteralPath $DiffBundle).Path
    $scopePath = (Resolve-Path -LiteralPath $AospScopes).Path
    if ($baseBundlePath -iin @($enrichedBundle, $evidencePath) -or $scopePath -iin @($enrichedBundle, $evidencePath)) {
        throw 'AospOutputDirectory would overwrite a source input.'
    }
    $python = Get-Command python -CommandType Application -ErrorAction Stop | Select-Object -First 1
    & $python.Source (Join-Path $PSScriptRoot 'Find-AdbAospOptionEvidence.py') --bundle $baseBundlePath --scopes $scopePath --output $enrichedBundle --report $evidencePath
    if ($LASTEXITCODE -ne 0) { throw 'AOSP evidence scan did not complete.' }
    foreach ($fact in (Read-ReviewJson $evidencePath)) {
        if ($eligible.Contains($fact.diffId) -and ($fact.older -or $fact.newer)) {
            $evidenceIds[$fact.diffId] = $true
        }
        if ($eligible.Contains($fact.diffId) -and ($fact.olderScopeAvailable -or $fact.newerScopeAvailable) -and
            !$fact.older -and !$fact.newer) {
            $unresolvedEvidence[$fact.diffId] += @($fact.option)
        }
    }
}
$selected = @($eligible.Keys | Where-Object {
    $ReviewAll -or $_ -cin $ReviewDiffId -or $evidenceIds.ContainsKey($_) -or !$firstDecisions[$_] -or $firstDecisions[$_].needsReview
})

$reviewer = $null
$reviewDecisions = @{}
$reviewProblems = @{}
$timeouts = @{}
if ($selected.Count) {
    $options = @{
        DiffBundle = $enrichedBundle; ReviewDiffId = $selected
        Command = @($selected | ForEach-Object { $eligible[$_].command } | Sort-Object -CaseSensitive -Unique)
        Model = 'deepseek-v4-pro'; Thinking = $true; MaxOutputTokens = 12000
        CacheDirectory = $CacheDirectory; BudgetUsd = $BudgetUsd; Execute = $Execute; BlindReview = $BlindReview
    }
    $reviewer = & $provider @options
    foreach ($history in $reviewer.histories) {
        $reviewProblems[$history.command] = $history.problem
        if ($history.failureKind -ceq 'TIMEOUT') { $timeouts[$history.command] = $true }
        foreach ($decision in (Read-ValidatedReview $history)) {
            $reviewDecisions.Add($decision.diffId, $decision)
        }
    }
}

$fallback = $null
$fallbackProblems = @{}
$fallbackDecisions = @{}
$fallbackIds = @($selected | Where-Object {
    $FallbackOnTimeout -and $evidenceIds.ContainsKey($_) -and $timeouts.ContainsKey($eligible[$_].command) -and !$reviewDecisions[$_]
})
if ($fallbackIds.Count) {
    $options = @{
        DiffBundle = $enrichedBundle; ReviewDiffId = $fallbackIds
        Command = @($fallbackIds | ForEach-Object { $eligible[$_].command } | Sort-Object -CaseSensitive -Unique)
        Model = 'deepseek-flash'; Thinking = $true; MaxOutputTokens = 12000
        CacheDirectory = Join-Path $CacheDirectory 'timeout-fallback'
        BudgetUsd = $FallbackBudgetUsd; BlindReview = $BlindReview
    }
    $fallback = & $provider @options
    if ($Execute -and $fallback.estimatedAllowanceUsd -le $FallbackBudgetUsd) {
        $fallback = & $provider @options -Execute
    }
    foreach ($history in $fallback.histories) {
        $fallbackProblems[$history.command] = $history.problem
        if ($Execute -and $fallback.estimatedAllowanceUsd -gt $FallbackBudgetUsd -and $history.status -ceq 'PLANNED') {
            $fallbackProblems[$history.command] = 'The planned fallback exceeds FallbackBudgetUsd.'
        }
        foreach ($decision in (Read-ValidatedReview $history)) {
            $fallbackDecisions.Add($decision.diffId, $decision)
        }
    }
}

$reviews = @(foreach ($id in $selected) {
    $before = $firstDecisions[$id]
    $after = $reviewDecisions[$id]
    if (!$after) { $after = $fallbackDecisions[$id] }
    $action = if (!$after) { 'PENDING' }
        elseif ($after.needsReview) { 'NEEDS_EVIDENCE' }
        elseif (!$before.label) { 'PROPOSED_LABEL' }
        elseif ($before.label -ceq $after.label) { 'AGREEMENT' }
        elseif (($before.label -split '-')[0] -ceq ($after.label -split '-')[0]) { 'DIFFERENT_SUBTYPE' }
        else { 'DIFFERENT_ACTION' }
    $diff = $eligible[$id]
    [pscustomobject][ordered]@{
        diffId = $id
        command = $diff.command
        access = $diff.access
        comparisons = @($diff.comparisons | ForEach-Object { [ordered]@{ fromApi = $_.fromApi; toApi = $_.toApi } })
        status = $action
        aospEvidence = $evidenceIds.ContainsKey($id)
        firstPass = $before
        reviewer = $after
        reviewerModel = $(if ($reviewDecisions[$id]) { 'deepseek-v4-pro' } elseif ($fallbackDecisions[$id]) { 'deepseek-flash' })
        promptReviewCandidate = ($action -in @('DIFFERENT_ACTION', 'DIFFERENT_SUBTYPE') -and $after.reviewBasis -ceq 'DIFF')
        firstPassProblem = $firstProblems[$diff.command]
        reviewProblem = $reviewProblems[$diff.command]
        fallbackProblem = $(if ($id -cin $fallbackIds) { $fallbackProblems[$diff.command] })
    }
})
$report = [pscustomobject][ordered]@{
    schemaVersion = 1
    model = 'deepseek-v4-pro'
    aospEvidenceReport = $evidencePath
    aospUnmatched = @($unresolvedEvidence.Keys | Sort-Object | ForEach-Object {
        [pscustomobject]@{ diffId = $_; command = $eligible[$_].command; options = @($unresolvedEvidence[$_] | Sort-Object -Unique) }
    })
    selectedDiffs = $reviews.Count
    plannedCalls = [int]$reviewer.plannedCalls + [int]$fallback.plannedCalls
    sent = [int]$reviewer.sent + [int]$fallback.sent
    estimatedAllowanceUsd = [decimal]$reviewer.estimatedAllowanceUsd + [decimal]$fallback.estimatedAllowanceUsd
    estimatedNewPeakUsd = [decimal]$reviewer.estimatedNewPeakUsd + [decimal]$fallback.estimatedNewPeakUsd
    unconfirmedUsage = [int]$reviewer.unconfirmedUsage + [int]$fallback.unconfirmedUsage
    fallbackDiffs = $fallbackIds
    requests = @(foreach ($run in @($reviewer, $fallback)) {
        foreach ($history in $run.histories) {
            [pscustomobject][ordered]@{
                model = $run.model; command = $history.command; requestId = $history.requestId
                historyDiffs = $history.historyDiffs; requestedDiffs = $history.diffs; requestBytes = $history.requestBytes
                elapsedMs = $history.elapsedMs; httpStatus = $history.httpStatus; sent = $history.sent
                status = $history.status; failureKind = $history.failureKind
                inputTokens = $history.usage.prompt_tokens; outputTokens = $history.usage.completion_tokens
            }
        }
    })
    reviews = $reviews
}
if ($ReportPath) {
    $path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ReportPath)
    Write-AdbGenerationJson -Path $path -Value $report
}
$report
