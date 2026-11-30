# ADB help automation for PowerAdb

Updated November 25, 2026.

**Generation** collects and normalizes native command help for each Android API. **Processing** verifies saved captures, compares differences, and writes reference pages grouped by API range. The common Android, `cmd`, and `svc` collections have processed snapshots. Coverage of the wider shell inventory is still in progress.

Browse [common Android commands](commands/android/common/), [specialized Android commands](commands/android/specialized/), and [other shell commands](commands/other/). The [publication summary](docs/PROCESSING_DESIGN.md#consolidated-reference) lists the source snapshots and their coverage.

Catalog folders, help filenames, and the `commands` map in per-API metadata use short names. For example, `adb shell dumpsys usb -h` is documented under [`dumpsys/subcommands/usb`](commands/android/common/dumpsys/subcommands/usb/) and keyed as `dumpsys usb`. Capture records store the actual ADB arguments. Processing identities use forms such as `shell dumpsys usb`, and top-level generation filters accept both `cmd` and `shell cmd`.

When AOSP provides useful command documentation without a help response, keep a `SOURCE_NOTES.md` alongside the command. These notes describe the reviewed code revisions and stay outside the generated help files and coverage counts. [Example for flags_health_check](commands/android/specialized/flags_health_check/SOURCE_NOTES.md)

The `config/` directory holds collection rules, device-data queries, and command categories. The `references/` directory holds verified source links, reviewed evidence, and extracted AOSP data such as the DeviceConfig namespace lists. The `schemas/` directory holds the classifier response contract. The `device-data/` directory holds captured device output and its metadata. The [shared cache](cache/README.md) stores the observations and source links for each API and emulator image.

## Quick start

Run these examples from the root of the PowerAdb repository in Windows PowerShell 5.1 or PowerShell 7. Generation needs Android SDK Platform Tools and Emulator on `PATH`, plus an installed Android Virtual Device (AVD). Processing uses saved captures and needs Git on `PATH` to compare changed help. To try processing on a fresh checkout before installing an emulator, [restore a shared cache profile](cache/README.md#restore-an-image).

When validating or replaying classifier replies on Windows PowerShell 5.1 or PowerShell 7.0–7.3, install Python and make `python` available on `PATH`, then install the JSON Schema validator. PowerShell 7.4 and later use `Test-Json`.

```powershell
python -m pip install 'jsonschema>=4.18,<5'
```

### 1. Collect help from one API

```powershell
$root = 'AdbHelp/.raw-adb-help/quickstart'
$generation = @{
    Root = $root
    ApiLevels = @('35')
    CommandFilter = @('cmd')
    ReadOnly = $true
}
.\AdbHelp\scripts\Export-RawAdbData.ps1 @generation
```

The first command lists the plan without starting an emulator. Change `ApiLevels` to an installed API if the plan is empty. Once the plan shows the expected AVD and commands, run it.

```powershell
.\AdbHelp\scripts\Export-RawAdbData.ps1 @generation -Execute
(Get-Content "$root/metadata/generation-summary.json" -Raw | ConvertFrom-Json).byApi
```

The run saves per-API results and the child-help review queue under `$root/metadata/`. Captures live under `$root/.raw-adb-help/<api>/`. The exporter prints the path to its execution log.

Follow the `cmd` result to the attempt that produced help.

```powershell
$api = $generation.ApiLevels[0]
$entry = (Get-Content "$root/metadata/api-$api.json" -Raw | ConvertFrom-Json).commands.cmd
$entry | Select-Object status, helpSwitch, selectedAttempt, helpChannel, requiresRoot
if ($null -ne $entry.selectedAttempt) {
    $capture = $entry.captures[$entry.selectedAttempt]
    Get-Content -LiteralPath "$root/.raw-adb-help/$api/$($capture.path)" -Raw | ConvertFrom-Json |
        Select-Object arguments, capture, assessment
}
```

An empty string in `helpSwitch` means the bare invocation produced help. The capture record shows the actual arguments and original response. If help required root, its switch and capture are in `rootHelp`. The `cmd -l` attempt supplies the service inventory.

To see child-help observations awaiting review after generation, read the local queue.

```powershell
(Get-Content "$root/metadata/subcommand-review.json" -Raw | ConvertFrom-Json).pending |
    Select-Object command, apiLevel, name, evidence
```

### 2. Process the saved help

```powershell
$result = .\AdbHelp\scripts\Invoke-AdbHelpProcessing.ps1 -SourceRoot $root -PreviewDirectory "$root/preview" -OutputDirectory "$root/processed"
$manifest = Get-Content -LiteralPath $result.manifest -Raw | ConvertFrom-Json
$manifest.groups | Select-Object command, path
$manifest.pending
Join-Path (Split-Path -Parent $result.manifest) 'commands'
```

The processor reads the saved captures offline and writes a snapshot directory next to its manifest. The single-API example has no transitions to classify. For a multi-API run, inspect `$manifest.pending` and follow the [classifier setup](#luna-classifier-setup) if any comparisons need a decision.

The `cmd` help appears in the snapshot under `commands/android/common/cmd/`. The `!cmd <api>.txt` file holds the service list.

### Publish the system command lists

The top of [`commands/`](commands/) contains `!bin <api-range>.txt` and `!xbin <api-range>.txt`. Each file lists the command names in the corresponding system directory, one per line. Identical listings share a range across adjacent APIs. A comment marks an absent directory. A zero-byte file represents a directory that exists and has no command entries.

```powershell
$api = '35'
$inventory = 'AdbHelp/.raw-adb-help/system-inventory'
.\AdbHelp\scripts\Export-RawAdbData.ps1 -Root $inventory -InventoryOnly -ApiLevels $api -MaxApi $api -Execute
.\AdbHelp\scripts\Publish-AdbSystemInventory.ps1 -SourceRoot $inventory -OutputDirectory "$inventory/published"
```

Use an existing inventory run as `-SourceRoot` to publish offline. Pass multiple roots to combine their observed APIs. Select one image per API where the directory listings differ. Review the generated list files before moving them into `commands/`. Use an empty output directory for a different set of API ranges.

### Collect and process Toybox applet help

```powershell
$root = 'AdbHelp/.raw-adb-help/toybox'
.\AdbHelp\scripts\Export-RawAdbData.ps1 -Root $root -ApiLevels @() -AllToyboxApplets -ReadOnly -StartNextAvd -Execute
$result = .\AdbHelp\scripts\Invoke-AdbHelpProcessing.ps1 -SourceRoot $root -PreviewDirectory "$root/preview" -OutputDirectory "$root/processed"
(Get-Content -LiteralPath $result.manifest -Raw | ConvertFrom-Json).pending
```

`-ApiLevels @()` selects all supported installed images. The run reads each image's applet list and uses only `toybox --help NAME` for its children. Use `-ApiLevels 35` for a one-image run or `-MaxChildren 5` for a small sample. Pages appear under `commands/other/toybox/subcommands/` in the processing snapshot.

### 3. Update the shared generation cache

```powershell
python .\AdbHelp\scripts\Save-AdbHelpCache.py export --root $root --library .\AdbHelp\cache\generation
```

The exporter verifies the saved metadata and captures and updates the matching API and image. Use [the cache guide](cache/README.md) to restore a shared image or revalidate older observations. The processor can replay compatible validated classifier replies from `cache/classifier/`.

## Project documentation

| Document | Purpose |
| --- | --- |
| [GENERATION_SPEC.md](docs/GENERATION_SPEC.md) | Authoritative generation requirements, heuristics, states, cache, and review queue |
| [PROCESSING_DESIGN.md](docs/PROCESSING_DESIGN.md) | Diff classification, merging, cache, and output requirements |
| [METADATA_POLICY.md](docs/METADATA_POLICY.md) | Actual consumers and scope for retained JSON fields |
| [Shared cache guide](cache/README.md) | Restore generation evidence, revalidate it, and reuse compatible classifier replies |

### Run history

The reports describe the inputs, measured results, and decisions from each run. Use the Quick start for the current workflow.

| Document | Purpose |
| --- | --- |
| [Common Android full run](docs/reviews/COMMON_ANDROID_FULL_REVIEW.md) | All installed APIs, validated processing output, and comparison with the historical reference |
| [Bulk `cmd` service run](docs/reviews/CMD_SERVICE_RUN_REVIEW.md) | Service help across the installed API matrix and live cache verification |
| [Android diagnostics sample](docs/reviews/ANDROID_DIAGNOSTICS_SAMPLE_REVIEW.md) | 15 additional top-level Android shell commands, reviewed captures, and staged help |
| [Saved backlog publication](docs/PROCESSING_DESIGN.md#saved-backlog-publication) | Consolidated shell help, replay coverage, and follow-up child-help candidates |
| [Single-page coverage review](docs/reviews/SINGLE_PAGE_COVERAGE_REVIEW.md) | Coverage gaps, generation fixes, root-only help, and clean-run verification |
| [Other shell command coverage](docs/reviews/OTHER_SHELL_COVERAGE_REVIEW.md) | Per-API inventory, published pages, reusable captures, and remaining gaps for top-level utilities |
| [DOCUMENTATION_AUDIT.md](docs/DOCUMENTATION_AUDIT.md) | Documentation corrections and requirement-to-implementation review |
| [FIFTY_COMMAND_PILOT_REVIEW.md](docs/reviews/FIFTY_COMMAND_PILOT_REVIEW.md) | Historical 150-case expansion, corrections, and measured coverage |
| [LISTED_NOT_FOUND_REVIEW.md](docs/reviews/LISTED_NOT_FOUND_REVIEW.md) | Current listed-but-unavailable distinction, route error classification, and totals |
| [CLASSIFICATION_REVIEW.md](docs/reviews/CLASSIFICATION_REVIEW.md) | Observed classification gaps and proposed generation refinements |
| [FUNCTIONING_NO_HELP_REVIEW.md](docs/reviews/FUNCTIONING_NO_HELP_REVIEW.md) | Implemented ls/ps runtime-evidence policy and its validation stage |
| [REGISTERED_NO_OUTPUT_REVIEW.md](docs/reviews/REGISTERED_NO_OUTPUT_REVIEW.md) | Implemented registered-silent policy and its validation stage |
| [SVC_CMD_PILOT_REVIEW.md](docs/reviews/SVC_CMD_PILOT_REVIEW.md) | Full svc coverage, reproducible cmd sample, and native pilot validation |
| [SAMPLED_DISCOVERY_REVIEW.md](docs/reviews/SAMPLED_DISCOVERY_REVIEW.md) | Earlier sampled-discovery/cache validation and its measured scope |

For earlier development context, see the [initial pilot](docs/reviews/GENERATION_PILOT_REVIEW.md), [expanded pilot](docs/reviews/GENERATION_EXPANDED_PILOT_REVIEW.md), [project handoff](docs/PROJECT_HANDOFF.md), [maintenance notes](docs/PROJECT_KNOWLEDGE.md), and [original workflow guide](docs/Export%20and%20processing%20adb%20help%20guide.md). Pre-audit documents are in the [history directory](docs/history/2026-11-12-before-audit/README.md).

## Files and storage

| Path | Role |
| --- | --- |
| [`scripts/`](scripts/) | PowerShell entry points and shared modules |
| [`config/`](config/) | Probe rules, command lists, and classifier configuration |
| [`docs/`](docs/) | Specifications, workflow guides, and the classifier prompt |
| [`docs/reviews/`](docs/reviews/) | Generation and processing review reports |
| [`tests/`](tests/) | Offline checks and their fixtures |
| [Export-RawAdbData.ps1](scripts/Export-RawAdbData.ps1) | Plans selection; executes only with `-Execute` |
| [Invoke-AdbHelpProcessing.ps1](scripts/Invoke-AdbHelpProcessing.ps1) | Builds processed shell references offline from saved captures and validated replies |
| [Export-AdbIntentSpec.ps1](scripts/Export-AdbIntentSpec.ps1) | Extracts the Intent reference from verified `am` help |
| [Export-AdbDeviceData.ps1](scripts/Export-AdbDeviceData.ps1) | Saves native ADB output from a selected device in its own directory |
| [Move-AdbHelpCommandCategories.ps1](scripts/Move-AdbHelpCommandCategories.ps1) | Relocates processed shell families after edits to `AndroidCommands.json` |
| [AdbHelp.Generation.psm1](scripts/AdbHelp.Generation.psm1) | Native capture, heuristics, normalization, discovery, persistence, and cache checks |
| [AdbGenerationRules.json](config/AdbGenerationRules.json) | Per-command/API help probes, inventories, child templates, patterns, and operational exclusions |
| `metadata/api-<api>.json` | Authoritative per-API command results and child observations; current pilot schema is version 2 |
| `metadata/discovery-api-<api>.json` | Per-invocation decision cache with context and capture hashes |
| `metadata/subcommand-review.json` | Derived index of eligible pending child-help observations under the run root |
| `.raw-adb-help/<api>/` | Native captures, inventories, normalized help; ignored by Git |
| `.raw-adb-help/runs/<run-id>/` | Execution events, summaries, and owned-emulator startup logs; ignored by Git |
| [AdbDeviceDataQueries.json](config/AdbDeviceDataQueries.json) | Read-only device-data queries and their applicable API ranges |
| [Script inventory and lifecycle](docs/METADATA_POLICY.md#script-and-investigation-lifecycle) | Workflow dependencies, reusable diagnostics, and retirement candidates |
| `commands/` | Reference library. The current processor writes snapshots under the chosen output directory |

The exporter defaults to `AdbHelp/.raw-adb-help/default/`. Its metadata is local to the run. [Portable generation cache](cache/README.md) describes the verified results kept in the repository.

## Luna classifier setup

[Invoke-AdbHelpClassifier.ps1](scripts/Invoke-AdbHelpClassifier.ps1) prepares one request per command with its full changed help history. It uses the [versioned prompt](docs/AdbHelpClassifierPrompt.md), [response schema](schemas/AdbHelpClassifierResponse.schema.json), and [evidence registry](references/AdbHelpReviewEvidence.json). Luna returns a decision for each unreviewed transition. Previously reviewed diffs remain available as context.

For a fresh run, set `$generation.ApiLevels` to two or more installed APIs, rerun generation, and process the saved help again. This example prepares a request for the first command with a pending comparison.

```powershell
$pending = $manifest.pending | Select-Object -First 1
if ($pending) {
    $pair = Join-Path $root "command-history/$($pending.diffId)"
    .\AdbHelp\scripts\Invoke-AdbHelpClassifier.ps1 -DiffBundle "$root/preview/diffs.json" -Command $pending.command -RequestPath "$pair/request.json"
}
```

Send the full `request.json` to the classifier and save its JSON reply as `response.json` beside it. Validate that pair before reusing it.

```powershell
.\AdbHelp\scripts\Invoke-AdbHelpClassifier.ps1 -RequestPath "$pair/request.json" -ResponsePath "$pair/response.json"
$result = .\AdbHelp\scripts\Invoke-AdbHelpProcessing.ps1 -PreviewDirectory "$root/preview" -ReplayDirectory $pair -OutputDirectory "$root/processed"
```

A `subcommandsWithHelp` entry identifies a child whose help invocation is documented in the parent help, such as an action with its own `--help` flag. Generation captures the full `cmd -l` inventory and processing publishes it as `!cmd <api-range>.txt` in the `cmd` folder. A service can appear in the list without a help page. [API 35 service list](commands/android/common/cmd/!cmd%2035.txt)

To look for the same kind of evidence in all saved help, including pages shared by several APIs, scan a processed manifest. Pass more manifest paths as an array when the parent and child observations are in separate snapshots.

```powershell
$review = .\AdbHelp\scripts\Find-AdbDocumentedChildHelp.ps1 -ManifestPath $result.manifest -OutputPath "$root/documented-child-help-review.json"
$review.candidates | Where-Object childStatus -eq 'UNOBSERVED' |
    Select-Object command, name, apiLevel, helpArguments, evidence
```

The scan is offline. Each candidate contains the documented argument tokens and the API where the parent advertised them. `childStatus` reports the saved observation for that child on the same API and access level. `UNOBSERVED` means the supplied manifests contain no such observation.

The [FreeLLMAPI pilot](docs/reviews/FREELLMAPI_PILOT_REVIEW.md) tests provider routes against saved diffs and the same response validator.

The [DeepSeek pilot](docs/reviews/DEEPSEEK_PILOT_REVIEW.md) measures Flash and Pro using those saved histories and the same local answer key. The [blind benchmark](docs/reviews/DEEPSEEK_BLIND_BENCHMARK.md) compares both models with and without thinking on 20 additional histories.

## Process saved help with DeepSeek

Use a verified preview from a previous generation run. This example uses the saved bulk service preview and stages the results under the ignored data directory. Run the commands from the repository root.

```powershell
$options = @{
    PreviewDirectory = 'AdbHelp/.raw-adb-help/cmd-services-2026-11-24/preview'
    Command = @('shell cmd notification', 'shell cmd role')
    OutputDirectory = 'AdbHelp/.raw-adb-help/deepseek-stage'
    DeepSeek = $true
    DeepSeekBudgetUsd = 0.03
}

$plan = .\AdbHelp\scripts\Invoke-AdbHelpProcessing.ps1 @options
$plan.histories | Format-Table command, diffs, status
$plan | Select-Object plannedCalls, estimatedAllowanceUsd

# Run after configuring DEEPSEEK_API_KEY in the environment.
$result = .\AdbHelp\scripts\Invoke-AdbHelpProcessing.ps1 @options -ExecuteDeepSeek
$result.deepSeek.histories | Format-Table command, status, sent, problem
$manifest = Get-Content -LiteralPath $result.manifest -Raw -Encoding UTF8 | ConvertFrom-Json
$manifest.pending
```

`-DeepSeek` plans the run. `-ExecuteDeepSeek` sends uncached requests for the selected commands, validates their numbered citations, and passes accepted replies to the normal snapshot writer. The budget is a conservative planning allowance at peak rates. The result reports token usage and estimated cost separately. [DeepSeek prices](https://api-docs.deepseek.com/quick_start/pricing/)

Processing resolves recognized Toybox version banners and blank-only changes locally. Mixed histories still provide the full context to the model. Histories whose changes are all resolved skip the provider call. [Validation results](docs/reviews/DEEPSEEK_BLIND_BENCHMARK.md#deterministic-resolution-before-classification)

Each diff and classifier request includes an `apiHeader` before the Git hunks, for example `API 35 -> API 36.1`. A repeated diff lists each API pair on its own line. The structured `comparisons` field remains the source for citation checks and API range decisions.

The default cache is `AdbHelp/.raw-adb-help/deepseek-cache`. It stores the provider's full request and successful response and the validated replay pair. A changed prompt, command history, model, or model settings produce a different cache entry. Repeating the same command revalidates the saved response and reuses it. A failed attempt stays available for inspection and is skipped on repeat. Use `-DeepSeekThinking` or `-DeepSeekModel deepseek-v4-pro` with an explicit command to try another model configuration. Reuse accepted replay directories with `-ReplayDirectory` when combining separate runs.

### Review a first pass independently

The reviewer uses DeepSeek Pro with low thinking. It receives each full history with the requested diffs marked, and the two decisions are compared locally. By default, the review selects decisions that Flash flagged and diffs from rejected first-pass histories. Use `-ReviewDiffId` to add specific diffs, or `-ReviewAll` for an audit that can measure silent first-pass errors. Use `-BlindReview` on both passes during a blind benchmark.

This example plans a review from the saved prompt 17 pilot. Run it from the repository root. A fresh first-pass receipt can also be saved with `ConvertTo-Json -Depth 20` from `Invoke-AdbHelpDeepSeek.ps1` with `-Thinking -Execute`.

```powershell
$pilot = Join-Path $PWD 'AdbHelp/.raw-adb-help/deepseek-prompt-v17'
$review = @{
    DiffBundle = Join-Path $pilot 'blind-diffs.json'
    FirstPassReport = Join-Path $pilot 'v17-blind-run.json'
    BlindReview = $true
    BudgetUsd = 0.10
    ReportPath = Join-Path $pilot 'independent-review.json'
}
$result = & './AdbHelp/scripts/Invoke-AdbHelpReview.ps1' @review
$result.reviews | Format-Table command, status, promptReviewCandidate
```

Add `-Execute` to send the planned Pro calls within the review budget. The default reviewer cache is `AdbHelp/.raw-adb-help/deepseek-review-cache`. Set a separate budget when auditing with `-ReviewAll`; the estimate is per full-history request.

- `DIFFERENT_ACTION` and `DIFFERENT_SUBTYPE` show the two labels and citations. A disagreement based on the diff is a candidate for checking the classifier prompt against fresh histories.
- `NEEDS_EVIDENCE` includes the specific API behavior to verify. Record confirmed source evidence with its URL in `references/AdbHelpReviewEvidence.json`.
- `PROPOSED_LABEL` supplies a classification where the first pass had none. `PENDING` retains transport or validation failures for another attempt.

Review replies are proposals. To stage a resolved label, record the accepted decision under `reviewedClassifications` by exact diff ID, then run processing with the first-pass replays. The publisher gives the saved review precedence. The review command does not edit the classifier prompt or publish help.

### Add scoped AOSP option evidence

The offline scanner looks for argument comparisons in explicitly scoped Java parsers. Its scope JSON maps command names to API levels. Each API entry declares `file` relative to the scope file, `url` for the corresponding AOSP source, inclusive `lines` for the parser, and an `argumentPattern` matching the argument variable in that parser. Use source from the relevant Android release and select the actual argument-dispatch block. The scanner records line links and source hashes alongside positive matches. Missing files, delegated parsers, and unmatched branches require separate evidence before drawing a conclusion about support.

```powershell
$pilot = Join-Path $PWD 'AdbHelp/.raw-adb-help/aosp-option-pilot'
python './AdbHelp/scripts/Find-AdbAospOptionEvidence.py' --bundle "$pilot/blind.json" --scopes "$pilot/scopes.json" --output "$pilot/enriched.json" --report "$pilot/evidence.json"
python "$pilot/Score-Pilot.py"
```

The enriched bundle preserves each diff and appends verified source observations. Feed it to the normal classifier or to a selected-diff review. A match provides evidence about an argument check at that release. Decisions about behavior and publication use the rest of the diff and any applicable review.

For automatic routing, pass the source map to the review command. The following example uses the saved blind first pass and plans the review locally.

```powershell
$pilot = Join-Path $PWD 'AdbHelp/.raw-adb-help/aosp-option-pilot'
$options = @{
    DiffBundle = Join-Path $pilot 'blind.json'
    FirstPassReport = Join-Path $pilot 'blind-run.json'
    AospScopes = Join-Path $pilot 'scopes.json'
    AospOutputDirectory = Join-Path $pilot 'review-aosp'
    BudgetUsd = 0.55
}
$plan = & './AdbHelp/scripts/Invoke-AdbHelpReview.ps1' @options
$plan.reviews | Format-Table command, status, aospEvidence
$plan.aospUnmatched
```

Positive source matches select a diff even when the first pass supplies a label without requesting review. The output folder holds the enriched diffs and the scanner report. Options without a match in either available parser appear under `aospUnmatched`. They require more evidence before any conclusion about implementation support. Add `-Execute` to send the selected reviews.

Add `-FallbackOnTimeout` to review with Flash when Pro hits its 120-second request timeout and the diff has scoped AOSP evidence. The fallback keeps the full history as context, asks only for those timed-out decisions, and uses a separate cache and `-FallbackBudgetUsd` budget. A recorded timeout can be reused on later runs. Older saved attempts without a timeout marker require an explicit retry decision. The review report retains Pro's failure and identifies any validated Flash proposal.

The review report's `requests` rows show the model, UTF-8 request bytes, number of diffs supplied and requested, HTTP status, elapsed milliseconds, and reported token usage. Elapsed time covers the buffered HTTP request and excludes classifier validation. It combines connection, provider, and transfer time. Cached attempts reuse their recorded timing. Older attempts without recorded timing and planned calls leave it empty.

## Process saved help

This example publishes the saved `svc` run from the repository root. Prepared replies are validated with the setup described above.

```powershell
$root = 'AdbHelp/.raw-adb-help/common-android-full-2026-11-24/svc-coverage'
$replays = @(Get-ChildItem "$root/review" -Directory | Where-Object {
    (Test-Path -LiteralPath (Join-Path $_.FullName 'request.json')) -and
    (Test-Path -LiteralPath (Join-Path $_.FullName 'response.json'))
} | ForEach-Object FullName)
$result = .\AdbHelp\scripts\Invoke-AdbHelpProcessing.ps1 -PreviewDirectory "$root/preview" -ReplayDirectory $replays -OutputDirectory "$root/processed"
Get-Content -LiteralPath $result.manifest -Raw | ConvertFrom-Json | Select-Object -ExpandProperty pending
```

Pass `-SourceRoot` with the generation roots to build or refresh the verified preview at its current capture locations. Omit `-Command` to process all shell identities in the preview. The resulting manifest reports comparisons needing review.

## Export the Intent specification

The Intent reference comes from the delimited specification in verified `shell am` help. The exporter groups identical sections across consecutive observed APIs and writes them to `commands/specs/intent`. Run the following from the repository root in Windows PowerShell 5.1 or PowerShell 7. The exporter runs offline without a model.

```powershell
.\AdbHelp\scripts\Export-AdbIntentSpec.ps1 -PreviewDirectory '.\AdbHelp\.raw-adb-help\common-android-full-2026-11-24\preview'
```

## Export raw device data

Use a clean reference emulator to update the tracked `device-data/` directory. Captures are grouped by command, API, and emulator. For example, `dumpsys/package/37.1/Pixel_10_Pro_API_37.1/dumpsys package.txt` holds the package dump for that image. Build metadata lives in `metadata/<api>/<avd>/metadata.json`. Its capture paths are relative to `device-data/`.

The exporter saves native stdout byte for byte. When a query exits with an error and emits stdout, the exporter saves it in a `.partial.txt` file and records the exit code in metadata. The API and AVD come from the running emulator. Device data stays outside help processing.

```powershell
adb devices -l
$serial = Read-Host 'Enter the emulator serial from the first column'
.\AdbHelp\scripts\Export-AdbDeviceData.ps1 -SerialNumber $serial -Catalog
```

Omit `-Catalog` for personal devices or temporary exports. The exporter uses the same layout under `.raw-adb-help/device-data/`, with the serial number in place of the AVD name.

The exporter saves `adb shell dumpsys package` as `dumpsys package.txt` for each supported API. Run `.\AdbHelp\tests\Test-AdbPackageInfo.ps1` from the repository root to replay those captures offline and verify the parser against each Android version. The full `adb shell dumpsys` capture is also available as a separate query.

`metadata.json` records the API, build fingerprint, capture hashes and failed queries. API 29 and newer save `device_config list`, including successful empty output. API 35 and newer also save `device_config list_namespaces`. On APIs 29–34, metadata embeds the declared namespace reference from the corresponding AOSP release. The reference lists framework constants independently of the keys found on the device. [AOSP reference lists](references/AdbDeviceConfigNamespaces.json)

## Move processed command families

The category lists use names such as `cmd` and `input`. A family in [CommonAndroidCommands.json](config/CommonAndroidCommands.json) goes in `android/common/`. The remaining [Android families](config/AndroidCommands.json) go in `android/specialized/`. Other observed shell commands go in `other/`. After editing either list, pass the published snapshot's `commands` directory to the mover. The command below previews the moves using the previous example's `$result`.

```powershell
$commandsDirectory = Join-Path (Split-Path -Parent $result.manifest) 'commands'
.\AdbHelp\scripts\Move-AdbHelpCommandCategories.ps1 -CommandsDirectory $commandsDirectory
```

After reviewing the plan, apply it.

```powershell
.\AdbHelp\scripts\Move-AdbHelpCommandCategories.ps1 -CommandsDirectory $commandsDirectory -Execute
```

Each move includes the whole family and its subcommands. The script verifies and updates the publication manifest and its completion receipt. You can also pass `AdbHelp/commands` if it contains the categorized reference files. An empty plan means the directories already match the list.

## Preview a generation plan

### Stage an end-to-end batch

The batch command builds the verified preview, plans or runs Flash, runs independent review on available replies, and writes a staging manifest. Review uses AOSP when a parser scope is supplied and enables the timeout fallback. Disagreements, requests for evidence, and unaccepted proposals stay pending. A saved reviewed or deterministic decision takes precedence. `batch.json` counts commands with ready help separately from commands with no help document and lists their observed API counts.

```powershell
$root = Join-Path $PWD 'AdbHelp/.raw-adb-help'
$batch = @{
    SourceRoot = Join-Path $root 'android-diagnostics-15'
    Command = @('shell aapt', 'shell atrace', 'shell bootstat', 'shell dexlist', 'shell idmap2')
    WorkDirectory = Join-Path $root 'batch-validation-diagnostics'
}
$result = & './AdbHelp/scripts/Invoke-AdbHelpBatch.ps1' @batch
$result.commands | Format-Table
Invoke-Item (Split-Path -Parent $result.manifest)
```

`-ExecuteProviders` enables paid calls within `-FlashBudgetUsd`, `-ReviewBudgetUsd`, and `-FallbackBudgetUsd`. An offline run stages from local rules and any matching cached replies. Supply `-AospScopes` for source-driven routing and `-ReplayDirectory` to add saved classifier replies. To collect instead of reusing captures, replace `-SourceRoot` with an explicit `-ApiLevels` list. Add `-ExecuteGeneration` to collect on those emulators in read-only mode. The batch writes to its work directory.

The [first end-to-end batch review](docs/reviews/FIRST_AUTOMATIC_BATCH_REVIEW.md) records the capture results, the AOSP audit, and the staging cache check.
The [thirty-command batch review](docs/reviews/THIRTY_COMMAND_ANDROID_BATCH_REVIEW.md) records the ART log recovery and publication results.

### Plan capture only

From the repository root:

```powershell
.\AdbHelp\scripts\Export-RawAdbData.ps1 -ApiLevels 19,24,35 -CommandFilter input,content,svc,dumpsys
```

This reads local AVD configuration without invoking `adb` or `emulator`. `-Execute` enables device work and `-WhatIf` preserves planning even with that switch. Use `-ReadOnly` to launch owned AVDs in read-only mode for help collection. `-MinApi`/`-MaxApi` intersect the default `-ApiLevels` selection. Set `-ApiLevels @()` explicitly in a PowerShell session to plan all locally available levels in a range. No option automatically selects every name found in `/system/bin` or `/system/xbin`.

For an API newer than the default `-MaxApi 37.1`, set both `-ApiLevels` and `-MaxApi` to the new level. Start with `-InventoryOnly` to record the executable inventory. Select familiar commands for the first help run, then add new commands after checking their probe rules. Compare the new captures with the previous API using the same processor and check the pending classifications before publishing ranges. Update the supported minor API list in `Publish-AdbHelpPilot.ps1` when an omitted intermediate minor release must break a published range.

Add `-StartNextAvd` to overlap the next AVD's boot with the current capture. The exporter uses a second port pair and processes one AVD at a time. If the second port pair is occupied, it retries when the next AVD's turn starts. `Invoke-AdbHelpBatch.ps1` also accepts this switch when collecting captures. [AVD boot benchmark](docs/reviews/AVD_BOOT_BENCHMARK.md)

```powershell
.\AdbHelp\scripts\Export-RawAdbData.ps1 -ApiLevels 19,28 -CommandFilter input,content -ReadOnly -StartNextAvd -Execute
```

Children are unselected by default. An explicit `-ChildFilter 'shell svc power'` still requires a prepared child-help template and an eligible observation. The pending review queue never executes itself.

Use `-AllCmdServices` to collect help for the services listed by `cmd -l` on each selected API. Bulk mode queries `cmd <service> help` and uses the full registered service name, including Binder instance paths. The manifest preserves that name and filenames encode slashes as `~2F~`. Silence from a single help probe stays unresolved. Use `-MaxChildren` for a small trial.

```powershell
.\AdbHelp\scripts\Export-RawAdbData.ps1 -AllCmdServices -ApiLevels @(24, 35) -MaxChildren 5 -ReadOnly
```

`-AllDumpsysServices` collects the `dumpsys -l` inventory and tests service help. For a named sample, use `-ChildFilter`.

```powershell
.\AdbHelp\scripts\Export-RawAdbData.ps1 -ApiLevels 35 -CommandFilter dumpsys -ChildFilter 'shell dumpsys window','shell dumpsys package' -ReadOnly
```

Add `-Execute` to either plan when ready. [Dumpsys service-help review](docs/reviews/DUMPSYS_SERVICE_HELP_REVIEW.md)

## Look up AOSP examples during debugging

Run [Find-AdbCommandSource.ps1](scripts/Find-AdbCommandSource.ps1) with `-Examples` from the repository root when a help probe leaves a command's syntax unclear.

```powershell
$result = .\AdbHelp\scripts\Find-AdbCommandSource.ps1 -Command 'route' -ApiLevel 22 -Examples
$result.examples.exampleCandidates
$result.examples.usageLines
```

Examples use the primary implementation in [AdbCommandSources.json](references/AdbCommandSources.json). The result includes the source URL and line numbers. Use `-Command 'toybox echo'` to inspect the Toybox implementation explicitly. The shell can resolve bare `echo` to its own builtin. A comment that starts with the command name can be prose, and a usage string may span several source lines.

Fetched source is cached under `.raw-adb-help/source-examples/`. Use `-Offline` to read only the cache or `-Refresh` to refetch. `UNMAPPED` means the command/API pair has no source entry. `NO_MATCHES` means the source was read and the extraction patterns found nothing. The script performs only source lookup and has no device or generation metadata side effects.

When an external source informs a probe that is actually run, record the exact command, API levels, purpose, and source URL in [AdbHelpExternalEvidence.json](references/AdbHelpExternalEvidence.json). Use `HELP_PROBE` to record how help was obtained and `FUNCTIONALITY_PROBE` for a runtime check. Generation summaries and processed observations include `externalEvidence.sourceUrl` and `externalEvidence.purpose` on matching cases. The generation summary counts cases with a source URL per API. The published manifest counts distinct standard-shell command/API pairs with a source URL.

[AdbCommandSources.json](references/AdbCommandSources.json) maps command/API pairs to verified AOSP files. Generation and publication store an `implementationSources` array of `role` and `url` records alongside the other observation metadata. The same entry can include the implementation, the entry point, the dispatcher and the service handler. A dispatcher-only entry identifies how the invocation reaches a service whose handler remains unmapped. Record a release tag or commit URL after checking the build target and source path. Include a Gitiles `#<line>` fragment when the relevant line is confirmed in that revision. An emulator build can include downstream changes. See the [cache refresh command](cache/README.md#shared-generation-cache) to apply registry changes to earlier captures.

Source coverage divides the number of captured command/API pairs with a primary entry under `commands` in the source registry by the number of unique captured pairs. A shared dispatcher link on a child contributes no coverage. Captures with `MISSING_IMPLEMENTATION`, `NOT_FOUND`, or `LISTED_NOT_FOUND` stay in the denominator. When all captures for a pair show one of these outcomes, it has no observed implementation to link. Keep preview builds in the denominator while their source revision is unresolved.

**API 37.1 follow-up.** As of 2026-11-30, 619 captured command/API pairs are pending source verification for the x86_64 Google Play 16 KB emulator image, revision 9. The initial audit counted 575 before the shared cache recovered 44 additional API 37.1 observations. The emulator build `CP31.260623.012` (incremental `16064790`) is Android 17 QPR1 Beta 9. No public AOSP revision has been verified for that build. The later QPR1 GSI `CP3A.260905.010` is a separate build. [Beta release notes](https://developer.android.com/about/versions/17/qpr1/release-notes#beta-9) · [QPR1 GSI release notes](https://developer.android.com/about/versions/17/qpr1/gsi-release-notes)

When a QPR1 tag appears, check the build ID in the AOSP table and confirm the corresponding manifest revision. If it matches the captured image, verify the command handlers against the saved captures. If it matches a newer emulator image, capture those commands again with that image and verify the links against its own build. Then update the source registry and refresh the generation cache metadata. [AOSP build and tag table](https://source.android.com/docs/setup/reference/build-numbers#source-code-tags-and-builds) · [AOSP manifest refs](https://android.googlesource.com/platform/manifest/+refs) · [Google Play emulator image catalog](https://dl.google.com/android/repository/sys-img/google_apis_playstore/sys-img2-5.xml)

Mainline modules can ship source revisions independently of the Android platform tag. Match the emulator image to the capture fingerprint, read the installed APEX manifest for the module name and version, then check that the corresponding public Mainline tag contains the registered callback and matches the captured output. On API 33, Permission version `331710050` provides `cmd safety_center` and AdServices version `331710270` provides `cmd sdk_sandbox`.

For a dispatcher child, the link points to the handler that owns the child's behavior when that handler is known. On API 35, the native `dumpsys` executable calls the selected Binder service's `dump` method. The `dumpsys search` metadata points to that method in `SearchManagerService.java`, which checks access and delegates the dump for each user. [Native dispatcher](https://android.googlesource.com/platform/frameworks/native/+/refs/tags/android-15.0.0_r1/cmds/dumpsys/dumpsys.cpp#456) · [Search service handler](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/search/SearchManagerService.java#347)

```powershell
$known = .\AdbHelp\scripts\Find-AdbCommandSource.ps1 -Command 'dumpsys search' -ApiLevel 35
$known.implementationSources

$investigation = .\AdbHelp\scripts\Find-AdbCommandSource.ps1 -Command 'am' -ApiLevel 35 -SearchWithDeepSeek
$investigation.candidates
```

The first call reads the local catalog. The second uses one DeepSeek Flash request and checks each proposed path and quoted anchor against the public AOSP revision. Candidates require a check that the code handles the actual invocation before they are added to the catalog. Put the primary implementation under `commands` and other verified files under `additionalSources` with a role. For `cmd`, `dumpsys`, `svc`, and Toybox children, the resolver reuses the parent dispatcher from the same API automatically.

Verify Binder routes across API levels with saved help. Run the verifier with `--help` to list supported services:

```powershell
$work = '.\AdbHelp\.raw-adb-help\cmd-source-verification'
python .\AdbHelp\scripts\Find-AdbCmdServiceSources.py --work $work
python .\AdbHelp\scripts\Find-AdbCmdServiceSources.py --work $work --offline --apply
.\AdbHelp\scripts\Update-AdbHelpSourceMetadata.ps1 -Root .\AdbHelp\cache\generation -Library
```

The first command records registration, dispatch and handler line links in `report.json` and caches public source files in the work directory. Use `--service notification` to limit the scope. The offline apply step adds verified missing mappings and leaves existing mappings intact. Unresolved rows include the missing evidence.

To scan framework services in bulk, run `python .\AdbHelp\scripts\Find-AdbFrameworkServiceSources.py --work .\AdbHelp\.raw-adb-help\framework-service-source --fetch`. The scanner follows the object registered under each observed Binder service name to its shell or dump callback. It checks Java and Kotlin callback definitions and leaves ambiguous bindings unresolved. The local report records callback and registration line links. Add `--apply` to update the source registry and then refresh the shared metadata.

The framework scan also reads optional source archives from `<work>/<api>/modules/`. Put each archive alongside a JSON descriptor with `repository`, `reference`, `path`, and `archive` string fields. These fields identify the AOSP project under `platform/`, the release tag or commit, the source directory within the project, and the local archive filename. For C++ Binder services, run `python .\AdbHelp\scripts\Find-AdbNativeBinderSources.py --work .\AdbHelp\.raw-adb-help\native-binder-source`. It reads the same descriptors directly from `<work>/<api>/` and traces service registrations to native dump and shell handlers.

For larger batches, scan the public Toybox and Android native command archives against the shared help cache:

```powershell
$toyboxWork = '.\AdbHelp\.raw-adb-help\toybox-source-verification'
$nativeWork = '.\AdbHelp\.raw-adb-help\native-source-verification'
python .\AdbHelp\scripts\Find-AdbToyboxSources.py --work $toyboxWork
python .\AdbHelp\scripts\Find-AdbNativeCommandSources.py --work $nativeWork --fetch
```

Toybox applets match their source declarations. The standalone command can be verified with a build symlink and matching help evidence, or with the Toybox banner and identical help from the direct applet invocation on the same capture profile. Names that may also be shell builtins require identical help. The command scan checks Android build targets, native entry points, Java launchers, and the dispatch routes for iproute2, lshal, and svc. Supply `--utility-work` to include optional pinned utility archives. Each `<utility-work>/<api>/name.tar.json` descriptor identifies the `repository`, `reference`, and `path` for its adjacent `name.tar.gz` archive. Add `--apply` to save verified missing entries, then refresh the shared metadata with `Update-AdbHelpSourceMetadata.ps1`. Both scans write local reports containing the exact AOSP file and line.

Some executables send usage to Android's log buffer. An explicit bare probe can declare a `logcatHelpPattern` in [AdbGenerationRules.json](config/AdbGenerationRules.json). Use `logcatHelpTag` when the case-sensitive tag differs from the executable name, as with `HID`. The generator first reads shell output. For a silent command, it accepts one matching line from the main buffer using the command's PID and log tag and retains both raw captures. The API 33 `preopt2cachename` rule can obtain this output with `-RetryHelpAsRoot` on a compatible emulator started by the exporter. See the [runtime check](docs/reviews/SIXTY_COMMAND_DRY_RUN.md#preopt-runtime-check).

An explicit probe can place ADB's `-tt` option directly after `shell` to allocate a terminal while preserving the remote exit code. The API 29–35 rule for `simpleperf_app_runner` uses this transport. The terminal merges the streams, so the capture does not attribute help to either stream.

The API metadata and processed manifest record `helpChannel` when a verified document comes from `STDOUT`, `STDERR`, or `LOGCAT`. For a privileged capture the API metadata records it under `rootHelp`. The capture references and build fingerprint scope the observation. A command rule can opt in with `trackHelpChannel` to keep shell streams separate on API 24 and later. Older APIs keep the combined stream, and captures with text on both streams retain their raw evidence without claiming a single channel.


From a published manifest, list the cases associated with external evidence:

```powershell
$manifest = Get-Content -LiteralPath $result.manifest -Raw | ConvertFrom-Json
$manifest.metrics
$manifest.observations | Where-Object { $_.PSObject.Properties['externalEvidence'] } |
    Select-Object command, apiLevel, @{n='Purpose'; e={$_.externalEvidence.purpose}},
        @{n='SourceUrl'; e={$_.externalEvidence.sourceUrl}}
```

Source lookups alone never set this flag. Register the evidence after confirming it informed an actual probe. Sources used to review changes in help wording belong in the classifier review evidence.

## Interpret results

Use `-RetryHelpAsRoot` with an emulator started by the exporter to retry a permission-denied explicit help invocation. If a reviewed probe returns exit code 127 for a binary found in the inventory, the exporter checks that exact path. An explicit permission denial qualifies for the retry and is saved with the original shell response. The exporter verifies the UID before and after the retry and restores the normal shell before collecting more results. If the retry returns help, the API JSON records `requiresRoot: true` and a `rootHelp` reference to the privileged document and capture. The standard-shell status and document fields continue to describe normal ADB access.

An intact root result is reusable on the same AVD and build with matching generation rules and implementation. The exporter verifies the normal shell captures, the denial capture, the privileged capture, and the privileged document before skipping the command. To force fresh observations, use `-RefreshDiscovery`.

Help may be printed to stderr, exit nonzero, or coexist with a rejected switch. The actual complete capture and diagnostic evidence determine the result. `helpSwitch: ""` means verified bare help; `null` means no help-producing invocation was selected.

Confirmed no-help, registered/no-output, missing implementation, and not-found results have zero-byte documents with distinct metadata states. `REGISTERED_NO_OUTPUT` requires verified service registration and complete empty exit-zero responses to the bare and prepared help queries; it does not prove a no-op or successful functionality. Unresolved results and execution failures retain evidence without a normalized document. An incomplete sample is not proof of absent help. See [the state contract](docs/GENERATION_SPEC.md#8-final-command-state).

The validated collection has **292 cases: 192 nonempty help documents, 99 zero-byte documents, zero unresolved results, and one execution failure**. The [short-help pilot](docs/PROJECT_HANDOFF.md#native-short-help-pilot-november-21) confirmed 11 functioning commands with no help across the evaluated invocations. The [listed/not-found review](docs/reviews/LISTED_NOT_FOUND_REVIEW.md) separates API 35 tcpdump as `LISTED_NOT_FOUND` and API 19 route as `EXECUTION_FAILED`. All earlier help remains unchanged. The [fifty-command expansion](docs/reviews/FIFTY_COMMAND_PILOT_REVIEW.md) added 150 cases and 79 help documents; legacy ls/ps and all 13 svc child/API cases remain verified. Counts cover selected builds and queries, not all Android commands.

Run the self-contained offline checks from the repository root:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\AdbHelp\tests\Test-AdbGeneration.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\AdbHelp\tests\Test-AdbDiscovery.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\AdbHelp\tests\Test-AdbRegisteredNoOutput.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\AdbHelp\tests\Test-AdbFunctioningNoHelp.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\AdbHelp\tests\Test-AdbJsonPersistence.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\AdbHelp\tests\Test-AdbListedNotFound.ps1
```

The separate [artifact audit](tests/Test-AdbGenerationArtifacts.ps1) checks saved pilot files and requires the local ignored captures. A fresh checkout containing only metadata cannot reproduce that audit or reuse missing captures.

Help generation, Intent extraction, and raw device-data export run without an AI service. Semantic diff processing can replay saved classifier replies or request new ones through the optional DeepSeek workflow.
