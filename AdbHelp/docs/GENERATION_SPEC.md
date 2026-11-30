# ADB help generation in PowerAdb

Updated November 12, 2026.

Generation collects native ADB help for each emulator and API level, separates identified diagnostics, normalizes text, and records the invocation that produced it. Subcommand discovery is limited to children with evidence of independent help: a configured family query, a documented global mechanism, or an explicit help option beside the child.

Validate a small selection of commands and APIs through manual review before expanding. Preparing code and passing offline checks does not establish Android behavior. Initial preparation used no emulators; subsequent authorized pilots are documented in [GENERATION_PILOT_REVIEW.md](reviews/GENERATION_PILOT_REVIEW.md), [GENERATION_EXPANDED_PILOT_REVIEW.md](reviews/GENERATION_EXPANDED_PILOT_REVIEW.md), and the latest [SVC_CMD_PILOT_REVIEW.md](reviews/SVC_CMD_PILOT_REVIEW.md).

Project documentation, identifiers, comments, and diagnostic messages must be written in English. Preserve native command output and evidence verbatim, regardless of language.

## 1. Scope and sources

This specification consolidates generation requirements from the conversation, the [workflow guide](Export%20and%20processing%20adb%20help%20guide.md), [PROJECT_KNOWLEDGE](PROJECT_KNOWLEDGE.md), [PROJECT_HANDOFF](PROJECT_HANDOFF.md), [README](../README.md), and historical task/walkthrough records. Their [pre-audit snapshots](history/2026-11-12-before-audit/README.md) preserve earlier proposals. [DOCUMENTATION_AUDIT.md](DOCUMENTATION_AUDIT.md) maps retained and superseded requirements to implementation evidence. Existing code and metadata supply regression cases, not automatically validated results.

For generation, this document overrides conflicting older requirements. Semantic comparison across APIs, range grouping, final filename symbols, and discontinuation classification belong to the pending [processing design](PROCESSING_DESIGN.md). Record observed absence on an API without inferring the command's complete history.

Changes from the earlier design:

- Discovery considers bare invocation as a normal help mechanism rather than requiring a known command-specific help switch. Sampled execution and the decision cache are described in section 3.1.
- A short output prefix limits observation, not execution effects. Explicitly handle known operational invocations rather than treating 1000 characters as execution isolation.
- Empty or unrecognized output does not establish functionality without help.
- Help presence and diagnostics are independent.
- `svc` discovers children from help. `cmd` and `toybox` have inventory queries; `dumpsys` needs a version-sensitive strategy.
- A child candidate requires independent-help evidence. A placeholder, ordinary action verb, or existing service is insufficient.
- AI is optional.

## 2. Generation traversal

1. Read rules and local AVD configuration; display selection and coverage gaps.
2. In explicit execution, start one AVD with a known serial, wait for boot, and verify the actual API. Apply equivalent checks to an explicitly attached existing instance.
3. Save `/system/bin` and `/system/xbin` inventories. Distinguish a missing directory from a valid empty list.
4. Check reusable JSON observations before discovery. Account for bare invocation, family mechanisms, and operational exceptions.
5. Capture every attempted invocation before cleanup. Classify content and diagnostics separately.
6. Select the best complete help, normalize it, and save metadata.
7. Discover children independently of parent help availability.
8. Save eligible observations; query only explicitly selected children with prepared mechanisms. Preserve inventories even when they create no help candidates.
9. Persist results per command for resumption. Close only the emulator started by this execution.

Planning reads local configuration without invoking `adb` or `emulator`. Device execution is explicit. Never close unrelated emulators or terminate all QEMU processes.

Inventories may mix valid names and permission errors. Filter entire error rows before tokenization and retain diagnostics. A nonzero exit code need not prevent configured queries when a completed capture provides a usable partial inventory; record partial coverage.

## 3. Query rules and current implementation

The current registry stores complete command keys, API intervals, help invocations, discovery strategies, and extractor identifiers. Help arguments and child-listing arguments are separate.

`AdbGenerationRules.json` contains `helpProbes` with full invocations and `helpSwitch`, `listArguments` for inventories, `extractor` for module logic, and `childHelpTemplate` preserving argument placement. Complex parsing stays in PowerShell; JSON declares the strategy.

An explicit fallback can ask a dispatcher for the help of an applet after its direct help probe fails. Verify that the invocation resolves to that dispatcher before using its help. The `printf` fallback checks that the shell resolves `printf` to `/system/bin/printf` and that the file links to Toybox. The capture records the full guarded invocation and the selected help selector.

The `cmd` family declares `silentChildPolicy: REGISTERED_NO_OUTPUT`. The `dumpsys` family uses the same policy for service and API pairs listed in `silentServiceBareProbeApis`. A child qualifies only with verified registration and completed silent exit-zero responses to the bare query and all prepared help queries. [Registered no-output review](reviews/REGISTERED_NO_OUTPUT_REVIEW.md) · [Dumpsys coverage review](reviews/DUMPSYS_SERVICE_HELP_REVIEW.md)

`cmd`, `toybox`, and `svc` are known special families in this registry. `cmd`/`toybox` use `DIRECT_LIST` with their dedicated extractors; `svc` uses `DOC_PARSED` with the `Svc` extractor. Resolve those declared strategies before generic interpretation rather than rediscovering them through heuristics or AI. `svc` needs no separate list switch to be special. Extract names from actual per-API captures; known strategy does not mean identical children or availability across builds. A low-level generic `UNKNOWN` result does not erase the configured family. No second special-command registry or redundant boolean flag is required.

