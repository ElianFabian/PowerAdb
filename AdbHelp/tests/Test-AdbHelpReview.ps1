#Requires -Version 5.1
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$scripts = Join-Path $PSScriptRoot '../scripts'
Import-Module (Join-Path $scripts 'AdbHelp.Generation.psm1') -WarningAction SilentlyContinue
Import-Module (Join-Path $scripts 'AdbHelp.Json.psm1')
Import-Module (Join-Path $scripts 'AdbHelp.ClassifierLineIds.psm1')
$classifier = Join-Path $scripts 'Invoke-AdbHelpClassifier.ps1'
$review = Join-Path $scripts 'Invoke-AdbHelpReview.ps1'
$provider = Join-Path $scripts 'Invoke-AdbHelpDeepSeek.ps1'
$root = Join-Path ([IO.Path]::GetTempPath()) ('PowerAdb-review-' + [guid]::NewGuid().ToString('N'))
$command = 'shell review-fixture'
$ids = @(('a' * 64), ('b' * 64))
$diffs = @(for ($i = 0; $i -lt $ids.Count; $i++) {
    [ordered]@{
        id = $ids[$i]; command = $command; access = 'shell'
        comparisons = @([ordered]@{ fromApi = [string](30 + $i); toApi = [string](31 + $i); observationIds = @() })
        hunks = "@@ -1 +1 @@`n-old wording`n+new option`n"
    }
})
$diffs[0].comparisons += [ordered]@{ fromApi = '36.1'; toApi = '37.0'; observationIds = @() }
$diffs[1].hunks = "@@ -1 +1 @@`n-old wording`n+--extra: optional mode`n"
$bundle = Join-Path $root 'diffs.json'
$receipt = Join-Path $root 'first-pass.json'
$request = Join-Path $root 'request.json'
$response = Join-Path $root 'response.json'
$reportPath = Join-Path $root 'review-report.json'
$reviewRequest = Join-Path $root 'review-request.json'
$reviewResponse = Join-Path $root 'review-response.json'
$scopesPath = Join-Path $root 'scopes.json'
$sourcePath = Join-Path $root 'Parser.java'
$evidenceDirectory = Join-Path $root 'aosp'
try {
    Write-AdbGenerationJson $bundle ([ordered]@{ schemaVersion = 2; diffs = $diffs; reviewObservations = @() })
    $initial = & $classifier -DiffBundle $bundle -Command $command -RequestPath $request
    $reply = [ordered]@{
        requestId = $initial.requestId
        classifications = @(
            [ordered]@{ diffId = $ids[0]; label = $null; needsReview = $true; evidence = 'Review this.'; evidenceLines = @('+new option') },
            [ordered]@{ diffId = $ids[1]; label = 'SAME-MISCELLANEOUS'; needsReview = $false; evidence = 'Same interface.'; evidenceLines = @('+--extra: optional mode') }
        )
        subcommandsWithHelp = @()
    }
    Write-AdbGenerationJson $response $reply
    $history = [ordered]@{ command = $command; directory = $root; replayDirectory = $root; requestId = $initial.requestId }
    Write-AdbGenerationJson $receipt ([ordered]@{ histories = @($history) })
    $options = @{ DiffBundle = $bundle; FirstPassReport = $receipt; CacheDirectory = Join-Path $root 'cache' }
    $default = & $review @options
    $audit = & $review @options -ReviewAll
    $explicit = & $review @options -ReviewDiffId $ids[1] -ReportPath $reportPath
    if ($default.selectedDiffs -ne 1 -or $default.reviews[0].diffId -cne $ids[0] -or $default.sent -or
        $audit.selectedDiffs -ne 2 -or $audit.plannedCalls -ne 1 -or $audit.sent -or
        $explicit.selectedDiffs -ne 2 -or ([IO.File]::ReadAllText($reportPath) | ConvertFrom-AdbJson).selectedDiffs -ne 2) {
        throw 'Unexpected review scope or saved report.'
    }
    Write-AdbGenerationText $sourcePath 'if ("--extra".equals(arg)) { enableExtra(); }'
    Write-AdbGenerationJson $scopesPath @{ $command = @{ '31' = @{
        file = 'Parser.java'; url = 'https://example.com/Parser.java'; lines = @(1,1); argumentPattern = 'arg'
    } } }
    $sourceReview = & $review @options -AospScopes $scopesPath -AospOutputDirectory $evidenceDirectory
    $routed = @($sourceReview.reviews | Where-Object aospEvidence)
    if ($sourceReview.selectedDiffs -ne 2 -or $routed.Count -ne 1 -or $routed[0].diffId -cne $ids[1] -or $sourceReview.sent) {
        throw 'The AOSP match should route a confident first-pass decision.'
    }
    $enriched = Join-Path $evidenceDirectory 'enriched-diffs.json'
    $planOptions = @{
        DiffBundle = $enriched; Command = $command; ReviewDiffId = $ids
        Model = 'deepseek-v4-pro'; Thinking = $true; MaxOutputTokens = 12000; CacheDirectory = $options.CacheDirectory
    }
    $pro = & $provider @planOptions
    $cachedDir = $pro.histories[0].directory
    $attemptPath = Join-Path $cachedDir 'attempt.json'
    $transportPath = Join-Path $cachedDir 'transport.json'
    Write-AdbGenerationJson $attemptPath @{ startedUtc = '2026-01-01T00:00:00Z' }
    $noMarker = & $review @options -AospScopes $scopesPath -AospOutputDirectory $evidenceDirectory -FallbackOnTimeout
    if ($noMarker.fallbackDiffs.Count) { throw 'An unclassified transport failure triggered fallback.' }
    Write-AdbGenerationJson $transportPath @{ failureKind = 'TIMEOUT'; timeoutSeconds = 120; elapsedMs = 120004 }
    $timeout = & $review @options -AospScopes $scopesPath -AospOutputDirectory $evidenceDirectory -FallbackOnTimeout
    if ($timeout.fallbackDiffs.Count -ne 1 -or $timeout.fallbackDiffs[0] -cne $ids[1] -or $timeout.plannedCalls -ne 1 -or $timeout.sent) {
        throw 'Fallback must plan only the unreviewed timeout diff with source evidence.'
    }
    $primaryRequest, $fallbackRequest = $timeout.requests
    if ($timeout.requests.Count -ne 2 -or $primaryRequest.elapsedMs -ne 120004 -or $primaryRequest.failureKind -cne 'TIMEOUT' -or
        $primaryRequest.historyDiffs -ne 2 -or $primaryRequest.requestedDiffs -ne 2 -or $primaryRequest.requestBytes -le 0 -or
        $fallbackRequest.historyDiffs -ne 2 -or $fallbackRequest.requestedDiffs -ne 1 -or $null -ne $fallbackRequest.elapsedMs) {
        throw 'Request metrics must retain saved timeout duration and distinguish planned fallback from replay.'
    }
    $tooSmall = & $review @options -AospScopes $scopesPath -AospOutputDirectory $evidenceDirectory -FallbackOnTimeout -FallbackBudgetUsd 0.000001 -Execute
    if ($tooSmall.sent -or $tooSmall.reviews[1].fallbackProblem -notlike '*exceeds FallbackBudgetUsd*') {
        throw 'The fallback budget must suppress fresh sends without discarding the review report.'
    }
    $history.replayDirectory = $null
    $history.problem = 'Response omitted one diff.'
    Write-AdbGenerationJson $receipt ([ordered]@{ histories = @($history) })
    $failed = & $review @options
    if ($failed.selectedDiffs -ne 2 -or $failed.reviews[0].firstPass -or
        $failed.reviews[0].firstPassProblem -cne $history.problem) {
        throw 'A failed first pass should route its pending decisions and report the failure.'
    }

    $prepared = & $classifier -DiffBundle $bundle -Command $command -ReviewDiffId $ids[0] -RequestPath $reviewRequest -PassThru
    $numbered = ConvertTo-AdbNumberedRequest $prepared.requestJson | ConvertFrom-AdbJson
    if ($prepared.diffs -ne 1 -or $numbered.role -cne 'reviewer' -or $numbered.diffs.Count -ne 2 -or
        !$numbered.diffs[1].contextOnly -or $numbered.responseSchema.properties.classifications.maxItems -ne 1) {
        throw 'The reviewer request lost context or allowed extra decisions.'
    }
    if ($numbered.diffs[0].apiHeader -cne "API 30 -> API 31`nAPI 36.1 -> API 37.0" -or
        $numbered.diffs[0].hunks -cnotmatch '^1\|H\|@@') {
        throw 'The request lost an API pair or changed citation positions.'
    }
    $reply.requestId = $prepared.requestId
    $reply.classifications = @($reply.classifications[0])
    $reply.classifications[0].reviewBasis = 'MISSING_EVIDENCE'
    Write-AdbGenerationJson $reviewResponse $reply
    $accepted = & $classifier -RequestPath $reviewRequest -ResponsePath $reviewResponse
    if ($accepted.validated -ne 1 -or $accepted.needsReview -ne 1) { throw 'The review did not validate.' }
    $reply.classifications[0].diffId = $ids[1]
    Write-AdbGenerationJson $reviewResponse $reply
    try {
        & $classifier -RequestPath $reviewRequest -ResponsePath $reviewResponse | Out-Null
        throw 'The validator accepted a decision for context.'
    } catch {
        if ($_.Exception.Message -notlike 'Unknown or duplicate diff ID:*') { throw }
    }
    $reply.classifications[0].diffId = $ids[0]
    $reply.classifications[0].label = 'SAME-MISCELLANEOUS'
    $reply.classifications[0].needsReview = $false
    $reply.classifications[0].reviewBasis = 'VERIFIED_SOURCE'
    Write-AdbGenerationJson $reviewResponse $reply
    try {
        & $classifier -RequestPath $reviewRequest -ResponsePath $reviewResponse | Out-Null
        throw 'The validator accepted a source claim with no evidence.'
    } catch {
        if ($_.Exception.Message -notlike 'Reviewer claimed verified source evidence*') { throw }
    }
} finally {
    foreach ($path in @($bundle, $receipt, $request, $response, $reviewRequest, $reviewResponse, $reportPath, $scopesPath, $sourcePath,
        (Join-Path $evidenceDirectory 'enriched-diffs.json'), (Join-Path $evidenceDirectory 'aosp-evidence.json'))) { [IO.File]::Delete($path) }
    if ([IO.Directory]::Exists($evidenceDirectory)) { [IO.Directory]::Delete($evidenceDirectory) }
    if ($cachedDir -and [IO.Directory]::Exists($cachedDir)) {
        [IO.File]::Delete($attemptPath)
        [IO.File]::Delete($transportPath)
        [IO.Directory]::Delete($cachedDir)
        [IO.File]::Delete((Join-Path $options.CacheDirectory 'deepseek.lock'))
        [IO.Directory]::Delete($options.CacheDirectory)
    }
    if ([IO.Directory]::Exists($root)) { [IO.Directory]::Delete($root) }
}
'Independent review checks passed. No network request was sent.'
