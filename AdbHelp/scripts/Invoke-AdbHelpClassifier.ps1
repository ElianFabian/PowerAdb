#Requires -Version 5.1
[CmdletBinding(DefaultParameterSetName='PrepareCommand')]
param(
    [Parameter(Mandatory, ParameterSetName='PrepareCommand')]
    [Parameter(Mandatory, ParameterSetName='PrepareDiffs')][string]$DiffBundle,
    [Parameter(Mandatory, ParameterSetName='PrepareCommand')][ValidateNotNullOrEmpty()][string]$Command,
    [Parameter(Mandatory, ParameterSetName='PrepareDiffs')][string[]]$DiffId,
    [Parameter(ParameterSetName='PrepareCommand')]
    [Parameter(ParameterSetName='PrepareDiffs')][ValidateRange(1, 2147483647)][int]$MaxRequestBytes,
    [Parameter(Mandatory, ParameterSetName='Validate')][string]$ResponsePath,
    [Parameter(ParameterSetName='PrepareCommand')]
    [Parameter(ParameterSetName='PrepareDiffs')]
    [Parameter(Mandatory, ParameterSetName='Validate')][string]$RequestPath,
    [Parameter(ParameterSetName='PrepareCommand')]
    [Parameter(ParameterSetName='PrepareDiffs')][switch]$PassThru,
    [Parameter(ParameterSetName='PrepareCommand')][switch]$BlindReview,
    [Parameter(ParameterSetName='PrepareCommand')][ValidateNotNullOrEmpty()][string[]]$ReviewDiffId,
    [Parameter(ParameterSetName='PrepareCommand')][hashtable]$ReplayDecisions
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Generation.psm1') -WarningAction SilentlyContinue
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Json.psm1')
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.DeterministicDiff.psm1')

if ($PSCmdlet.ParameterSetName -eq 'Validate') {
    $request = Get-Content -LiteralPath $RequestPath -Raw -Encoding UTF8 | ConvertFrom-AdbJson
    $requestId = $request.requestId
    $request.Remove('requestId')
    $expectedId = Get-AdbGenerationHash (ConvertTo-AdbCompactJson $request)
    if ($requestId -cne $expectedId -or $request.schemaVersion -ne 1) { throw 'Classifier request changed or has an unsupported schema.' }
    $responseText = Get-Content -LiteralPath $ResponsePath -Raw -Encoding UTF8
    Assert-AdbClassifierSchema -RequestPath $RequestPath -ResponsePath $ResponsePath -Schema $request.responseSchema
    $response = ConvertFrom-AdbJson $responseText
    if ($response.requestId -cne $requestId) { throw 'Response request ID does not match.' }

    $submittedDiffs = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $remaining = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($diff in $request.diffs) {
        $submittedDiffs.Add($diff.diffId, $diff)
        if (!$diff.Contains('reviewedClassification') -and !$diff.contextOnly) { $remaining.Add($diff.diffId, $diff) }
    }
    foreach ($decision in $response.classifications) {
        $diff = $null
        if (-not $remaining.TryGetValue($decision.diffId, [ref]$diff)) { throw "Unknown or duplicate diff ID: $($decision.diffId)" }
        [void]$remaining.Remove($decision.diffId)
        if ($request.role -ceq 'reviewer' -and $decision.reviewBasis -ceq 'VERIFIED_SOURCE' -and
            !$diff.verifiedExplanation -and !@($diff.comparisons.observations | Where-Object verifiedExplanation).Count) {
            throw "Reviewer claimed verified source evidence that was not supplied: $($decision.diffId)"
        }
        if ($decision.Contains('evidenceLines')) {
            $lines = $diff.hunks -split '\r?\n'
            foreach ($line in $decision.evidenceLines) {
                if ([array]::IndexOf($lines, $line) -lt 0) { throw "Evidence line is not present in diff $($decision.diffId)." }
            }
        }
    }
    if ($remaining.Count) { throw "Response omitted $($remaining.Count) diff IDs." }

    $candidateKeys = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $candidates = @(foreach ($candidate in $response.subcommandsWithHelp) {
        if ($candidate.name -ieq 'help') { throw 'The help action cannot be a subcommand help candidate.' }
        $diff = $null
        if (!$submittedDiffs.TryGetValue($candidate.diffId, [ref]$diff)) {
            throw "Unknown subcommand evidence diff: $($candidate.diffId)."
        }
        if ($candidate.name -cnotin $candidate.helpArguments) {
            throw "Help arguments must include the subcommand name: $($candidate.name)."
        }
        $lines = $diff.hunks -split '\r?\n'
        if ($candidate.evidenceLine -cnotin $lines) {
            throw "Subcommand evidence line is not present in diff $($candidate.diffId)."
        }
        $side = $candidate.evidenceLine[0]
        $evidenceApis = switch ($side) {
            '+' { $diff.comparisons.toApi }
            '-' { $diff.comparisons.fromApi }
            ' ' { $diff.comparisons.fromApi; $diff.comparisons.toApi }
        }
        if ($candidate.apiLevel -cnotin $evidenceApis) {
            throw "Subcommand evidence in diff $($candidate.diffId) does not support API $($candidate.apiLevel)."
        }
        $key = (@($diff.command, $diff.access, $candidate.apiLevel, $candidate.name) + $candidate.helpArguments) -join [char]0
        if (!$candidateKeys.Add($key)) { throw "Duplicate subcommand help candidate: $($candidate.name) at API $($candidate.apiLevel)." }
        [pscustomobject]@{
            parentCommand = $diff.command; access = $diff.access; apiLevel = $candidate.apiLevel
            name = $candidate.name; helpArguments = $candidate.helpArguments
            diffId = $candidate.diffId; evidenceLine = $candidate.evidenceLine
        }
    })
    [pscustomobject]@{
        requestId = $response.requestId
        validated = $response.classifications.Count
        needsReview = @($response.classifications | Where-Object { $_.needsReview }).Count
        subcommandsWithHelp = $candidates
    }
    return
}

if (!$RequestPath -and !$PassThru) { throw 'Specify RequestPath or PassThru when preparing a classifier request.' }
$bundle = Get-Content -LiteralPath $DiffBundle -Raw -Encoding UTF8 | ConvertFrom-Json
if ($bundle.schemaVersion -ne 2) { throw 'Expected a schema-2 diff bundle.' }
$fullHistory = $PSCmdlet.ParameterSetName -eq 'PrepareCommand'
if (!$PSBoundParameters.ContainsKey('MaxRequestBytes')) {
    $MaxRequestBytes = if ($fullHistory) { 262144 } else { 48000 }
}
if ($fullHistory) {
    $DiffId = @($bundle.diffs | Where-Object { $_.command -ceq $Command } | Sort-Object @{
        Expression = {
            $api = $_.comparisons[0].fromApi
            if (!$api.Contains('.')) { $api += '.0' }
            [version]$api
        }
    }, access | ForEach-Object id)
}
$reviewTargets = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach ($id in $ReviewDiffId) {
    if ($id -cnotin $DiffId -or !$reviewTargets.Add($id)) {
        throw "Unknown or repeated reviewer diff ID for '${Command}': $id"
    }
}
$diffsById = @{}
foreach ($diff in $bundle.diffs) { $diffsById.Add($diff.id, $diff) }
$observationsById = @{}
foreach ($group in $bundle.reviewObservations) { $observationsById.Add($group.id, $group) }
$known = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../references/AdbHelpReviewEvidence.json') -Raw -Encoding UTF8 | ConvertFrom-AdbJson
if ($known.schemaVersion -ne 1) { throw 'Unsupported review evidence schema.' }
$responseSchema = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../schemas/AdbHelpClassifierResponse.schema.json') -Raw -Encoding UTF8 | ConvertFrom-AdbJson
$labels = $responseSchema.properties.classifications.items.properties.label.enum

$selected = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$reviewed = [Collections.Generic.List[object]]::new()
$diffs = @(foreach ($id in $DiffId) {
    if ($id -cnotmatch '^[a-f0-9]{64}$' -or -not $diffsById.ContainsKey($id) -or -not $selected.Add($id)) {
        throw "Unknown or repeated requested diff ID: $id"
    }
    $diff = $diffsById[$id]
    $reviewedDecision = $null
    $decision = $null
    if (!$reviewTargets.Count -and !$BlindReview) {
        if ($known.reviewedClassifications) { $decision = $known.reviewedClassifications[$id] }
        if (!$decision) {
            $decision = Get-AdbHelpDeterministicDecision -Hunks $diff.hunks
            if ($decision) { $decision.source = 'deterministic' }
        }
        if (!$decision -and $ReplayDecisions) { $decision = $ReplayDecisions[$id] }
    }
    if ($decision) {
        if ($decision.label -isnot [string] -or $decision.label -cnotin $labels -or
            $decision.evidence -isnot [string] -or [string]::IsNullOrWhiteSpace($decision.evidence)) {
            throw "Invalid reviewed classification for diff $id."
        }
        $review = [ordered]@{ diffId=$id; command=$diff.command; label=$decision.label; evidence=$decision.evidence }
        if ($decision.source -cin 'deterministic','replay') { $review.source = $decision.source }
        $reviewed.Add([pscustomobject]$review)
        if (!$fullHistory) { continue }
        $reviewedDecision = $decision
    }
    $comparisons = @(foreach ($pair in $diff.comparisons) {
        $observations = @(foreach ($groupId in $pair.observationIds) {
            $group = $observationsById[$groupId]
            if (-not $group) { throw "Unknown observation group: $groupId" }
            foreach ($item in $group.affected) {
                if ($item.command -cne $diff.command -or $item.access -cne $diff.access -or
                    $item.apiLevel -cnotin @($pair.fromApi, $pair.toApi)) { continue }
                $details = [ordered]@{ kind=$group.kind; apiLevel=$item.apiLevel; excerpt=$item.excerpt }
                if ($item.invocation) {
                    $details.invocation = $item.invocation
                    $details.clientExitCode = $item.clientExitCode
                }
                if ($item.explanation) { $details.verifiedExplanation = $item.explanation }
                $details
            }
        })
        [ordered]@{ fromApi=$pair.fromApi; toApi=$pair.toApi; observations=$observations }
    })
    $case = [ordered]@{
        diffId=$id; command=$diff.command; access=$diff.access; comparisons=$comparisons
        apiHeader = Format-AdbHelpDiffApiHeader $comparisons
        hunks=$diff.hunks
    }
    if ($reviewTargets.Count -and !$reviewTargets.Contains($id)) { $case.contextOnly = $true }
    if ($reviewedDecision) { $case.reviewedClassification = $reviewedDecision }
    if (!$BlindReview -and $known.diffExplanations -and $known.diffExplanations.Contains($id)) {
        $case.verifiedExplanation = $known.diffExplanations[$id]
    }
    $case
})
$decisionsRequested = if ($reviewTargets.Count) { $reviewTargets.Count } elseif ($fullHistory) { $diffs.Count - $reviewed.Count } else { $diffs.Count }
$receipt = [ordered]@{
    requestId=$null; diffs=$decisionsRequested; historyDiffs=$diffs.Count; bytes=0; requestPath=$null
    reviewedClassifications=$reviewed.ToArray()
}
if ($diffs.Count -eq 0) {
    [pscustomobject]$receipt
    return
}
$payload = [ordered]@{
    schemaVersion = 1
    instructions = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '../docs/AdbHelpClassifierPrompt.md'))
    responseSchema = $responseSchema
    diffs = $diffs
}
if ($reviewTargets.Count) {
    $payload.role = 'reviewer'
    $payload.instructions += "`n" + [IO.File]::ReadAllText((Join-Path $PSScriptRoot '../docs/AdbHelpReviewerPrompt.md'))
    $classifications = $responseSchema.properties.classifications
    $classifications.minItems = $decisionsRequested
    $classifications.maxItems = $decisionsRequested
    $item = $classifications.items
    $item.required += 'reviewBasis'
    $item.properties.reviewBasis = [ordered]@{ enum = @('DIFF', 'VERIFIED_SOURCE', 'MISSING_EVIDENCE') }
    $item.then.properties.reviewBasis = [ordered]@{ const = 'MISSING_EVIDENCE' }
    $item.else.properties.reviewBasis = [ordered]@{ enum = @('DIFF', 'VERIFIED_SOURCE') }
    $responseSchema.properties.subcommandsWithHelp.maxItems = 0
}
$id = Get-AdbGenerationHash (ConvertTo-AdbCompactJson $payload)
$request = [ordered]@{requestId=$id} + $payload
$json = ConvertTo-AdbCompactJson $request
$size = [Text.Encoding]::UTF8.GetByteCount($json)
if ($size -gt $MaxRequestBytes) {
    if ($fullHistory) { throw "Full history for '$Command' is $size bytes. Increase MaxRequestBytes to send it intact." }
    throw "Request is $size bytes. Select fewer diffs or increase MaxRequestBytes."
}
$receipt.requestId = $id
$receipt.bytes = $size
if ($RequestPath) {
    $outPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($RequestPath)
    Write-AdbGenerationText $outPath $json
    $receipt.requestPath = $outPath
}
if ($PassThru) { $receipt.requestJson = $json }
[pscustomobject]$receipt