`helpPatterns` recognizes brief or unusual help through command-specific regexes. Bare `cmd` prints `cmd: no service specified; use -l to list all services`, useful documentation without a `usage:` heading. API 24/35 returned exit code 20. Preserve the complete line, including the API 35 explanation of `-w`. Validate patterns when loading rules and apply regex timeouts.

`-h` is not universal help: `toybox -h` is unsuitable, modern `top -h` selects usage graphs, and `dexdump -h` selects DEX header output. Bare invocations can perform operations too: `screencap` can emit an image. Record these distinctions and operational exceptions.

Parent arguments are not automatically inherited by children. Templates may place `help` before the child name. A discovered name does not establish the invocation.

Help produced while rejecting an argument is usable evidence. Record the actual invocation and acceptance separately; never replace it with an untested suggestion.

With `bareDiscovery.enabled`, the exporter automatically prepends bare invocation to configured `helpProbes` and deduplicates it. Explicitly selected unconfigured binary names receive a generic profile with bare discovery and a `--help` fallback; a manual command rule is not required. The plan exposes discovery and exclusion information. Known operational exclusions are recorded in JSON; an excluded unconfigured command receives no guessed switch fallback. Configured family-specific templates remain available. Stop after sufficiently good complete help or a conclusive unavailable-command response.

### 3.1. Discovery and JSON cache workflow

The first uncached evaluation must account for bare invocation for every command. It must not require manually adding a known help switch before considering that mechanism. Known operational cases need explicit treatment and a recorded reason; output limits do not prevent their effects.

1. Look for a compatible cached observation keyed by complete command, API, build, actual arguments, and relevant rule/classifier versions.
2. Reuse a compatible complete result or a recorded decision that avoids repeating an unnecessary probe.
3. If discovery is needed, obtain a bounded initial sample of bare invocation, initially about 1000 characters. Also enforce a byte budget because output can be binary.
4. Evaluate the sample. A help signal permits continuing the same process within time/size budgets. Distinguish runtime data, binary output, and inconclusive text.
5. Accept help only after checking the complete capture, including trailing/interior diagnostics. A negative prefix alone cannot prove no help exists.
6. Persist invocation, sample, decision, evidence, completion/truncation reason, and any complete document in JSON. Avoid rediscovering the same mechanism every run.

Per-invocation discovery decisions and reusable complete documents are different entries or explicitly different fields. A size limit, inconclusive sample, or timeout may justify avoiding an identical repeated discovery attempt, but must not become a verified empty help document. Changes to build, invocation, limits, or classifier invalidate affected decisions. Allow explicit refresh.

`metadata/discovery-api-<api>.json` now persists per-invocation decisions. Its context includes command, arguments, API, build fingerprint, rules and generator hashes, help patterns, timeout, sample characters, and output budget. Each entry records the sample, decision, stop reason, assessment, completeness, reusability, and an immutable capture path/hash. Native captures are stored under `.raw-adb-help/<api>/discovery-captures/`. Tampered/missing references invalidate reuse. Timeouts and transient execution failures are recorded but are not reusable. A deterministic size-limit outcome may be reused only as an incomplete decision.

Complete command-result reuse is enabled by default. `-SkipExisting:$false` bypasses that layer while still reusing probe decisions. `-RefreshDiscovery` forces fresh discovery and bypasses complete-result reuse. Unresolved sampled decisions remain separate from verified help/no-help documents. Prepared help-switch queries are cached too, with full bounded capture rather than prefix gating.

## 4. Result capture

All queries use a common executor, retaining remote stdout/stderr, local ADB stderr, exit code, duration, timeout, and incomplete-read conditions.

`input` may print help to stderr. Shell queries merge remote channels with `2>&1` and read stdin from `/dev/null` inside Android. Closing the host ADB process stdin alone left some API 23 commands waiting for input. Local ADB stderr remains separate. Drain both local process streams concurrently to avoid pipe-buffer deadlock. The channel alone does not determine success/failure.

`-RetryHelpAsRoot` retries a completed explicit help invocation that the standard shell denied on permissions. It runs only on an emulator owned by the exporter. Before using `adb root` the exporter verifies UID 2000. It verifies UID 0 before the retry and restores UID 2000 before continuing. Successful root help is stored separately under `rootHelp`, with `requiresRoot: true` on the command/API entry. Its capture, the original permission denial, and the privileged document have independent hashes. Standard status and probe cache entries describe the standard shell.

Always pass the serial with `-s`. Construct arguments as data without `Invoke-Expression`. Validate discovered names before template insertion.

A timeout prevents automatic acceptance of complete help. Stopping the ADB client does not guarantee the remote process stopped. Continue other cases only when the emulator remains usable.

### 4.1. Sampling and output budgets

Bare `dexlist` is already configured and verified on API 24/35 with `helpSwitch: ""`. Separate its missing-file diagnostic from help. This example does not mean every command has already been tested bare.

The executor reads both streams incrementally with concurrent pending reads. `bareDiscovery.sampleCharacters` defaults to 1000 and `maxOutputBytes` defaults to 1048576. The byte budget bounds the combined retained stdout/stderr during reading, including prepared non-sampled queries. Stdin is closed immediately so interactive tools receive EOF. No command is rerun to fetch the rest after a positive prefix: the same process continues.

A sample belongs to the same execution. Detect binary output without storing it as text help. An inconclusive prefix does not prove no help: documentation may follow a long banner. Inspect the complete result for trailing/interior errors before accepting it.

Record captures stopped by size, binary rejection, or timeout as incomplete with stopping reason and retained evidence. They are neither complete help nor confirmed no-help empty documents. Capture resource controls and execution effects require separate handling.

