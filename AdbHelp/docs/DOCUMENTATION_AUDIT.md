# AdbHelp documentation and implementation audit

November 12, 2026. Scope: reconcile existing generation/processing documents with current generation code, rules, tests, and saved pilot observations. This audit changes documentation only; it does not start emulators, make model requests, regenerate observations, or complete processing.

This is a record of the November 12 audit. The [current script inventory](METADATA_POLICY.md#current-script-inventory) reflects the later workflow, including retirement of the legacy processor, importer, and filename scanner.

## Documents reviewed and authority

Reviewed `README.md`, the original export/processing guide, `PROJECT_KNOWLEDGE.md`, `PROJECT_HANDOFF.md`, both local task/walkthrough artifacts, all three root `.artifacts/3f9bf471-a2d0-49b2-a657-a22e6efc409e/` records, `GENERATION_SPEC.md`, and the three pilot/discovery reports. Compared their requirements with the exporter, generation module/rules, legacy helpers, processing prototype, auxiliary import/scanner, tests, and metadata schemas.

Current authority is [GENERATION_SPEC.md](GENERATION_SPEC.md). [PROJECT_KNOWLEDGE.md](PROJECT_KNOWLEDGE.md) describes maintenance rules; [PROJECT_HANDOFF.md](PROJECT_HANDOFF.md) describes status/next steps. The [workflow guide](Export%20and%20processing%20adb%20help%20guide.md) retains the two-phase intent. [PROCESSING_DESIGN.md](PROCESSING_DESIGN.md) preserves the later-phase contract without presenting it as implemented.

The six replaced documents have byte-for-byte [historical snapshots and a hash manifest](history/2026-11-12-before-audit/README.md). Root artifact bodies remain historical with explicit supersession notes. Initial and expanded pilot reports retain their original observations and link to the current review.

## Corrections to obsolete instructions

| Earlier claim | Finding and correction |
| --- | --- |
| One `AdbHelpMetadata.json` is mandatory and integrated in both scripts | Neither current script uses it. Generation separates JSON rules, per-API results, and probe decisions. The processor refers to `metadata/processing-cache.json`. Removed active consolidated-schema instructions. |
| `AdbCommands.json`, `AdbCmdCommands.json`, or `AdbHelpAiCache.json` are current persistence targets | They are not used by current generation. Root artifacts now identify these as earlier designs. |
| Always probe `--help`, `-h`, `help`, then bare invocation | Superseded by the user's automatic-bare requirement, sampled execution/cache, operational exclusions, and command/API-specific fallbacks. No universal `-h`. |
| Empty/non-help output means a functioning command with no help | Insufficient evidence. Distinct no-help, missing, unavailable, unresolved, and failure states are retained; only confirmed terminal no-help/unavailability states get zero-byte files. |
| Every file ends in one newline | Applies to nonempty normalized help. Confirmed empty documents contain zero bytes, with no BOM/newline. |
| AI head/tail inspection and automatic suggested-switch execution are complete | Current generation is deterministic and inspects full captures. Optional AI remains deferred; old completion claims are historical. |
| Always purge option/binder errors | Only recognized separable diagnostics are removed; interior/unknown errors remain reviewable. Actual rejection and invocation are retained. |
| No parent help means no children; every list entry should be probed | Parent help and list discovery are independent. Only independent-help evidence creates eligible candidates; querying requires explicit selection and a prepared template. |
| `svc` has a dedicated list switch | Its names come from help; its child-help template differs from `cmd`/`toybox` inventories. |
| Ollama must parse AVD names; `sdk_full` is a decimal API | Local INI/image properties drive selection. Runtime SDK major/minor, AVD name, and fingerprint are verified. Minor API live validation remains pending. |
| `adb shell /system/bin` lists commands; discard every name containing `[` | Use `ls`; filter complete error rows. Valid `[` and `+` inventory names are preserved, without automatically executing them. |
| `-MinApi`/`-MaxApi` alone runs the full range | They intersect default `-ApiLevels 19,24,35`. Planning is default; explicit execution is separate. Corrected selection examples and noted that inventories are not automatic all-binary sweeps. |
| `-SaveBaseline`/`-MetadataPath` are processor parameters | Neither is declared by the current prototype. Removed runnable examples that use them. |
| APIs 16–37.1, data dumps, intent specs, emulator help, and range processing are completed | Only selected generation cases on 19/24/35 are validated. Separate deferred work is listed explicitly. |
| Not-found, crash, permission error, and missing implementation share `~` | Generation states distinguish them. Final processing symbols need a reviewed mapping; old conflation is obsolete. |
| Temperature zero gives deterministic, instant future model runs | Persistence supplies repeatable decisions. Model/prompt/context invalidation and measured cost are later-phase requirements. |
| Sampled discovery still needs implementation | It is implemented with a separate cache. Corrected the stale sentence in the current specification itself. |

## Retained generation requirements and implementation evidence

“Implemented” below means the named code path exists and has applicable saved/offline evidence. It does not establish universal Android/API coverage.

| Requirement | Implementation inspected | Evidence and limits |
| --- | --- | --- |
| Plan before native work | [Exporter](../scripts/Export-RawAdbData.ps1): `Execute`/`WhatIf` branch | Planning regression blocks device calls; default four commands and three APIs are explicit. |
| Local AVD discovery and runtime identity | [Module](../scripts/AdbHelp.Generation.psm1): `Get-AdbGenerationAvd`; exporter identity checks | INI/config/image API, runtime name/SDK major/minor/fingerprint. Integer APIs tested live; minor APIs pending. |
| Serial, sequential lifecycle, ownership, timeouts | Exporter lifecycle; module `Invoke-GenerationProcess` | Pilot run logs and offline local-process timeout checks. Forced host interruption/remote process cleanup is not guaranteed by client bounds. |
| Preserve partial inventories and diagnostics | `Get-AdbGenerationBinaryInventory`; exporter inventory capture | API 24 permission rows and missing API 35 xbin are recorded. Inventories do not cover all PATH locations. |
| Bare discovery, exceptions, configurable sample/budget | Rules `bareDiscovery`; `Invoke-AdbGenerationEntry`/`Invoke-AdbGenerationDiscoveryProbe` | Incremental reader and discovery fixtures; short SQLite/tcpdump banners handled early. Resource bounds do not isolate command effects. |
| Avoid universal switches | Rules `helpProbes`/`childHelpTemplate` and API intervals | `top`, `dexdump`, `cmd`, `toybox`, `svc`, and `content` cases. Selected children also use automatic bare consideration with leaf exclusions. |
| Capture stderr help without deadlock | `Invoke-AdbGenerationProbe`/`Invoke-GenerationProcess` | Remote `2>&1`, concurrent local reads, closed stdin, original local stderr retained; local-process and pilot cases. |
| Separate help/data and diagnostics | `Get-AdbGenerationAssessment` | Inherited runtime signatures, full-document diagnostics, bare `cmd`, content trailers, DEX wrappers, negative fixtures. Unknown formats need review. |
| Normalize conservatively | `ConvertTo-GenerationLineEndings`, assessment, text writer | Legacy newlines, indentation, blank-line policy, UTF-8/no BOM, idempotence/source-line checks. |
| Save confirmed empty files; retain uncertainty | `Save-AdbGenerationResult` | Zero-byte path/hash for no-help/missing/not-found; unresolved/failure has no normalized document. Current `getprop` policy preserves its evidence. |
| Resume safely with JSON | `Test-AdbGenerationCache`; discovery cache; JSON writer | Context and capture/document hashes checked; transient failures not reused. Whole-case reuse and probe decisions remain distinct. |
| Retain existing independent-help heuristics | Legacy `Get-AdbSubcommandsFromHelp`/`Get-AdbCommandSwitches`; current `Find-AdbGenerationSubcommands` | Global/inline/configured mechanisms retained deterministically. `<command>` and ordinary actions do not create pending help. |
| Support help/list discovery and safe child traversal | `Find-AdbGenerationSubcommands`; registry; exporter child loop | `svc` help parsing, `cmd`/`toybox` lists, depth/visited/explicit filters. No generic per-service help assumption for `dumpsys`. |
| Preserve candidate provenance/manual review | `Save-AdbGenerationResult`/`Update-AdbGenerationReviewIndex` | HELP/LIST role and arguments, source hashes/lines, review decisions independent of help status; pending index is derived. |
| English source/docs and PS 5.1 generation compatibility | Current generator/rules/specification and offline suites | Native output remains verbatim; legacy/auxiliary scripts are outside the validated compatibility claim. |
| Pilot, manual review, and useful metrics | Three review reports; `Get-AdbGenerationSummary`; run events | Selected-case denominator, retained-known-help baseline, cache counts, raw/help/JSON/log comparison. No expected-help total is invented for all binaries. |

Relevant checks are [Test-AdbGeneration.ps1](../tests/Test-AdbGeneration.ps1), [Test-AdbDiscovery.ps1](../tests/Test-AdbDiscovery.ps1), and [Test-AdbGenerationArtifacts.ps1](../tests/Test-AdbGenerationArtifacts.ps1). The last is tied to the saved API 19/24/35 pilot and its dated baseline, not a general all-API certification tool.

## Valid requirements still pending

| Requirement | Actual status and next dependency |
| --- | --- |
| All intended commands/APIs 16–37.1 | Wider staged collection and manual validation needed. Existing API 16/18/21/22 JSON is legacy data, including unreliable extraction; it has not been migrated or promoted to trusted results. |
| Resolve incomplete discovery | Three current unresolved cases: `ls` API 19 and `ps` API 19/24. Keep samples and uncertainty until a justified policy or complete observation exists. |
| Verify additional independent child help | 728 eligible pending observations retain provenance; they are not verified pages or an authorized execution batch. |
| Device-state export | Separate JSON exists; current exporter does not execute its query registry or implement its full directory/`latest` contract. |
| Intent and emulator-console references | Not integrated. Need dedicated extraction and provenance; no `emu kill` help query. |
| Semantic comparison, API merging, reference generation | Prototype requires migration to the [processing contract](PROCESSING_DESIGN.md). Its identical-input branch can bridge gaps, filename grouping loses namespaces, and it does not read generation states. |
| Reliable processor helpers | Static inspection found calls to `Test-IsHelpDoc`/`Test-HasCliError` without definitions under those names in the shared helper module. It also contains duplicate legacy function definitions. Isolated generation avoids these paths; processor repair remains necessary. |
| Provider/cache/schema support for AI | Current generation needs none. Prototype Ollama calls are not a completed provider-neutral implementation; no DeepSeek integration exists. Measure deduplicated diffs before choosing/paying for a provider. |
| Auxiliary tool compatibility | `Import-AdbHelp.ps1` does not create current capture/state metadata and uses `Set-Content -Encoding UTF8`; it is not the validated no-BOM generation writer on PS 5.1. `Scan-AdbHelpPatterns.ps1` uses PowerShell 7 syntax and classifies names, not semantic content. |

These gaps were not marked complete, silently removed from the intended scope, or fixed by changing generator behavior during a documentation task. Keep phase-two implementation separate from accepting phase one.

## Validation of this audit

Validation passed for 16 Markdown documents, 111 local links and one linked heading anchor, all six snapshot SHA-256 hashes, and eight executable script examples checked against PowerShell AST parameter declarations. Current API 19/24/35 schema versions and counts were read directly from per-API metadata and local normalized files; the pending index contains 728 observations. Historical run counts were preserved rather than rewritten into cumulative totals. `git diff --check` passed. Generation behavior is unchanged.

At audit time, the [sampled review](reviews/SAMPLED_DISCOVERY_REVIEW.md) was the cumulative reference: **123 cases, 103 nonempty documents, 17 zero-byte documents, three unresolved results, and zero lost baseline help**. The subsequent [svc/cmd follow-up](reviews/SVC_CMD_PILOT_REVIEW.md) expanded that collection, and [REGISTERED_NO_OUTPUT_REVIEW.md](reviews/REGISTERED_NO_OUTPUT_REVIEW.md) records the latest implemented category and cumulative metrics; the earlier audit counts remain historical. Normal per-run summaries describe only their selected scope; `metadata/generation-summary.json` can be overwritten by later runs/reviews. Raw files remain ignored by Git and must be available separately for artifact/probe-cache validation.
