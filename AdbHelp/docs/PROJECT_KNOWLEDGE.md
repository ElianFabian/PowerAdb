# AdbHelp architecture and maintenance rules

Updated November 21, 2026. This describes the current pipeline. [Pre-audit snapshots](history/2026-11-12-before-audit/README.md) preserve earlier designs.

## Maintenance protocol

Read this document and [GENERATION_SPEC.md](GENERATION_SPEC.md) before changing the pipeline. Update them and relevant review notes when changing architecture, classifications, query rules, or parsing. Keep documentation, code, comments, and diagnostics in English; retain native output and evidence verbatim.

Follow [METADATA_POLICY.md](METADATA_POLICY.md): retain fields with actual code/review consumers or a concrete documented processing purpose. Keep raw detail in captures/logs and reference it. Per-entry revalidation contains kind/time; do not duplicate the entry's generator hash or the batch replay's native-query count. Batch reports should be concise rather than duplicate authoritative command/capture records.

The generation specification governs generation. [PROCESSING_DESIGN.md](PROCESSING_DESIGN.md) preserves later-phase requirements and identifies prototype gaps. Historical checklists and proposed schemas do not establish implemented behavior. Reconcile them against code and saved evidence.

Do not start devices merely to inspect or update documentation. Device runs require task authorization and `-Execute`; planning invokes no device tools. Preserve unrelated existing changes and reference-file deletions.

## Current architecture

| Component | Responsibility |
| --- | --- |
| [Export-RawAdbData.ps1](../scripts/Export-RawAdbData.ps1) | Local selection, default planning, explicit execution |
| [AdbHelp.Generation.psm1](../scripts/AdbHelp.Generation.psm1) | Generation independently of unfinished legacy helpers |
| [AdbGenerationRules.json](../config/AdbGenerationRules.json) | Concrete probes, inventories, extractors, child templates, API intervals, patterns, operational exclusions |
| `metadata/api-<api>.json` | Authoritative results and candidate review decisions; validated schema 2 on APIs 19/24/35 |
| `metadata/discovery-api-<api>.json` | Probe decisions and immutable capture references |
| `metadata/subcommand-review.json` | Derived index of pending help-eligible observations |
| `.raw-adb-help/<api>/`, `.raw-adb-help/runs/` | Ignored captures, normalized help, inventories, events, and startup logs |
| [Invoke-AdbHelpProcessing.ps1](../scripts/Invoke-AdbHelpProcessing.ps1) | Processes verified per-API observations and reusable classifier decisions |

Store configuration, observations, probe decisions, and processing classifications separately. The current processor consumes verified per-API observations. The original API 16/18/21/22 prototype JSON remains historical input.

## Generation invariants

### Execution and discovery

- Read AVD INI/configuration and installed image properties locally. Verify runtime AVD name, SDK major/minor, and fingerprint before help queries. Compare version components, not floats. Minor API device validation remains pending.
- Pass an explicit serial. Start owned AVDs sequentially and close only those owned by the run. Verify attached instances and leave them running. Keep bounded boot/query waits and separate run logs.
- A client timeout does not prove remote termination. `try/finally` cannot guarantee cleanup after forced host interruption. Inspect saved events and ownership before recovery.
- Inventory queries use `shell ls /system/bin` and `/system/xbin`. Filter whole error rows before tokenizing; preserve partial coverage and legitimate names such as `check-lost+found` and `[`. A name in an inventory is not automatically selected for execution.
- Consider bare invocation automatically, with recorded operational exceptions. Defaults are a 1000-character sample and 1 MiB combined retained-output budget. These limit observation, not execution effects.
- Close stdin and drain both streams concurrently. Merge remote shell channels with `2>&1`; retain local ADB stderr separately. Positive samples continue the same process before full-capture assessment.
- Do not assume `-h`, `help`, or `--help` is universally suitable. Follow prepared probes/templates: modern `top -h` is operational and `dexdump -h` selects headers. Brief bare `cmd` help remains help even with exit code 20.
- Preserve inherited runtime-data signatures and coherent usage/option evidence. Inspect interior diagnostics as well as boundaries. Remove only identified separable banners/rejections, including prepared `content` trailers. Unknown errors remain visible and unresolved.