A command-specific policy may combine a positive runtime sample with separately completed help probes. For `getprop`, `noHelpWhenSwitchesExhausted` declares `--help` and `-h`: recognized property output proves functionality, and both switches must finish without help before the parent becomes `VALID_NO_HELP`. The same evidence/probe policy now supports configured `ls` file listings and `ps` tables with actual process rows; their evaluated help query is `--help`. A completed ps header without rows is a non-help query response, never functioning evidence alone. Recognized rejection, empty exit-zero responses, or completed non-help data can qualify; unknown errors and timeouts do not. Actual help takes precedence. Store the output type/attempt, policy, checked switches/outcomes, and partial-sample flag in `noHelpEvidence`. This does not accept partial help or infer functionality from empty output. See [the implementation and native cases](reviews/FUNCTIONING_NO_HELP_REVIEW.md).

Capture fields include `bytesCaptured`, `sample`, `sampleDecision`, `stopReason`, sample/budget settings, and optional `binaryPrefixBase64`. Stop reasons distinguish `COMPLETED`, `SAMPLE_DATA`, `SAMPLE_UNKNOWN`, `BINARY_OUTPUT`, `OUTPUT_LIMIT`, `TIMEOUT`, and `CAPTURE_ERROR`. Intentional negative sampling remains `UNRESOLVED`; actual timeouts/size failures remain execution failures. A previous empty document may therefore become unresolved when its new functionality capture is deliberately incomplete. This does not mean a nonempty help document was lost.

Initial configurable pilot defaults: 10 seconds per query, 300 seconds for boot. Never replace original output with an empty string to hide an error.

## 5. Content heuristics

Analyze content and diagnostics from the same capture, then find a separable documentation block. Warnings do not prevent help recognition.

| Type | Initial evidence | Qualification |
| --- | --- | --- |
| `HELP` | Anchored usage/syntax/command headings; coherent option descriptions | An isolated word or example mentioning `--help` is insufficient |
| `COMMAND_LIST` | Configured inventory output valid for its extractor | A service list is not automatically parent help; currently interpreted by family discovery, not emitted by generic assessment |
| `DATA` | Properties, process tables, logs, dumps, filesystem tables, contextual ls file listings | May establish functionality without being help; header-only output is insufficient |
| `EMPTY` | Completed capture without text | Does not prove functionality or absence of help |
| `UNKNOWN` | Unrecognized structure or conflicting signals | Retain for review |

Inspect the complete document. First/last lines locate banners but cannot replace interior analysis. A data-like line does not automatically discard separable help in the same capture.

Use anchored .NET regexes. Prefer `[ \t]` for columns over `\s`, which may consume newlines. Stable rule identifiers must explain decisions and support reevaluation.

The [classification review](reviews/CLASSIFICATION_REVIEW.md) records observed gaps and proposed refinements. Current generic assessment returns `HELP`, `DATA`, `EMPTY`, or `UNKNOWN`; known inventories are already interpreted through registry/role/extractor context. Exposing that context in reports is optional clarification, not missing family knowledge. Additional runtime signatures, scoped resource diagnostics, and persisted behavior hints remain proposed work. Keep them separate from final command state and capture completeness. Recognizing runtime data does not make a partial sample complete or establish absence of help.

## 6. Diagnostic heuristics

| Diagnostic | Signals | Decision |
| --- | --- | --- |
| Known warning | Linker/text-relocation banners | Separate clear boundary banners; preserve help |
| Rejected argument | Anchored invalid/unknown/unrecognized option or command | Check for help; try an appropriate alternative if useful |
| Required argument | Anchored native `command: Needs 1 argument` / `Needs -fcb` rows | Separate recognized boundary trailer, retain null acceptance, and try a clean explicit help alternative |
| Missing implementation | Actual `No shell command implementation.` | Separate from an incorrect switch |
| Unavailable command | Shell not-found/inaccessible response naming the invoked command | Do not infer this from documentation or a missing library |
| Argument error | Anchored standalone `Invalid argument`, optionally prefixed by the command/Error | Execution failure when no help is present; preserve separable complete help with diagnostics |
| Insufficient permission | Actual permission error or security exception | Execution failure, not missing implementation |
| Execution failure | Segmentation fault, illegal instruction, exception, local ADB failure | Retain capture and assess incompleteness |

General patterns detect signals; cleanup rules identify concrete blocks. Do not remove unexplained `Error:` headings.

For `content`, preserve help with trailing diagnostics. Its [AOSP implementation](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/cmds/content/src/com/android/commands/content/Content.java) prints usage and an `[ERROR]` message when rejecting an operation. The prepared command-specific rule recognizes trailing `[ERROR] Unsupported operation: --help`, `-h`, `help`, or `null`. Confirm formats per API. Unknown errors remain unresolved; not every trailing error is harmless.

Retain interior diagnostics, traces, and unexpected lines for review. Never globally delete lines containing words such as `error` or `unsupported`.

## 7. Help selection and normalization

Prefer complete help without invocation rejection. Complete help with known separable warnings is usable. If only rejected-argument help exists, retain it with rejection recorded. Never replace complete help with a later empty response or isolated error.

Normalization uses explicit recorded transformations:

- Convert newlines to LF; write UTF-8 without BOM. Legacy `CR CR LF` is one logical newline, including in list extraction.
- Remove only recognized separable banners/diagnostics.
- Trim outer blank lines and trailing whitespace while preserving indentation/columns.
- Collapse paragraph gaps to one blank line on API 16 through 23, following the inherited pilot-reviewed rule.
- End nonempty documents with exactly one newline; keep empty files empty.

Normalization must be idempotent. Store capture/document hashes, versions, and removed diagnostics. Modern DEX help may have Android logger prefixes: strip only that configured wrapper, record `normalizationSteps`, and retain original text/hash.

## 8. Final command state

