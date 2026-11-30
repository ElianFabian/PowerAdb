# Generation classification review

November 12, 2026. This reviews the classifier and saved pilot captures. Proposed refinements remain unimplemented unless explicitly marked below. The original analysis changed no observations and ran no devices/models. The later [registered/no-output policy](REGISTERED_NO_OUTPUT_REVIEW.md) and [functioning ls/ps policy](FUNCTIONING_NO_HELP_REVIEW.md) are implemented and revalidated offline.

## Findings from saved observations

The [machine-readable review](../../.raw-adb-help/legacy-metadata/classification-review-2026-11-12.json) covers **171 capture references** from the 123 command/API results before the later full `svc` / sampled `cmd` follow-up. Attempt classifications are 103 `HELP`, 29 `DATA`, three `EMPTY`, and 36 `UNKNOWN`; 134 attempts have no recorded diagnostics. These are attempt counts, not additional unresolved commands. A bare probe can be unknown even when a later help probe succeeds. [The follow-up review](SVC_CMD_PILOT_REVIEW.md) records the latest cumulative results and additional native examples.

| Observed gap | References | Examples | Useful refinement |
| --- | ---: | --- | --- |
| Known inventory attempts retain generic assessment labels | 7 | Five `cmd`/`dumpsys` LIST attempts are `DATA`; two `toybox` LIST attempts are `UNKNOWN` | Use the existing special-family rule and extractor result; no family rediscovery is needed |
| Resource permission errors lack a diagnostic | 5 | Bare `du` on all three APIs; `ls` and `toybox ls` on API 24 | Record permission denial and distinguish resource scope from complete invocation denial |
| Argument errors lack a diagnostic | 2 | API 35 `grep: no REGEX`; `nc: bad argument count (see "nc --help")` | Extend operand/argument diagnostics; preserve help references without accepting them as help |
| Recognizable runtime formats remain unknown | 4 | `procrank` on 19/35; old `top` and `logcat` on 19 | Contextual resource-table/log signatures with positive and negative fixtures |
| Completed file listings remain unknown | 3 | `ls` on 19/35; `toybox ls` on 35 | Contextual file-list recognition; a generic list of words is insufficient |
| Interactive and streaming evidence is flattened into `DATA` | 2 | SQLite prompt and tcpdump listening banner on API 19 | Persist invocation-specific behavior hints, independent of output completeness |

Rows overlap. The seven LIST attempts were successfully handled by family discovery despite their generic assessment labels. These commands are already known special families; the generic labels do not mean their inventory mechanism is unknown. A clearer report may expose existing rule/extractor context, but this does not require a new discovery heuristic or command category. The report retains source paths/hashes and short prefixes; original files remain ignored by Git.

## Known special families: use the registry first

[AdbGenerationRules.json](../../config/AdbGenerationRules.json) already stores special-family knowledge through `discoveryType`, `extractor`, concrete help/list arguments, API intervals, and child-help templates. There is no need for a second special-command file or a redundant `isSpecial` flag.

| Known family | Strategy and extractor | Parent help probe | Name source | Prepared child help |
| --- | --- | --- | --- | --- |
| `cmd` | `DIRECT_LIST` / `Cmd` | `shell cmd` | `shell cmd -l` | `shell cmd <name> help` |
| `toybox` | `DIRECT_LIST` / `Toybox` | `shell toybox --help` | `shell toybox` | `shell toybox --help <name>` |
| `svc` | `DOC_PARSED` / `Svc` | `shell svc help` | Names parsed from the help's command section | `shell svc help <name>` |
| `dumpsys` | `DIRECT_LIST` / `Dumpsys` | `shell dumpsys --help` | Configured `shell dumpsys -l` where enabled | No generic child-help template |

These are configured mechanisms, not a guarantee that every invocation works on every image/API. Apply the rule's API interval and keep native evidence. Extract actual names per API/build instead of hardcoding one list. `svc` is special even though it has no separate list query; `DOC_PARSED` is the explicit known strategy.

Resolve known families from the registry before generic interpretation. `UNKNOWN` in a low-level bare-help assessment does not erase the known family, make it a generic command, or call for AI to rediscover its strategy. Genuine extraction failure still retains evidence for review. Family-level configuration and observed help availability remain separate.

