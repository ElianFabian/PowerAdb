# AdbHelp project handoff

Updated November 21, 2026. Read [PROJECT_KNOWLEDGE.md](PROJECT_KNOWLEDGE.md), [GENERATION_SPEC.md](GENERATION_SPEC.md), and [METADATA_POLICY.md](METADATA_POLICY.md) before changing the pipeline.

## Current verified scope

The [fifty-command review](reviews/FIFTY_COMMAND_PILOT_REVIEW.md) added 150 cases on API 19/24/35, retaining all 113 previous help hashes and adding 79. The [listed/not-found review](reviews/LISTED_NOT_FOUND_REVIEW.md) refines tcpdump's inventory contradiction and route's error. Generation remains separate from unfinished semantic processing.

| API | Cases | Help | Registered / no output | Zero-byte docs | Unresolved | Failed |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 19 | 89 | 35 | 0 | 53 | 0 | 1 |
| 24 | 102 | 72 | 2 | 30 | 0 | 0 |
| 35 | 101 | 85 | 0 | 16 | 0 | 0 |
| Total | 292 | 192 | 2 | 99 | 0 | 1 |

The silent-runtime pilot resolved the ten remaining cases. Route on API 19 is now an explicit execution failure, not an unresolved or missing command. API 35 tcpdump has `LISTED_NOT_FOUND` and verified inventory evidence; API 35 route remains ordinary not-found. Legacy ls/ps and all 13 svc child/API cases retain their conclusions. Unavailable commands and unresolved formats are included in the denominator; this is not all Android/API coverage.

## Implementation and storage

- `Export-RawAdbData.ps1` plans by default and executes only with `-Execute`; `AdbHelp.Generation.psm1` contains current generation logic.
- `AdbGenerationRules.json` declares probes, special families, extractors, templates, exceptions, and no-help policies. Generic selected root names use bare discovery and --help fallback.
- `metadata/api-19.json`, `api-24.json`, and `api-35.json` are authoritative schema-2 results and candidate decisions. API 16/18/21/22 JSON remains legacy experimental data.
- `metadata/discovery-api-<api>.json` contains context-sensitive probe decisions. Capture/document hashes and generator/rules/build/AVD context govern reuse.
- `metadata/subcommand-review.json` is a derived queue of 719 independent-help observations. Review decisions are separate from queried availability; the queue does not execute itself.
- `.raw-adb-help/<api>/` and `.raw-adb-help/runs/<run-id>/` contain ignored native/replayed captures, documents, events, and startup logs. Raw files are required for provenance audits/cache reuse.
- `metadata/fifty-command-selection-2026-11-12.json` defines the batch. The lean review JSON contains metrics, references, and specific unresolved reasons. Detailed command/capture data is not duplicated there.
- `metadata/generation-summary.json` is a replaceable summary with a source-review reference; its scope may be a selected native run or a cumulative validated snapshot.

## Latest validation and fixes

At the listed/not-found stage, 277 offline checks passed in PowerShell 5.1 and 7: 128 generation, 39 discovery, 29 registered/no-output, 56 functioning/no-help, five JSON persistence, 20 listed/not-found. That audit checked 292 results, 441 native-matched query captures, the inventory proof's native source, 270 documents, and 719 pending observations. That replay permitted exactly the two declared classification changes and preserves all 192 help texts, without native queries.

Nine API 24 bare help bodies included required-argument trailers. Anchored `ARGUMENT_REQUIRED` diagnostics now preserve originals, remove only known boundary rows, and permit clean --help alternatives; all nine were queried and saved cleanly. A Windows file-sharing replacement failure interrupted one API 35 run after data was saved. Its owned AVD closed; resumption reused 19 valid cases. JSON atomic replacement now has bounded retries and preserves old data on persistent failure.

Bare API 19 memtrack timed out once within its query limit; explicit help succeeded. This is recorded rather than hidden. API 19 false/test client codes differ from newer captures; client exit alone does not prove remote success. Owned API 19/35 instances closed with free ports; existing API 24 remains running and post-run checks found no leftover queried processes.

## Continue step by step

The [API 22 and 29 pilot](reviews/API_22_29_PILOT_REVIEW.md) verified 38 additional cases in a separate local root, with 18 nonempty help documents and zero unresolved results. Its review includes cache reuse, a child observation sample, and three offline diffs for the processing design.

The [API 25 and 33 pilot](reviews/API_25_33_PILOT_REVIEW.md) extended the selection to 30 commands per API. It verified 60 additional cases in a separate local root, with 43 nonempty help documents and zero unresolved results.

The [API 17 and 36.1 pilot](reviews/API_17_36_1_PILOT_REVIEW.md) added 78 cases and extended native verification to a minor SDK release. The API 17 follow-up recovered `mount` usage and classified the legacy `dumpsys` service-list response.

The [API 27, 31, and 37.1 pilot](reviews/API_27_31_37_1_PILOT_REVIEW.md) added 150 cases. It checked 50 commands per API, yielded 98 help documents, and verified a second minor SDK release.

The [API 16, 18, 23, and 36.0 pilot](reviews/API_16_18_23_36_PILOT_REVIEW.md) added 235 cases and 77 help documents. Legacy `md5` and `mount` probes accounted for five help documents recovered during the follow-up.