| State | Condition |
| --- | --- |
| `VALID` | Complete acceptable help without detected diagnostics |
| `VALID_WITH_DIAGNOSTICS` | Complete help with identified separable diagnostics, including argument rejection |
| `VALID_NO_HELP` | Positive functionality evidence; evaluated queries produced no help |
| `MISSING_IMPLEMENTATION` | Missing implementation identified in the actual response |
| `NOT_FOUND` | Shell cannot locate/invoke the command, including ambiguous `inaccessible or not found`, without verified matching inventory membership |
| `LISTED_NOT_FOUND` | Shell reports not-found/inaccessible while the exact root name is independently observed in a verified same-API/build binary inventory |
| `REGISTERED_NO_OUTPUT` | Exact service registration verified. The bare and prepared help queries all complete empty, with exit 0 and no diagnostics. Functionality remains unverified. |
| `EXECUTION_FAILED` | Permission failure, crash, timeout, incomplete capture, or transport failure |
| `UNRESOLVED` | Insufficient evidence for another conclusion |
| `SKIPPED` | Not executed because of selection, limits, or an unresolved execution decision |

Exit code alone does not determine state. `hasHelp` may remain unknown. Rejected switches do not by themselves prove `VALID_NO_HELP`.

`VALID_NO_HELP`, `REGISTERED_NO_OUTPUT`, `MISSING_IMPLEMENTATION`, `NOT_FOUND`, and `LISTED_NOT_FOUND` write zero-byte documents without BOM/newline, recording path/hash. State preserves the reason; an empty file alone does not prove functionality. `UNRESOLVED`/`EXECUTION_FAILED` retain captures without a document and remove stale normalized output on reruns. Check empty-file existence/hash in cache validation.

For `LISTED_NOT_FOUND`, `listingEvidence` references an immutable inventory snapshot with hash, directory, API/build, native query, and observed names. Save it only when classification depends on membership, and validate it for cache reuse. A completed usable partial directory inventory can prove an observed name; missing or truncated evidence cannot. Keep the underlying native not-found diagnostic; directory presence does not prove invocability or a specific failure cause. `listedNotFound` is a subset of `unavailable`. See [the implemented distinction and native examples](reviews/LISTED_NOT_FOUND_REVIEW.md).

`REGISTERED_NO_OUTPUT` requires the configured child policy, a complete successful hash-verified `cmd -l` or `dumpsys -l` capture naming the exact child, and distinct invocations for the bare query and all configured help probes. Every evaluated attempt must complete with exit 0, no detected diagnostics, and whitespace-only or empty stdout and local stderr. Record the list proof and all checked invocations in `noOutputEvidence` and revalidate that proof for cache reuse. Generic empty output remains unresolved. `hasHelp: false` describes the evaluated mechanisms. A null `switchAccepted` preserves uncertainty about how the service interpreted a silent probe.

Unparsed interface names do not invalidate parent inventory/functionality evidence. Parent state and discovery incompleteness are independent. No-help conclusions are limited to evaluated mechanisms.

Historical manual help for old `dumpsys` retains manual provenance; it does not establish native help output.

## 9. Subcommand discovery

Persist discovery sources explicitly:

| Strategy | Source | Examples |
| --- | --- | --- |
| `DIRECT_LIST` | Inventory invocation with its own switch or bare call | `cmd -l`, `toybox`, supported `dumpsys -l` |
| `DOC_PARSED` | Block inside captured help | `svc`, service child-help sections |
| `SINGLE` | Parent help covers ordinary actions | Monolithic `am`; no document per verb by default |

Missing parent help does not cancel inventory discovery. Runtime output does not prove absence of children.

### 9.1. General heuristic

Command headings locate possible names but do not alone justify pending help. Preserve the condition already in `Get-AdbSubcommandsFromHelp`/`Get-AdbCommandSwitches`: a global child-help mechanism or an explicit child help flag. Special families declare mechanisms with `childHelpTemplate`.

`Usage: input ... <command> ...` is insufficient. So is `help: Print this help text` in monolithic help, where it may refer only to the parent. `post [--help | flags]` in `cmd notification` supports `post`, not every other action.

A list option creates a pending hint only with independent-child-help evidence. Do not duplicate configured queries as hints or try `-l`/`list` against every binary.

Accept colon delimiters such as `-l: only list services`. In multiline help, entry indentation distinguishes names, descriptions, and continuations; more-indented options do not end the outer list.

Every pending candidate needs a reason it could have independent help. Inventory failures remain diagnostics/captures without invented names. Unparseable names within a documented global-help section may stay pending for that specific extraction issue.

### 9.2. Specific `svc` extraction

The five historical variants available in Git list children under `Available commands:` with indentation, name, and description. Within that block use:

```powershell
'^[ \t]{2,}(?<Name>[a-z][a-z0-9_-]*)[ \t]{2,}\S'
```

Exclude `help` as an operational child, preserve `system-server`, and ignore blank rows. Stop at a new section. Unexpected rows mark incomplete extraction and must not disappear silently.

Extract names per API, not from one imposed historical list. A parent's `help` entry suggests a mechanism without verifying every child.

### 9.3. Inventories and names

Skip the `cmd` and `dumpsys` inventory headings. Tokenize multiple `toybox` applets per line. On APIs 16–18, extract service names from the indexed `service list` entries and use the same inventory capture as evidence for registered silent services.