The [classification review](reviews/CLASSIFICATION_REVIEW.md) identifies missing resource-permission/argument diagnostics and runtime formats in saved captures. Runtime features/review reasons and persisted behavior hints remain proposed refinements. `cmd`, `toybox`, and `svc` are already known special families in `AdbGenerationRules.json`: use their explicit `discoveryType`, `extractor`, arguments, and child templates before generic interpretation. `svc` uses `DOC_PARSED` rather than a separate list query. `COMMAND_LIST` is currently interpreted by family discovery, not emitted by generic assessment; a generic `UNKNOWN` label does not make the family unknown or require rediscovery. Do not add a redundant special-command registry/flag, a final state for every content/diagnostic/capture combination, or equate a negative sample with confirmed no-help.

### Normalization, states, and cache

- Write UTF-8 without BOM and LF. Normalize legacy CR CR LF, trim outer blank lines and trailing spaces, preserve indentation, and collapse excess paragraph gaps only on APIs 16–23. Nonempty documents end in one LF; empty documents contain zero bytes.
- Retain invocations, original captures, diagnostics, normalization steps, selected attempts, and hashes. `helpSwitch: ""` means bare help; `null` means no selected help-producing invocation.
- Help requires a complete acceptable capture. Confirmed no-help requires positive functionality plus evaluated mechanisms. Missing implementation/not-found remain separate from permissions, crashes, and transport failures.
- `LISTED_NOT_FOUND` refines native not-found only when the exact root name appears in a verified same-API/build bin/xbin capture. `listingEvidence` references a hash-checked immutable compact snapshot; cache reuse validates it. Ordinary not-found remains distinct, and missing/truncated/foreign evidence cannot promote it. A completed usable partial inventory can establish an observed name. Save proof only when needed; unavailable counts include this subtype and `listedNotFound` counts it separately.
- An anchored `Invalid argument` without help establishes `EXECUTION_FAILED`, even with client code 0. With complete help and a separable boundary error, retain diagnostic help and permit a clean explicit alternative. Do not confuse an invocation error with missing implementation/no-help. Argument-error/required-argument diagnostics do not establish invocation acceptance.
- `REGISTERED_NO_OUTPUT` separately records a hash-verified `cmd -l` registration and completed, silent, exit-zero bare/prepared-help probes. It establishes neither a no-op nor functioning implementation. The cmd rule opts in through `silentChildPolicy`; `noOutputEvidence` preserves registration/query proof and cache reuse validates that proof. Generic empty output alone remains unresolved.
- Confirmed no-help, registered/no-output, missing, and not-found states write zero-byte documents. Unresolved/failure states retain captures without normalized documents and remove stale normalized output.
- `getprop` requires recognized properties and completed no-help responses to both `--help` and `-h`. The property sample may be deliberately partial; save `GETPROP_SWITCHES_EXHAUSTED` evidence. Actual help overrides the policy; unknown errors/timeouts do not qualify.
- `ls`/`ps` use the same evidence/probe policy through configured `FILE_LIST`/`PROCESS_TABLE` profiles and required `--help`. Actual filenames/process rows establish functioning evidence; an intentional positive runtime sample can suffice. A completed ps header-only response is negative help evidence only after independent rows prove functionality. Record `FUNCTIONING_COMMAND_HELP_EXHAUSTED`, source/probe attempt indices/outcomes, and partial-sample provenance. Header-only bare output, unknown responses, timeouts, size-limit failures, and unexplained diagnostics remain insufficient. Actual help on newer APIs takes precedence.
- Reuse complete cases only with matching AVD/build, rules, generator module/script hashes, and intact captures/documents. A JSON key or remembered switch alone is insufficient.
- Keep incomplete decisions separate from complete documents. Timeouts/transient failures are not reusable. `-SkipExisting:$false` bypasses complete-case reuse; `-RefreshDiscovery` bypasses both cache layers.

### Subcommands and review