## Subcommand review persistence already exists

Both configured-family extraction and general help heuristics persist eligible independent-help candidates. Full observations and manual decisions live in `metadata/api-<api>.json`, under the parent's `candidates`. The derived [subcommand-review.json](../../.raw-adb-help/legacy-metadata/subcommand-review.json) lists pending eligible observations and points back with `metadataFile`, `command`, and `candidateId`. It is a review document, not a query registry.

Records retain name, API/build, HELP/LIST source, source arguments, evidence, capture reference, independent-help evidence, review decision, and queried help status. A name mentioned as an ordinary action is still insufficient; the independent-help requirement is unchanged. Save manual review decisions in the per-API record and regenerate the index. Pending/approved review does not automatically select queries.

At this classification review, the index was checked against all **728** full records: 364 `toybox` LIST observations, 350 `cmd` LIST observations, 13 `svc` HELP observations, and one `cmd notification` HELP observation. These counts include separate API/build observations, not 728 distinct names or verified help pages. The general inline-help heuristic already contributes the `cmd notification` observation; this persistence is not limited to the known family lists. The subsequent `svc`/`cmd` follow-up verified the `svc` children and excluded seven missing-implementation `cmd` candidates, leaving 721 pending observations; verified help and formal review remain separate.

## Keep independent dimensions

The current system already separates command `status`, `contentKind`, diagnostics, `stopReason`, discovery strategy, and candidate review. Preserve that separation rather than introducing a final state for every combination.

| Dimension | Question | Current or proposed treatment |
| --- | --- | --- |
| Command result | Was acceptable help obtained, or what observation explains its absence? | Current final states: `VALID`, `VALID_WITH_DIAGNOSTICS`, `VALID_NO_HELP`, `REGISTERED_NO_OUTPUT`, `MISSING_IMPLEMENTATION`, `NOT_FOUND`, `EXECUTION_FAILED`, `UNRESOLVED`, `SKIPPED` |
| Query role | Was this a help attempt or an inventory query? | Preserve actual HELP/LIST role and arguments; equal arguments do not imply equal roles |
| Content | What was observed? | Current generic output: `HELP`, `DATA`, `EMPTY`, `UNKNOWN`; interpret known inventories using registry/role/extractor context, optionally exposing that context in reports |
| Diagnostic | What warning/rejection/failure was actually observed? | Retain typed diagnostics and their original lines; add missing patterns/scope, not blanket error removal |
| Capture | Did observation reach completion? | Keep existing timeout, incomplete flag, sample decision, byte count, and stopping reason |
| Invocation behavior | Does the evidence suggest an interactive session, stream, or operation? | Optional recorded hints with evidence and scope; do not label an entire binary from one invocation |

For example, a complete HELP result can coexist with `SWITCH_REJECTED`; it remains useful rejected-switch help. A DATA prefix can be intentionally incomplete without proving that the command streams forever. A resource error can coexist with valid data, while a complete invocation denial provides no such functionality evidence.

## Minimal additions worth implementing first

### 1. Preserve existing special-family handling

`COMMAND_LIST` appears in the specification but is not returned by `Get-AdbGenerationAssessment`. The configured family extractor already supplies that interpretation separately. The earlier suggestion to treat `toybox` as a missing generic category was misleading: it is known, configured, and parsed. Optional report annotation should expose that existing knowledge rather than add a new discovery requirement.

Require the configured LIST invocation, a valid completed capture, and successful family parsing. Record parse coverage separately. An inventory proves the list mechanism worked; it does not prove every child has help or automatically make the parent a no-help command. Bare HELP and LIST captures of `toybox` must retain separate provenance.

### 2. Diagnostic coverage and scope

Reuse `MISSING_OPERAND` where the invocation and message establish a missing required operand. An argument-count error may need a more general reason; do not infer the wrong switch from every usage error. A message pointing to `--help` is a **help reference**, not the requested help body and not evidence that the suggested invocation has been tested.

