# ADB help automation: generation and processing

Updated November 12, 2026. This guide replaces obsolete instructions in the earlier design while retaining its two-phase goals. The [unchanged pre-audit snapshot](history/2026-11-12-before-audit/Export%20and%20processing%20adb%20help%20guide.md.txt) preserves the earlier text. [DOCUMENTATION_AUDIT.md](DOCUMENTATION_AUDIT.md) records the decisions and implementation evidence.

## Phase 1: generation — current focus

The authoritative contract is [GENERATION_SPEC.md](GENERATION_SPEC.md). Generation collects native help per command/API/build, retains originals and diagnostics, normalizes accepted complete help, records the actual help invocation, and stores reusable observations. It does not merge API ranges or need an AI provider.

The implementation is `Export-RawAdbData.ps1`, `AdbHelp.Generation.psm1`, and `AdbGenerationRules.json`. A local plan precedes explicit execution. AVD configuration/image properties replace name parsing with Ollama. Runtime identity is checked with the AVD name, SDK major/minor properties, and build fingerprint. Queries use explicit serials; owned AVDs run sequentially. Existing attached instances are left running.

Help and subcommand-list mechanisms remain separate. Bare invocation is considered automatically using bounded incremental sampling, unless an operational exception is recorded. Prepared fallback switches are command/API specific. Neither `-h` nor a bare invocation is universally harmless. Sampling does not isolate command effects.

Capture remote stderr help through `2>&1`, retain local ADB stderr separately, drain both streams concurrently, close stdin, and enforce time/size budgets. Continue the same process after a positive prefix; reassess the full help, including trailing and interior diagnostics. Known banners/rejections can be separated; unknown errors must remain observable.

Save UTF-8 without BOM and LF, preserving indentation. Normalize legacy CR CR LF and the inherited API 16–23 excess-blank-line rule. Accepted nonempty help ends in one newline. Confirmed no-help, registered/no-output, missing, and not-found states write zero-byte documents with distinct metadata states. Empty output alone, binary output, timeouts, and incomplete/unknown samples do not prove no help. The implemented [REGISTERED_NO_OUTPUT policy](reviews/REGISTERED_NO_OUTPUT_REVIEW.md) additionally requires verified `cmd` registration and complete silent exit-zero bare/prepared-help responses; it does not establish functionality or a no-op.

Retained subcommand requirements:

- Discover through a dedicated list invocation (`cmd`, `toybox`, supported `dumpsys`) or through help (`svc`). Parent help is independent of inventory success.
- Require evidence of independent child help before queueing: global mechanism, inline help, or a configured family template. Keep ordinary actions inside parent help.
- Preserve spelling, case, spaces between command components, intrinsic underscores, source evidence, API/build, and capture role. Reject unsafe names and prevent self-reference/cycles.
- Query only explicitly selected children with prepared mechanisms, one level deep. Persist extra eligible observations for later review. Inventory counts can remain useful without producing child-help candidates.

Current persistence separates `metadata/api-<api>.json` results, `metadata/discovery-api-<api>.json` decisions, a derived `metadata/subcommand-review.json`, and ignored `.raw-adb-help/` captures/logs. Cache reuse validates context and hashes, not merely key presence. See the specification for field/state details rather than the obsolete `workingSwitch` example.

## Phase 2: processing

[PROCESSING_DESIGN.md](PROCESSING_DESIGN.md) retains the original diff taxonomy, cosmetic merging with latest text, semantic splits, restartable processing cache, and reference naming intentions. It also specifies the required adaptation to generation states and unobserved API gaps.

Run [Invoke-AdbHelpProcessing.ps1](../scripts/Invoke-AdbHelpProcessing.ps1) on verified saved captures. The processor builds a preview, reuses reviewed and cached classifications, and stages the reference pages. See the [processing workflow](../README.md#2-process-the-saved-help) for commands.

## Separate data and future coverage

`AdbDeviceDataQueries.json` defines state queries separately from help. The standalone device-data exporter checks the runtime API and saves successful native stdout in a dedicated directory. [Device-data export](../README.md#export-raw-device-data)

The Intent exporter builds the reference from verified `am` help. The checked-in emulator-console help and `adb.txt` serve as static references. [Intent export](../README.md#export-the-intent-specification)

## Validation and cost

Use self-contained offline checks, then a small authorized device batch and manual review of original output, normalized help, JSON, and logs before expansion. Windows PowerShell 5.1 support applies to the current generation path. [The latest review](reviews/FUNCTIONING_NO_HELP_REVIEW.md) provides the measured selected-case results; [the handoff](PROJECT_HANDOFF.md) records completed coverage and next steps.

Generation runs locally. Processing deduplicates identical help and reuses reviewed or cached decisions. The [optional DeepSeek workflow](../README.md#process-saved-help-with-deepseek) estimates the remaining requests against explicit budgets.