- Preserve the restriction already present in legacy `Get-AdbSubcommandsFromHelp`/`Get-AdbCommandSwitches`: independent-help evidence is required, through global help, an explicit inline option, or a configured family template.
- `svc` extracts names from help. `cmd`/`toybox` have inventory queries/templates. `dumpsys` inventories are useful without assuming per-service help. Parent help and inventory success are independent.
- Do not queue ordinary `input` actions, monolithic verbs, or every service. Keep rejected/ineligible history without adding it to pending help review.
- `helpStatus` describes queried availability; `reviewStatus` describes human review. Verified help can still await review. Approval does not execute a candidate or establish a template.
- Query only explicitly selected children with prepared templates, one level deep. Preserve case, intrinsic underscores, source invocation/capture, and concrete unparsed evidence. Prevent cycles; never invent executable names from failed lists.
- Edit review decisions in per-API records, then regenerate the index with `Update-AdbGenerationReviewIndex`. Direct index edits are overwritten.
- Candidate review persistence covers both known special-family extraction and general independent-help heuristics. Keep eligible unqueried observations with evidence for later manual review; being a known family does not bypass persistence/review or select children for execution. The [classification review](reviews/CLASSIFICATION_REVIEW.md#subcommand-review-persistence-already-exists) records the verified source breakdown.

## Compatibility and deferred scope

Generation targets Windows PowerShell 5.1 and 7. Wrap potentially scalar pipeline results in `@(...)` before counting. Use explicit UTF-8, adequate JSON depth, and comma-list normalization for `-File` arguments.

Keep full identity: `shell content` differs from `shell cmd content`. Separate command words with spaces; preserve actual underscores. Do not duplicate help merely for the `exec-out` transport. Emulator-console help needs its own version/provenance strategy; `emu kill` is not a help probe.

[AdbDeviceDataQueries.json](../config/AdbDeviceDataQueries.json) remains separate. Its integrated export and final directory contract are pending; historical `device data`/`device-data` examples do not establish a working integration. Dumps must not enter help processing as documentation.

The November 12 [review](reviews/LISTED_NOT_FOUND_REVIEW.md) records 292 cases, 192 help documents, 78 zero-byte documents, 21 unresolved cases, and one execution failure. API 35 tcpdump is `LISTED_NOT_FOUND`; API 19 route is `EXECUTION_FAILED` from its explicit argument error. All 192 help texts are unchanged by this refinement. The earlier ls/ps and registered-silent conclusions remain valid. The latest replay verifies every saved case and native inventory context before updates, without device calls; do not change context hashes without replay evidence.

The fifty-command batch found required-operand trailers (`Needs 1 argument`, `Needs -fcb`) previously accepted as clean help. `ARGUMENT_REQUIRED` now recognizes only anchored native error rows, removes them only at boundaries, and allows an explicit clean help alternative. Nine API 24 cases were verified again with --help. Description/example text remains intact. A review-index replacement failure also exposed transient Windows sharing locks: the JSON writer now retries atomic replace/move up to eight attempts at 100 ms intervals, then fails while preserving the old JSON and cleaning its temporary file. Tests cover release and persistent locks.

The earlier [svc/cmd review](reviews/SVC_CMD_PILOT_REVIEW.md) verified all 13 `svc` child/API cases. Its reproducible 12-case `cmd` sample produced three help documents, seven missing implementations, and the two then-unresolved silent responses now classified separately. API 35 `svc nfc` required the configured `svc help nfc` fallback after a bare null-adapter response. Three cmd help bodies exit 255; missing implementations can exit 0. These observations confirm content/diagnostic assessment rather than exit-code classification.

The November 12 artifact audit checked 441 native-matched query captures, the inventory proof's native source, 270 documents, and 719 pending observations. That stage had 277 passing offline checks on PS 5.1/7 (128 generation, 39 discovery, 29 registered-no-output, 56 functioning-no-help, five JSON persistence, 20 listed/not-found). The native expansion had one bounded bare memtrack timeout and one file-write run failure, recovered through resumption reusing 19 saved cases. Owned API 19/35 instances closed; the preexisting API 24 instance remains. Remaining unresolved cases include runtime formats, silent/Boolean semantics, literal help-argument output, and old realpath operand errors. Client code alone does not prove remote success. Evidence remains available without blocking the batch or inventing a terminal result.

These results cover selected builds on three APIs, not every binary or API 16–37.1. Processing, wider/minor API validation, emulator-console help, intent extraction, and device-data integration remain pending. Generation requires no AI. Any later model assistance needs bounded requests, validated evidence, and content/model/prompt caching; temperature zero does not guarantee reproducibility. See [PROJECT_HANDOFF.md](PROJECT_HANDOFF.md) and [DOCUMENTATION_AUDIT.md](DOCUMENTATION_AUDIT.md).

The November 21 short-help pilot combines bare, --help, and -h observations for eight named runtime formats. MATCHED_RUNTIME_RESPONSES requires the observed output for each invocation. See the [current metrics and remaining cases](PROJECT_HANDOFF.md#current-verified-scope).

VERIFIED_SILENT_RUNTIME requires completed silent probes and an exact command-specific control observation. The remote shell reports Boolean statuses explicitly so legacy ADB exit propagation cannot mask false results. The selected corpus now has 192 nonempty documents, 99 zero-byte documents, zero unresolved cases, and one execution failure.