Query each observed applet with `toybox --help NAME`. Select the observed applets with `-AllToyboxApplets` or request a subset with `-ChildFilter`. Both modes use the explicit template with no bare applet invocation. Applets with short help descriptions can have a scoped pattern for their exact response. [AOSP Toybox dispatcher](https://android.googlesource.com/platform/external/toybox/+/refs/heads/main/main.c)

Preserve spelling and capitalization. Reject headings, descriptions, placeholders, leading-hyphen tokens, and shell metacharacters as executable candidate names. Binder service names can contain slash-separated components. The output filename escapes each slash as `~2F~`.

`cmd` and `toybox` have help templates. The `dumpsys` inventory retains names and per-service probe status. Select services with `-ChildFilter` or scan the current inventory with `-AllDumpsysServices`. The exporter tries `dumpsys SERVICE -h` and then `dumpsys SERVICE --help` when needed. Each probe uses the standard output and time limits. The assessor accepts an opening usage synopsis that names the exact service and shows its arguments, or a dump-options heading followed by help text. Parent help and command-like text inside runtime dumps do not qualify. The exporter uses `dumpsys -l` from API 19 and `service list` on APIs 16–18. [API 35 service-help review](reviews/DUMPSYS_SERVICE_HELP_REVIEW.md)

The dispatcher forwards arguments after the service name. The package and window services implement their own `-h` handling. Inventory alone does not establish a help mechanism or add a service to the help review index. [AOSP dumpsys dispatcher](https://android.googlesource.com/platform/frameworks/native/+/0fea11479ed647dec873734fcd5800c8f0ec6d9b/cmds/dumpsys/dumpsys.cpp) · [Package manager dump handler](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/services/core/java/com/android/server/pm/DumpHelper.java) · [Window manager dump handler](https://android.googlesource.com/platform/frameworks/base/+/cb9c2b77d3a7bc2d2920c93732782a6217666ba5/services/core/java/com/android/server/wm/WindowManagerService.java)

When a listed service returns silence, runtime output, or unexpectedly different help, inspect its dump entry point and argument parser in the relevant AOSP release tags before selecting another probe or labeling the transition. Follow delegation to the implementation selected by that release. Record the source and verify any newly identified invocation against the emulator. [Dropbox and permission-manager examples](reviews/DUMPSYS_SERVICE_HELP_REVIEW.md#help-switch-transition-check)

Visited paths prevent cycles/duplicates. Limit pilot depth/queries while retaining extra eligible observations. Missing children in a later inventory do not erase earlier API observations.

## 10. Persistence and review queue

Storage separates inputs and observations:

- `AdbGenerationRules.json`: current queries, special strategies, extractors.
- `metadata/api-<api>.json`: authoritative command results and child observations.
- `metadata/subcommand-review.json`: derived pending-help index.
- `.raw-adb-help/<api>/`: normalized documents, inventories, original captures; ignored by Git.
- `.raw-adb-help/runs/<run-id>/events.jsonl`: query start/end, arguments, output, local errors, code, duration, timeout, identity, inventories, saved results. Owned-emulator startup logs are `api-<api>/emulator.stdout.log` and `emulator.stderr.log` within the run, without overwriting others.

`-ExistingSerial emulator-<port>` attaches to an existing instance with exactly one selected AVD. Verify name/API/fingerprint before queries; do not start or close it. Log `AVD_ATTACHED`/`AVD_LEFT_RUNNING`. Preserve failed/interrupted logs without treating them as completed runs.

The expanded pilot records 30 additional commands, old/modern `top`, DEX wrappers, table-header false positives, and valid inventory names `check-lost+found` and `[`. Inventory recording does not authorize execution.

Each candidate stores parent, name, API, AVD/build, source, invocation, capture, evidence line, extractor, and states. `helpEvidence` is `GLOBAL_HELP`, `INLINE_HELP`, or `CONFIGURED_CHILD_HELP`; `helpEligible` records relevance. Verified no-help/missing/unavailable children leave the queue. `PENDING`/`APPROVED`/`REJECTED` are review decisions, not help availability.

Manual decisions belong in per-API records. The pending index is not executable configuration. Editing or approving an observation does not establish a query mechanism.

This review persistence applies both to known special-family extraction (`cmd`, `toybox`, `svc`) and to independent-help candidates found by general help heuristics. Keep eligible unqueried observations for later manual review; a configured family does not eliminate that review. See [the classification review](reviews/CLASSIFICATION_REVIEW.md#subcommand-review-persistence-already-exists) for the current source breakdown.

### 10.1. `subcommand-review` structure

Root fields are `schemaVersion` and `pending`. Entries require `helpEligible: true` and `reviewStatus: PENDING`.

| Entry field | Meaning |
| --- | --- |
| `metadataFile` | Source file inside `metadata`, e.g. `api-24.json` |
| `command` | Parent key, e.g. `shell svc` |
| `candidateId` | Identifier matching the full record's `id` |
| `apiLevel` | Observation API |
| `name` | Extracted name; missing only for a specific extraction failure with concrete help evidence |
| `kind` | `CANDIDATE`, `LIST_QUERY_HINT`, or `UNPARSED_SECTION` |
| `source` | `HELP` or `LIST`, not stdout/stderr |
| `evidence` | Source text justifying the observation |
| `helpEvidence` | Global mechanism, explicit child help, or configured family query |
| `helpStatus` | Queried child result, or `UNVERIFIED` |

`CANDIDATE` means a named independent-help observation. `LIST_QUERY_HINT` suggests an unconfigured inventory in a child-help context. `UNPARSED_SECTION` requires concrete child-help evidence; placeholders alone never create it.

Open `metadataFile`, locate `command` in `commands`, and match `candidateId` in `candidates`. Full records also store `sourceArguments`, `sourceHash`, `extractor`, `line`, `lineBasis`, `capturePath`, AVD/build, `reviewStatus`, `helpStatus`, and `observedInCurrentCapture`.

Save decisions there with `reviewNotes`, then call `Update-AdbGenerationReviewIndex`. The index omits `reviewStatus` because all entries are pending; direct edits are lost on regeneration.

`helpStatus` and `reviewStatus` are independent: verified `svc power` help can still await observation review. Identity includes API/AVD/build/parent/source/evidence; do not globally deduplicate equal names across APIs/families.

Keep superseded broad-extractor observations as ineligible history with reasons, rejecting those still pending under the old criterion. `discovery` retains inventory/unparsed counts without turning all counts into help candidates.

Use complete command identity: `shell content` differs from `shell cmd content`. Preserve spaces between components and intrinsic underscores. `exec-out` does not automatically duplicate binary help. Emulator-console help also depends on emulator version; never use `emu kill` as a help query.

Help results retain full invocations, selected attempt, `helpSwitch`, `switchAccepted`, state, paths, diagnostics, functionality evidence, and schema/rule versions. `helpSwitch: null` means no help-producing invocation; `helpSwitch: ""` means bare help. Full templates cover nonterminal help arguments.

Write metadata through a temporary file and atomic destination replacement. Transient I/O/access failures get at most eight attempts separated by 100 ms; persistent failure preserves the existing destination, cleans the temporary file, and throws. Never fall back to an unsafe partial overwrite. Follow [METADATA_POLICY.md](METADATA_POLICY.md) for retained fields. Complete-result reuse verifies the capture and document hashes, the AVD and build, the applicable command and API rule hash, and the generation implementation hash. A change to an unrelated command or a different service's API-specific rules leaves the command's rule hash unchanged. The implementation hash still invalidates results after a generator code change. [Offline revalidation and cache restoration](../cache/README.md)

Current pilot command metadata uses schema version 2 on APIs 19/24/35; discovery-cache and review-index schemas are version 1. Older API 16/18/21/22 files are legacy experiments, not validated current-schema results. Neither the generator nor the processing prototype uses the historical consolidated `AdbHelpMetadata.json` proposal.

## 11. Device data and compatibility

[Export-AdbDeviceData.ps1](../scripts/Export-AdbDeviceData.ps1) executes `AdbDeviceDataQueries.json` against an explicitly selected device. It respects `minApi`, `maxApi`, and `latest`. Under `.raw-adb-help/device-data/` or the published `device-data/` root, each command has its own hierarchy, followed by its API and device profile. The metadata under `metadata/<api>/<profile>/` identifies the build and stores paths relative to that root. Nonempty stdout from a failed query is stored as `.partial.txt` with its exit code in metadata. The exporter runs in Windows PowerShell 5.1 and PowerShell 7 and keeps state dumps outside help processing. DeviceConfig captures keep the platform's listing output byte for byte and include the release-scoped AOSP namespace reference in metadata on APIs 29–34.

Maintain Windows PowerShell 5.1 compatibility: explicit UTF-8, `@(...)` collections, sufficient JSON depth, comma-filter normalization under `-File`, and no PowerShell 7-only syntax.

Compare major and minor components as integers. AVD names are hints. Image configuration and runtime properties must agree.

## 12. Optional AI

Known extraction/heuristics work without Ollama or external providers. AI may interpret ambiguous text or propose an extractor with structured output and evidence. Suggestions do not authorize queries or replace originals.

Test proposed extractors with positive/negative examples before adopting reviewed rules. Valid regex syntax does not prove correct names. Never turn every word into a child when a model fails.

If enabled, requests need timeouts and content/model/prompt-version caching. Failure leaves a pending case and permits other work. Temperature zero does not replace persistence. Measure pilot costs; preparation needs no hardware purchase.

## 13. Pilot and manual review

Start with `input`, `content`, `svc`, `dumpsys` on API 19/24/35. API 19 covers legacy warnings; newer versions provide contrast. Add clearly identified fixtures for expected cases not seen naturally rather than claim coverage.

Then add `cmd`/`toybox` on 24/35 with at most three explicitly selected children per family/API. Retain other eligible observations. The initial pilot checks offline that `screenrecord` is not configured bare. Missing natural diagnostic cases use identified saved/simulated captures.

Review every executed case and discovered observation in the selected scope, including exclusions. Compare originals, normalized text, diagnostics, and metadata together.

| Check | Requirement |
| --- | --- |
| Selection/provenance | Matching AVD/API/build/serial/command |
| Capture | stderr help retained; ADB errors and incomplete/timeout flags visible |
| Classification | Clean/diagnostic help, data, absence, failure separated |
| Cleanup | Options/examples/paragraphs preserved; every removal explained |
| Invocation | Actual selected attempt; accepted/rejected/unknown separated |
| Discovery | Candidates checked against complete source |
| Queue | Source/evidence/state retained, including specific extraction issues |
| Children | Only selected prepared queries executed |
| Persistence | Valid JSON, correct paths/hashes, manual decisions preserved |
| Repetition | Idempotent normalization; lossless index regeneration |

Include clean/stderr help, leading banners, trailing/interior diagnostics, rejected switches with/without help, empty/runtime output, missing implementation, permissions, crashes, timeouts, vertical/tokenized lists, unknown formats, and invalid names in regression coverage.

Review sheets record API, command, attempt, expected/actual classification, correct text, expected/actual children, decision, and notes. Convert fixes into rules/fixtures before expansion. AST validation alone is insufficient.

## 14. Implementation order and advancement

1. Prepare the common executor; verify both streams with a local process.
2. Prepare classification/normalization with historical and negative captures.
3. Prepare extractors and eligible-candidate heuristics.
4. Prepare per-API persistence and a derived queue preserving decisions.
5. Integrate planning-first traversal without default device execution.
6. Run offline checks in Windows PowerShell 5.1 and available modern PowerShell.
7. Run an authorized pilot and manual review before expansion.

Initial preparation addresses legacy early return before saving, duplicate functions, uninitialized variables, renamed calls, premature boot-loop exit, doubled `shell`, and incomplete persistence. Isolate generation from the old shared module's unfinished processing code.

Bounded incremental capture, automatic bare discovery, and per-invocation decision caching are implemented and have dedicated offline checks. Broader API coverage, additional prefix formats, operational exceptions, and independent child-help verification still need gradual validation. Keep code and documentation aligned.

## 15. Existing heuristic relationship

The retired helper module supplied the original heuristics. The [generation module](../scripts/AdbHelp.Generation.psm1) carries their supported behavior forward and records distinct outcomes.

| Existing heuristic | Generation treatment |
| --- | --- |
| `Test-HelpDocHeuristic` usage/syntax/service headings | Preserve with line anchors |
| Options/flags/dash rows | Coherent structure required; isolated tokens insufficient |
| dmesg/getprop/logcat/ps/top/dump/df/date exclusions | Preserve `DATA` signatures; mixed help/data needs review |
| `Find-HelpDocErrorHeuristic` rejection/crash/unsupported signals | Separate rejection/failure/unknown operation; retain interior errors |
| `Invoke-CleanRawHelpText` linker/option banners | Only identified boundary cleanup, originals retained |
| AI beginning/end samples | Full-capture heuristics including interior |
| `Test-SubcommandsHeuristic` headings | Preserve signal; fix wrong variable and colon boundary |
| `Get-SafeSubcommands` heading/help/self/duplicate filters | Preserve filters, spelling, rejected-format evidence |
| Commented `Get-SubcommandsWithAi` block extractor | Reviewed extractors including `svc` |
| `Get-AdbSubcommandsFromHelp`/`Get-AdbCommandSwitches` independent help | Deterministic equivalent; no generic placeholder candidate |
| Depth limit | Query one level; retain deeper concrete help signals |
| Model-generated names/regex | Optional; failures remain observable without model dependence |

Regression examples cover inherited signatures and fixes. Historical manual documents are content references, not native-help observations.

## 16. Prepared files and offline checks

| File | Responsibility |
| --- | --- |
| `AdbHelp.Generation.psm1` | Capture, assessment, cleanup, discovery, persistence, cache validation, local AVD reading |
| `AdbGenerationRules.json` | Current concrete queries and templates |
| `Export-RawAdbData.ps1` | Planning and explicit AVD/command execution |
| `tests/Test-AdbGeneration.ps1` | Offline texts/processes/captures, persistence, planning |
| `tests/Test-AdbDiscovery.ps1` | Incremental reads, size limits, binary/Unicode handling, automatic discovery, cache invalidation, and summary metrics |
| `tests/Test-AdbRegisteredNoOutput.ps1` | Native/synthetic silent responses, registration proof, negative cases, cache tampering, persistence, queue, and metrics |
| `tests/Test-AdbFunctioningNoHelp.ps1` | Native ls/ps functioning evidence, completed help rejection/header responses, partial runtime samples, and negative cases |
| `tests/Test-AdbJsonPersistence.ps1` | Transient/persistent sharing locks, bounded atomic replacement, old-file preservation, and temporary cleanup |
| `tests/Test-AdbListedNotFound.ps1` | Verified inventory membership, native not-found, proof tampering, partial/invalid sources, and explicit argument failures |
| `tests/Test-AdbGenerationArtifacts.ps1` | Saved pilot capture/document hashes, states, line provenance, and pending-source audit; requires local ignored captures |

Inspect the plan from the repository root:

```powershell
.\AdbHelp\scripts\Export-RawAdbData.ps1 -ApiLevels 19,24,35 -CommandFilter input,content,svc,dumpsys
```

Planning reads local configuration only. Children are unselected by default. Use `-ChildFilter 'shell svc power'` for an individual child.

After verifying an independent help invocation, register the full child command in `config/AdbGenerationRules.json` with the confirmed API bounds, an exact `helpProbes` entry, and `explicitHelpOnly: true`. Select it directly with `-CommandFilter 'shell cmd notification post'` or beneath a selected ancestor with `-CommandFilter cmd -ChildFilter 'shell cmd notification post'`. The exporter plans and caches that invocation without generic bare discovery. The processing manifest retains the classifier's evidence. The exporter uses the rule added after verification.

Bulk `cmd` prepends `cmd <service>` only for service/API pairs in the verified `bareChildHelpApis` map. Other registered services use `cmd <service> help` directly. The configured probes use the existing capture bounds and result cache. The `svc` rule collects its child names from the parent output and uses `svc help <child>` for selected children. The dispatcher action `help` is excluded from the child list.

The `svc` shell wrapper retains separate usage probes for `data` and `wifi` from API 30 and for `bluetooth` from API 33. Their configured rules use the exact no-argument child invocations on the verified API ranges. A parent selection with `-ChildFilter` can include these configured children after they leave the Java help list. [AOSP shell wrapper](https://android.googlesource.com/platform/frameworks/base/%2B/76769dc120ba/cmds/svc/svc)

For bulk `cmd` help, pass `-AllCmdServices`. Each API must provide its own complete `cmd -l` capture before the exporter selects service help. The exporter respects rejected review decisions and ignores stale observations from earlier lists. This mode uses the configured `cmd <service> help` invocation. It leaves silent replies unresolved because the registered-no-output policy requires additional evidence from a bare invocation. `-MaxChildren` is optional in bulk mode. A size cap applies to the eligible current list on each API. Report registered service names verbatim and encode instance-path slashes only in output filenames.

`-MinApi`/`-MaxApi` intersect `-ApiLevels`, whose default remains 19/24/35. To remove that explicit level filter in a PowerShell session, pass `-ApiLevels @()`. An empty `-CommandFilter @()` selects configured rules, not every inventory name. Exactly one AVD per API is executed; use `-AvdName` to resolve duplicate local AVDs.

Runtime checks use `ro.build.version.sdk` for the major level. Starting at API 36, the exporter reads `ro.build.version.sdk_full` as a major or major.minor version, checks that its major agrees, and compares the complete version against the AVD. Images with an empty full-version property can supply `ro.build.version.sdk_minor` instead.

Run offline checks:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\AdbHelp\tests\Test-AdbGeneration.ps1
pwsh -NoProfile -File .\AdbHelp\tests\Test-AdbGeneration.ps1
```

Tests verify concurrent streams with a local PowerShell process, assessment, isolated temporary persistence, and planning with device calls blocked. They remove their temporary directory and never invoke `adb`/`emulator`.

Live execution requires `-Execute`; `-WhatIf` retains planning even with that switch. Review query/template changes before live use. Offline checks alone do not certify Android behavior.

Raw device-data export and Intent spec extraction have separate entry points. The shell help exporter handles help capture and normalization. See the [workflow](../README.md).

## 17. Summary metrics

Each successful execution writes `.raw-adb-help/runs/<run-id>/summary.json`, updates `metadata/generation-summary.json`, and prints a per-API table. It reports selected cases, nonempty help, help percentage, confirmed no-help, registered/no-output (`registeredNoOutput`), unavailable commands, unresolved cases, failures, empty documents, complete-case reuse, probe-cache hits, executed probes, and preservation of previously known help. The metadata summary is replaceable; a dated follow-up review may save a cumulative snapshot there. Compare scopes using the dated review and matching per-run summary, not the filename alone.

The denominator is selected command/API cases, including unavailable commands; it does not assume every binary must have help. Previously accepted nonempty help provides a measurable lower bound for expected retention. New availability remains unknown until observed. A cache-only rerun still performs emulator identity and inventory checks; distinguish those from command-help probes in counts. Historical pilot reports preserve their original scope and observations.

Old full-extraction examples do not establish current coverage. The initial pilot covered 28 cases; the expansion added 90. Review reports are linked above; candidate review continues before further expansion.

The [svc/cmd follow-up](reviews/SVC_CMD_PILOT_REVIEW.md) verifies all 13 current `svc` child/API cases and a reproducible 12-case `cmd` sample. At that stage the collection contained 142 cases, 113 help documents, 24 zero-byte documents, and five unresolved results. The subsequent [registered/no-output review](reviews/REGISTERED_NO_OUTPUT_REVIEW.md) replayed the saved observations under the new policy without device queries: the two registered silent services now have zero-byte documents and their own state, leaving 26 zero-byte documents, three unresolved cases, and 719 eligible pending observations. All 113 help documents remain unchanged. Formal observation review remains separate from verified help status.

The latest [functioning/no-help review](reviews/FUNCTIONING_NO_HELP_REVIEW.md) resolves the remaining `ls` API 19 and `ps` API 19/24 cases through positive runtime evidence plus completed evaluated help queries. There are now 142 cases, 113 unchanged help documents, 29 zero-byte documents, zero unresolved selected cases, and 719 pending child observations. The replay and artifact audit required no device queries.

The subsequent [fifty-command expansion](reviews/FIFTY_COMMAND_PILOT_REVIEW.md) adds 150 cases, retaining all previous help. Current totals are 292 cases, 192 help documents, 78 zero-byte documents, and 22 new unresolved formats/semantics. There are 257 passing PS 5.1/7 checks. The batch exposed and corrected required-argument trailer handling and transient JSON replacement failures; provenance/lifecycle details and pending reasons are in that report. Earlier counts above retain their historical scope.

The November 12 [listed/not-found review](reviews/LISTED_NOT_FOUND_REVIEW.md) distinguishes listed tcpdump on API 35 from ordinary not-found cases and classifies route's API 19 `Invalid argument` response as execution failure. All 192 help texts remain unchanged; that stage had 21 unresolved cases and one execution failure. There are 277 passing offline checks on PS 5.1/7. The update used saved native captures only.

### Command-specific runtime responses

Rules with `noHelpFormat` prepare both long and short help switches after bare discovery. A valid help document takes precedence. To confirm `VALID_NO_HELP`, the generator matches the bare response and each explicit switch against that command's runtime format. For echo and legacy realpath, each switch must be reproduced as the actual operand. For printenv, bare execution must return multiple environment assignments and both switches must return empty output. For file and socket tables, a bounded bare sample can establish functionality only with a matching header and at least one complete record. Explicit queries must complete. The result references the captured invocations through the existing entry and records the matched format and checked switches.

The [November 21 pilot](PROJECT_HANDOFF.md#native-short-help-pilot-november-21) resolved 11 cases, with 192 nonempty and 89 zero-byte documents across 292 selected cases. Ten remain unresolved and one is an execution failure.

### Silent runtime controls

A rule can declare a silentRuntimeControl for a command with a known silent interface. The bare and explicit help queries must all complete without output or diagnostics. The control runs a fixed shell script and must return its exact expected observation. Boolean controls print the status from the Android shell, including known true and false operands for test. The lsmod control requires a successful read of an empty /proc/modules. The saved result links to the control capture by attempt index. See [the silent-runtime pilot](PROJECT_HANDOFF.md#silent-runtime-pilot-november-21).

A rule can also declare `executionControl` for a known command and maximum API level. The exporter must observe the configured completed `--help` response before it invokes the control. The configured control must finish successfully and match its expected output. The result records the checked help switch and points to the functioning capture by attempt index. [Inventory-directed pilot](reviews/INVENTORY_DIRECTED_PILOT_REVIEW.md)