The [API 21, 26, 28, and 30 pilot](reviews/API_21_26_28_30_PILOT_REVIEW.md) added 278 cases and 125 help documents. The device-side stdin fix was verified on all nine affected API 23 commands.

The [API 32, 34, and 37.0 pilot](reviews/API_32_34_37_0_PILOT_REVIEW.md) added 240 cases and completed sampling across the 23 configured API levels. The binary inventories provide the starting point for expanding command coverage within each API.

The [inventory-directed pilot](reviews/INVENTORY_DIRECTED_PILOT_REVIEW.md) tested 105 installed command/API pairs that had no earlier direct observation. It recovered legacy `cat` and `dd` help and resolved all four remaining cases using native runtime controls.

The [child-help pilot](reviews/CHILD_HELP_PERMISSION_REVIEW.md) added 24 subcommand/API results. API 29 denied `cmd wifi help` to the standard shell. The opt-in root retry captured its privileged help and records the UID and evidence separately in the API JSON.

### Before the short-help pilot: 21 unresolved cases, November 21

All 42 capture references matched their hashes. Each case has a bare invocation and a `--help` invocation. None records a `-h` invocation. The following groups count command/API pairs.

| Cases | Observed output | Next classification check |
| ---: | --- | --- |
| 2 | API 19 `getenforce` prints `Disabled` twice. API 19 `uptime` prints three labeled durations twice. | Start with these short, complete outputs. Match the whole value or all three fields in command context. Exercise the remaining applicable help switch before caching a terminal no-help result. |
| 2 | API 19 `lsof` and `netstat` show headers and records. Bare samples stop at 1,000 characters. Explicit probes complete with tables. | Require a matching header and a data row. Keep a deliberate sample stop distinct from a successful complete invocation. |
| 2 | API 19 `timeinfo` prints four integers. API 19 `printenv` prints 15 variable assignments bare and nothing with `--help`. | Recognize each format only for its command. Keep environment values out of portable fixtures. |
| 5 | `echo` on all three APIs prints a newline bare and echoes `--help` literally. `realpath` on APIs 19 and 24 reports a shell syntax error bare and returns `//--help` with the switch. | Compare the output with the actual operand. Preserve each invocation's diagnostic separately from the conclusion about help availability. |
| 10 | `true`, `false`, and `test` are silent on all three APIs. API 19 `lsmod` is also silent. | Record silence separately from functionality. The API 19 ADB client returns zero even for bare `false`. A known-input control with a remote exit status would distinguish Boolean behavior. |

[Test-AdbPendingFormats.ps1](../tests/Test-AdbPendingFormats.ps1) replays 22 short native observations, including positive controls for API 24 `getenforce` and API 35 `realpath`. It checks whether each probe contains help and yields normalized text. It deliberately allows the command-level availability decision to evolve as evidence accumulates.

### Native short-help pilot, November 21

Run `20261121T162853591Z-a2b78be2` tried only the additional `-h` invocation for 11 command/API pairs. All probes completed within the timeout on matching builds. API 19 returned a SELinux mode, uptime fields, counters, file and socket tables, empty printenv output, a path ending in the flag, and a literal echo operand. API 24 realpath and echo and API 35 echo also returned the operand. The replay combined these captures with the previous bare and long-switch probes. Eleven results now have zero-byte documents and reusable `VALID_NO_HELP` decisions. All 192 nonempty documents retained their content. See [the run and audit references](../.raw-adb-help/legacy-metadata/short-help-review-2026-11-21.json).

### Silent-runtime pilot, November 21

The final pilot combined bare runs and both help switches with a command-specific runtime control. The Android shell reported 0 for `true`, 1 for `false`, and 1/0/1 for bare/equal/unequal `test`. API 19 reported client code zero even when the remote command returned 1. The first control used `printf`, which was unavailable on API 19. The final control uses `echo`. API 24 returned client code 255 with empty output for `false --help`, so this specific probe allows that code and still requires the separate runtime control. The API 19 control read an empty `/proc/modules`, consistent with `lsmod` producing no rows. All ten cases have `VALID_NO_HELP` and zero-byte documents. See [the run and audit references](../.raw-adb-help/legacy-metadata/silent-runtime-review-2026-11-21.json).

### Remaining work

1. Use the verified 292-case corpus as the baseline for additional generation coverage. Keep command-specific controls for known silent interfaces.
2. Review eligible child-help observations and broaden only an explicit selection. Known cmd/toybox/svc strategies already exist; they need no generic rediscovery.
3. Validate additional API levels/minors gradually. Current default APIs remain 19/24/35; MinApi/MaxApi intersect that selection. In a PowerShell session, `-ApiLevels @()` clears the explicit level filter. Inventory membership does not automatically select all binaries.
4. Once generation is accepted, migrate the old processor according to [PROCESSING_DESIGN.md](PROCESSING_DESIGN.md). Measure deduplicated diffs before choosing a provider or estimating cost.

Provider integration and full shell-inventory coverage remain pending. `Export-AdbDeviceData.ps1` writes raw device data separately and `Export-AdbIntentSpec.ps1` extracts the Intent reference offline. The current help processor consumes verified per-API states through `Invoke-AdbHelpProcessing.ps1`. See the [workflow and category mover](../README.md#process-saved-help).

Do not start devices for documentation work. Preserve unrelated workspace changes and reference-file deletions. Earlier stage counts remain in their dated reports and [historical snapshots](history/2026-11-12-before-audit/README.md).
