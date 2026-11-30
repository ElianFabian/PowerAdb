#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$PreviewDirectory,
    [Parameter(Mandatory)][string[]]$Command,
    [string[]]$ReplayDirectory = @(),
    [ValidatePattern('^[a-f0-9]{64}$')][string[]]$ReviewPendingDiffId = @(),
    [Parameter(Mandatory)][string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Generation.psm1') -WarningAction SilentlyContinue
$jsonModulePath = Join-Path $PSScriptRoot 'AdbHelp.Json.psm1'
Import-Module $jsonModulePath
$sharedReplayPath = Join-Path $PSScriptRoot 'AdbHelp.SharedReplay.psm1'
Import-Module $sharedReplayPath

function Read-PilotJson([string]$Path) {
    Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-AdbJson
}

function ConvertTo-PilotApi([string]$Api) {
    if ($Api -cnotmatch '^(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*))?$') {
        throw "Invalid API level: $Api"
    }
    if (!$Api.Contains('.')) { $Api += '.0' }
    [version]$Api
}

function Test-AdjacentApi([string]$Before, [string]$After) {
    $beforeVersion = ConvertTo-PilotApi $Before
    $afterVersion = ConvertTo-PilotApi $After
    if ($nextApi[$beforeVersion] -ne $afterVersion) { return $false }
    # API 20 is outside the shell help coverage target.
    if ($beforeVersion -eq [version]'19.0' -and $afterVersion -eq [version]'21.0') { return $true }
    ($afterVersion.Major -eq $beforeVersion.Major -and $afterVersion.Minor -eq ($beforeVersion.Minor + 1)) -or
        ($afterVersion.Major -eq ($beforeVersion.Major + 1) -and $afterVersion.Minor -eq 0)
}

function Assert-PilotReplayDiff($Submitted, $Original) {
    if (!(Test-AdbReplayDiffMatch $Submitted $Original)) {
        throw "Replay does not match the verified preview diff: $($Submitted.diffId)"
    }
}

$indexPath = Join-Path $PreviewDirectory 'index.json'
$diffPath = Join-Path $PreviewDirectory 'diffs.json'
$validator = Join-Path $PSScriptRoot 'Invoke-AdbHelpClassifier.ps1'
$categoryModulePath = Join-Path $PSScriptRoot 'AdbHelp.Categories.psm1'
Import-Module $categoryModulePath
$categories = Read-AdbHelpCategories
$evidencePath = Join-Path $PSScriptRoot '../references/AdbHelpReviewEvidence.json'
$schemaPath = Join-Path $PSScriptRoot '../schemas/AdbHelpClassifierResponse.schema.json'
$modulePath = Join-Path $PSScriptRoot 'AdbHelp.Generation.psm1'
$externalEvidencePath = Join-Path $PSScriptRoot '../references/AdbHelpExternalEvidence.json'
$commandSourcesPath = Join-Path $PSScriptRoot '../references/AdbCommandSources.json'
$externalModulePath = Join-Path $PSScriptRoot 'AdbHelp.ExternalEvidence.psm1'
Import-Module $externalModulePath
$deterministicModulePath = Join-Path $PSScriptRoot 'AdbHelp.DeterministicDiff.psm1'
Import-Module $deterministicModulePath
$externalEvidence = Read-AdbHelpExternalEvidence -Path $externalEvidencePath
$commandSources = Read-AdbCommandSources -Path $commandSourcesPath
$index = Read-PilotJson $indexPath
$bundle = Read-PilotJson $diffPath
$review = Read-PilotJson $evidencePath
if ($index.schemaVersion -ne 1 -or $bundle.schemaVersion -ne 2 -or $review.schemaVersion -ne 1) {
    throw 'Unsupported preview or review schema.'
}
# Supported minor levels still separate adjacent major levels when a preview omits them.
$supportedMinorApis = @('36.1', '37.1')
$knownApis = @((@($index.observations.apiLevel) + $supportedMinorApis) |
    Sort-Object -Unique | ForEach-Object { ConvertTo-PilotApi $_ } | Sort-Object -Unique)
$nextApi = @{}
for ($position = 0; $position -lt ($knownApis.Count - 1); $position++) {
    $nextApi[$knownApis[$position]] = $knownApis[$position + 1]
}

$rows = @($index.observations | Where-Object { $_.command -cin $Command })
foreach ($name in $Command) {
    if (!$name.StartsWith('shell ', [StringComparison]::Ordinal) -or $name -cnotin $rows.command) {
        throw "Expected a shell command from the verified preview: $name"
    }
    [void](ConvertTo-AdbHelpPathName $name)
}
$textByHash = @{}
$helpStates = 'VALID', 'VALID_WITH_DIAGNOSTICS'
$emptyStates = 'VALID_NO_HELP', 'REGISTERED_NO_OUTPUT', 'MISSING_IMPLEMENTATION', 'NOT_FOUND', 'LISTED_NOT_FOUND'
$states = $helpStates + $emptyStates + @('EXECUTION_FAILED', 'UNRESOLVED', 'SKIPPED')
$shellCases = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$assistedCases = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach ($row in $rows) {
    $hasHelp = $row.status -cin $helpStates
    $requiresDocument = $hasHelp -or $row.status -cin $emptyStates
    if ($row.access -cnotin 'shell', 'root' -or $row.status -cnotin $states -or
        ($null -ne $row.hasHelp -and $row.hasHelp -isnot [bool]) -or
        $hasHelp -ne [bool]$row.hasHelp -or $requiresDocument -ne [bool]$row.document) {
        throw "Invalid observation context for $($row.command) at API $($row.apiLevel)."
    }
    if ($requiresDocument) {
        $nativeText = [IO.File]::ReadAllText($row.document)
        if ((Get-AdbGenerationHash $nativeText) -cne $row.documentHash -or
            ($nativeText.Length -gt 0) -ne [bool]$row.hasHelp) {
            throw "Invalid verified document: $($row.document)"
        }
        $textByHash[$row.documentHash] = $nativeText
    }
    $caseKey = Get-AdbHelpExternalEvidenceKey $row.command $row.apiLevel
    $sourceReference = Get-AdbCommandSourceReference $row.command $row.apiLevel $commandSources
    if ($sourceReference.implementationSources) {
        $row['implementationSources'] = $sourceReference.implementationSources
    }
    if ($row.access -ceq 'shell') {
        [void]$shellCases.Add($caseKey)
        $evidence = $externalEvidence[$caseKey]
        if ($evidence) {
            [void]$assistedCases.Add($caseKey)
            $row.externalEvidence = $evidence
        }
    }
}

$shared = Get-AdbSharedReplay -Diffs $bundle.diffs -Command $Command
$replays = @(foreach ($directory in (@($ReplayDirectory) + @($shared.directories))) {
    $requestPath = Join-Path $directory 'request.json'
    $responsePath = Join-Path $directory 'response.json'
    if ((Read-PilotJson $requestPath).role -ceq 'reviewer') {
        throw 'Independent review replies require an explicit decision in AdbHelpReviewEvidence.json before publication.'
    }
    $hashes = @(Get-FileHash -LiteralPath @($requestPath, $responsePath) | ForEach-Object Hash)
    [pscustomobject]@{ request = $requestPath; response = $responsePath; key = $hashes -join ':' }
})
$replays = @($replays | Sort-Object key -CaseSensitive -Unique)
$inputFiles = @($PSCommandPath, $validator, $modulePath, $jsonModulePath, $sharedReplayPath, (Join-Path $PSScriptRoot 'Test-AdbClassifierSchema.py'),
    $indexPath, $diffPath, $evidencePath, $schemaPath, $externalEvidencePath, $commandSourcesPath, $externalModulePath, $deterministicModulePath, $categoryModulePath)
$inputHashes = @(Get-FileHash -LiteralPath $inputFiles | ForEach-Object Hash)
$inputHashes += @($replays.key)
if ($ReviewPendingDiffId.Count) {
    $inputHashes += Get-AdbGenerationHash ((@($ReviewPendingDiffId | Sort-Object -CaseSensitive -Unique)) -join [char]0)
}
$cacheKey = Get-AdbGenerationHash (ConvertTo-AdbCompactJson -Depth 5 -InputObject @(
    $inputHashes
    @($Command | Sort-Object -CaseSensitive -Unique)
))
$runDirectory = Join-Path $OutputDirectory $cacheKey
$manifestPath = Join-Path $runDirectory 'manifest.json'
$receiptPath = Join-Path $runDirectory 'completed.json'
if ((Test-Path -LiteralPath $manifestPath -PathType Leaf) -and (Test-Path -LiteralPath $receiptPath -PathType Leaf)) {
    $receipt = Read-PilotJson $receiptPath
    if ($receipt.cacheKey -ceq $cacheKey -and $receipt.manifestHash -ceq (Get-FileHash -LiteralPath $manifestPath).Hash) {
        $manifest = Read-PilotJson $manifestPath
        $publishedFiles = @($manifest.groups) + @($manifest.commandLists | Where-Object { $_ })
        foreach ($item in $publishedFiles) {
            $name = (ConvertTo-AdbHelpPathName $item.command).Split(' ')[1]
            $family = "shell $name"
            $category = Get-AdbHelpCategory $family $categories
            $folder = ConvertTo-AdbHelpCatalogFolder $name
            if (!$item.path.StartsWith("commands/$category/$folder/", [StringComparison]::Ordinal)) {
                $commandsDirectory = Join-Path $runDirectory 'commands'
                throw "The command lists change the category for $family. Run Move-AdbHelpCommandCategories.ps1 on '$commandsDirectory'."
            }
        }
        $valid = $true
        foreach ($item in $publishedFiles) {
            $path = Join-Path $runDirectory $item.path
            if (!(Test-Path -LiteralPath $path -PathType Leaf) -or
                (Get-FileHash -LiteralPath $path).Hash -ine $item.documentHash) {
                $valid = $false
                break
            }
        }
        if ($valid) {
            [pscustomobject]@{ cacheHit = $true; manifest = $manifestPath; groups = $manifest.groups.Count; pending = $manifest.pending.Count }
            return
        }
    }
}

$labels = (Read-PilotJson $schemaPath).properties.classifications.items.properties.label.enum
$selectedDiffs = @{}
foreach ($diff in $bundle.diffs) {
    if ($diff.command -cin $Command) { $selectedDiffs.Add($diff.id, $diff) }
}
$decisions = @{}
foreach ($id in $selectedDiffs.Keys) {
    $accepted = $review.reviewedClassifications[$id]
    $source = 'reviewed'
    if (!$accepted) {
        $accepted = Get-AdbHelpDeterministicDecision -Hunks $selectedDiffs[$id].hunks
        $source = 'deterministic'
    }
    if (!$accepted) { continue }
    if ($accepted.label -isnot [string] -or $accepted.label -cnotin $labels -or
        $accepted.evidence -isnot [string] -or [string]::IsNullOrWhiteSpace($accepted.evidence)) {
        throw "Invalid reviewed label or evidence for $id."
    }
    $decisions[$id] = [ordered]@{ diffId = $id; label = $accepted.label; source = $source; evidence = $accepted.evidence }
}
$subcommandsWithHelp = [Collections.Generic.List[object]]::new()
$candidateKeys = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$replayConflicts = @{}
foreach ($replay in $replays) {
    $validation = & $validator -RequestPath $replay.request -ResponsePath $replay.response
    $request = Read-PilotJson $replay.request
    $response = Read-PilotJson $replay.response
    foreach ($decision in $response.classifications) {
        $id = $decision.diffId
        if (!$selectedDiffs.ContainsKey($id) -or $decisions[$id].source -cin @('reviewed', 'deterministic')) { continue }
        $submitted = $request.diffs | Where-Object { $_.diffId -ceq $id }
        Assert-PilotReplayDiff $submitted $selectedDiffs[$id]
        if (!$decision.needsReview -and $decision.label -cnotin $labels) { throw "Unsupported replay label for $id." }
        $incoming = [ordered]@{
            diffId = $id; label = $decision.label; source = 'replay'; requestId = $request.requestId
            evidence = $decision.evidence; evidenceLines = $decision.evidenceLines
        }
        if (!$decisions.ContainsKey($id)) {
            $decisions[$id] = $incoming
        } elseif ($decisions[$id].label -cne $incoming.label) {
            if (!$replayConflicts.ContainsKey($id)) { $replayConflicts[$id] = @($decisions[$id]) }
            if ($incoming.label -cnotin @($replayConflicts[$id] | ForEach-Object { $_.label })) {
                $replayConflicts[$id] += $incoming
            }
        }
    }
    foreach ($candidate in $validation.subcommandsWithHelp) {
        $id = $candidate.diffId
        if (!$selectedDiffs.ContainsKey($id)) { continue }
        $submitted = $request.diffs | Where-Object { $_.diffId -ceq $id }
        Assert-PilotReplayDiff $submitted $selectedDiffs[$id]
        $key = (@($candidate.parentCommand, $candidate.access, $candidate.apiLevel, $candidate.name) + $candidate.helpArguments) -join [char]0
        if ($candidateKeys.Add($key)) { $subcommandsWithHelp.Add($candidate) }
    }
}

$groups = [Collections.Generic.List[object]]::new()
$pending = [Collections.Generic.List[object]]::new()
foreach ($series in $rows | Group-Object -CaseSensitive { @($_.command, $_.access) -join ':' }) {
    $previous = $null
    $group = $null
    $slots = $series.Group | Group-Object { ConvertTo-PilotApi $_.apiLevel } | Sort-Object { [version]$_.Name }
    foreach ($slot in $slots) {
        if ($slot.Count -ne 1) {
            $pending.Add([ordered]@{ reason = 'MULTIPLE_BUILDS'; observations = @($slot.Group) })
            $previous = $null
            $group = $null
            continue
        }
        $row = $slot.Group[0]
        $decision = $null
        $merge = $false
        if ($previous -and $row.hasHelp -and $previous.hasHelp) {
            $merge = $row.documentHash -ceq $previous.documentHash
            if (!$merge) {
                $id = Get-AdbGenerationHash (@($row.command, $row.access, $previous.documentHash, $row.documentHash) -join [char]0)
                $diff = $selectedDiffs[$id]
                if (!$diff -or !($diff.comparisons | Where-Object { $_.fromApi -ceq $previous.apiLevel -and $_.toApi -ceq $row.apiLevel })) {
                    throw "Preview is missing the comparison for $($row.command) at API $($row.apiLevel)."
                }
                $decision = $decisions[$id]
                $reviewPending = $id -cin $ReviewPendingDiffId -and $decision.source -cnotin @('reviewed', 'deterministic')
                if ($reviewPending) { $decision = $null }
                if ($replayConflicts.ContainsKey($id)) { $decision = $null }
                $merge = $decision.label -clike 'SAME-*'
                if (!$decision.label) {
                    $reason = if ($reviewPending) { 'INDEPENDENT_REVIEW' } elseif ($replayConflicts.ContainsKey($id)) { 'REPLAY_CONFLICT' } elseif ($decision) { 'MODEL_REVIEW' } else { 'NO_RECORDED_DECISION' }
                    $item = [ordered]@{
                        reason = $reason; command = $row.command; access = $row.access
                        fromApi = $previous.apiLevel; toApi = $row.apiLevel; diffId = $id
                    }
                    if ($reason -ceq 'REPLAY_CONFLICT') { $item.decisions = $replayConflicts[$id] }
                    $pending.Add($item)
                }
            }
        }
        if (!$row.hasHelp -and $row.status -cne 'VALID_NO_HELP') {
            $group = $null
            $previous = $row
            continue
        }
        if ($group -and !$row.hasHelp -and $previous.status -ceq 'VALID_NO_HELP') { $merge = $true }
        if (!$group -or !$merge -or !(Test-AdjacentApi $previous.apiLevel $row.apiLevel)) {
            $group = [ordered]@{
                command = $row.command; access = $row.access; hasHelp = $row.hasHelp
                observations = [Collections.Generic.List[object]]::new()
                comparisons = [Collections.Generic.List[object]]::new()
                documentHash = $null; path = $null
            }
            $groups.Add($group)
        }
        $group.observations.Add($row)
        if ($decision.label) {
            $group.comparisons.Add([ordered]@{ fromApi = $previous.apiLevel; toApi = $row.apiLevel; decision = $decision })
        }
        $group.documentHash = $row.documentHash
        $previous = $row
    }
}

$paths = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($group in $groups) {
    $pathName = (ConvertTo-AdbHelpPathName $group.command).Substring('shell '.Length)
    $parts = $pathName.Split(' ')
    $family = "shell $($parts[0])"
    $category = Get-AdbHelpCategory $family $categories
    $directory = "commands/$category/$(ConvertTo-AdbHelpCatalogFolder $parts[0])"
    foreach ($child in ($parts | Select-Object -Skip 1)) {
        $folder = ConvertTo-AdbHelpCatalogFolder $child
        $directory += "/subcommands/$folder"
    }
    $apis = @($group.observations.apiLevel)
    $range = if ($apis.Count -gt 1) { "$($apis[0])-$($apis[-1])" } else { $apis[0] }
    $access = if ($group.access -ceq 'root') { 'root/' } else { '' }
    $suffix = if ($group.hasHelp) { '' } else { '!' }
    $group.path = "$directory/$access$pathName $range$suffix.txt"
    if (!$paths.Add($group.path)) { throw "Output path collision: $($group.path)" }
}

$listGroups = [Collections.Generic.List[object]]::new()
if ('shell cmd' -cin $Command) {
    $currentList = $null
    $slots = $index.commandLists | Group-Object { ConvertTo-PilotApi $_.apiLevel } | Sort-Object { [version]$_.Name }
    foreach ($slot in $slots) {
        $listObservations = @(foreach ($row in $slot.Group) {
            $json = [IO.File]::ReadAllText($row.capturePath)
            if ((Get-AdbGenerationHash $json) -cne $row.captureHash) {
                throw "Invalid cmd list capture: $($row.capturePath)"
            }
            $attempt = $json | ConvertFrom-AdbJson
            $text = $attempt.capture.output -replace '\r+\n|\r', "`n"
            $hash = Get-AdbGenerationHash $text
            $textByHash[$hash] = $text
            $row['documentHash'] = $hash
            $row
        })
        $hashes = @($listObservations.documentHash | Select-Object -Unique)
        $api = $listObservations[0].apiLevel
        if ($hashes.Count -ne 1) {
            Write-Warning "Conflicting cmd -l captures for API $api. Omitted this API from the published lists."
            $currentList = $null
            continue
        }
        if (!$currentList -or $currentList.documentHash -cne $hashes[0] -or
            !(Test-AdjacentApi $currentList.apiLevels[-1] $api)) {
            $currentList = [ordered]@{command='shell cmd'; apiLevels=@(); observations=@(); documentHash=$hashes[0]}
            $listGroups.Add($currentList)
        }
        $currentList.apiLevels += $api
        $currentList.observations += $listObservations
    }
    $category = Get-AdbHelpCategory 'shell cmd' $categories
    foreach ($list in $listGroups) {
        $range = if ($list.apiLevels.Count -gt 1) { "$($list.apiLevels[0])-$($list.apiLevels[-1])" } else { $list.apiLevels[0] }
        $list.path = "commands/$category/cmd/!cmd $range.txt"
        if (!$paths.Add($list.path)) { throw "Output path collision: $($list.path)" }
    }
}
foreach ($group in $groups) {
    Write-AdbGenerationText -Path (Join-Path $runDirectory $group.path) -Text $textByHash[$group.documentHash]
}
foreach ($list in $listGroups) {
    Write-AdbGenerationText -Path (Join-Path $runDirectory $list.path) -Text $textByHash[$list.documentHash]
}
Write-AdbGenerationJson $manifestPath ([ordered]@{
    schemaVersion = 1; cacheKey = $cacheKey; observations = $rows
    metrics = [ordered]@{ shellCommandApiCases = $shellCases.Count; externalEvidenceCases = $assistedCases.Count }
    groups = $groups.ToArray(); pending = $pending.ToArray()
    commandLists = $listGroups.ToArray()
    subcommandsWithHelp = $subcommandsWithHelp.ToArray()
})
Write-AdbGenerationJson $receiptPath ([ordered]@{ cacheKey = $cacheKey; manifestHash = (Get-FileHash -LiteralPath $manifestPath).Hash })
[pscustomobject]@{ cacheHit = $false; manifest = $manifestPath; groups = $groups.Count; pending = $pending.Count }