Extend permission detection to anchored native formats such as `du: <path>: Permission denied`. Preserve command/path context and distinguish `RESOURCE`, `INVOCATION`, and unresolved scope. Blindly marking any resource-denial line as complete command failure would discard useful partial data. Conversely, partial data with resource errors must not automatically become confirmed no-help.

### 3. Runtime subtypes and review reasons

Keep the broad `DATA` category, with optional evidence-backed features for properties, file lists, resource tables, and log records. Add only signatures justified by known contexts/structure. In particular, arbitrary words cannot prove a file listing; headers without records cannot prove a successful runtime query.

Implemented since this analysis: known ls contexts recognize coherent file-list rows as `DATA`. Configured ls/ps policies combine positive filenames/process rows with completed evaluated non-help queries, yielding `VALID_NO_HELP`. Intentional positive runtime samples can establish functionality; a negative prefix alone still cannot establish no help. A ps header-only help response is meaningful only with independent functioning evidence. These resolve the former three pending cases without new device queries; broader runtime formats/review annotations remain future refinements.

Attach a reason to unresolved review, such as unrecognized format, header without records, data sample only, incomplete help, or help mixed with runtime output. Reuse existing diagnostics/stopping reasons where they already express this. This would explain the remaining `ls`/`ps` cases without forcing a no-help conclusion.

### 4. Invocation behavior hints

Persist interactive/streaming hints that the executor already recognizes internally. SQLite's prompt and tcpdump's listening banner justify different hints. Bound them to arguments, API/build, and the observed text. `ps` cut at 1000 characters is not automatically a streaming command; `top --help` is not the behavior of bare `top`.

Known operational exclusions already belong in the registry. Record those reasons per probe; an excluded bare invocation can still have valid explicit help. A prompt containing `.help` must not trigger automatic interactive input or create a child-help candidate.

## Categories already covered

`REGISTERED_NO_OUTPUT` is now implemented for known `cmd` services with verified registration and complete silent exit-zero bare/prepared-help responses. It separates observed silence from functioning/no-help, missing implementation, and unexplained output. Two API 24 services moved from unresolved to this category; they have zero-byte documents, separate metrics, and no longer need independent-help verification. No-op behavior is not inferred. The current queue is 719 entries. See [the evidence, tests, and replay](REGISTERED_NO_OUTPUT_REVIEW.md).

Do not add duplicate final states for timeout, binary output, output limit, cached result, switch rejection, warnings, or pending review. Existing capture fields, diagnostics, cache provenance, and candidate review states already represent them. Short usage and detailed help can both satisfy `HELP`; a minimal banner does not need to be rejected merely because it is short.

Keep `NOT_FOUND` qualified when the shell says “inaccessible or not found.” Inventory membership does not settle availability. Do not add API-unsupported, root-required, missing-dependency, or discontinued classifications based on a guess. Those require explicit observations/fixtures before new reasons or policies are adopted.

ANSI control sequences, logger prefixes, and mixed help/data are presentation/diagnostic features rather than new command availability states. Preserve originals; recognized wrappers may be normalized only under documented rules.

## Implementation sequence

1. Keep `cmd`, `toybox`, `svc`, and other configured special families on their existing registry strategies. Preserve their fixtures as regression coverage; do not rediscover their mechanisms through generic heuristics or AI.
2. Build replay fixtures for resource permissions and argument errors, including negative help-description examples. Add narrow diagnostic patterns first; keep final command outcomes unchanged unless new evidence justifies a reviewed correction.
3. Add justified runtime signatures/review reasons to explain the three pending command results. Recognizing runtime data alone must not promote incomplete samples to confirmed no-help.
4. Persist behavior hints only where they explain a capture decision. Verify cache invalidation and provenance when changing assessment fields.
5. Replay the saved pilot and verify help retention, zero-byte semantics, queue eligibility, and metrics before considering more device queries.

This is an offline-first refinement of generation. It does not start semantic diff processing or authorize the pending child queue to execute.

Review validation checked all 23 finding references across overlapping groups against original capture hashes, arguments, assessment labels, and recorded prefixes. Classification totals reconcile to 171 references. Local documentation links and changed-document whitespace checks passed.
