# Functioning ls and ps without native help

Historical classification-stage review. The later [fifty-command pilot](FIFTY_COMMAND_PILOT_REVIEW.md) preserves these conclusions and adds new command cases; use it for current cumulative totals.

November 12, 2026. The three formerly unresolved cases now use the existing `VALID_NO_HELP` state: `shell ls` on API 19 and `shell ps` on APIs 19/24. They produce recognizable runtime output; the evaluated help query produces no help. No additional state or device run was needed.

## Native evidence and decision

| Case | Functioning evidence | Evaluated help result | Final state |
| --- | --- | --- | --- |
| ls / 19 | Complete, successful directory listing with distinct file/directory names | `ls --help`: `ls: Unknown option '--'. Aborting.` | `VALID_NO_HELP` |
| ps / 19 | Process-table header and actual process rows in an intentional bounded sample | `ps --help`: completed header without process rows | `VALID_NO_HELP` |
| ps / 24 | Process-table header and actual process rows in an intentional bounded sample | `ps --help`: `bad pid '--help'` | `VALID_NO_HELP` |

The sampled process tables establish positive functionality even though the reader deliberately stopped at its sample limit. A negative/truncated prefix alone still does not establish absence of help; the separate help query must complete and be assessed. A header without rows is not functioning evidence by itself, but can be a completed non-help response once the bare table independently proves functionality.

The conclusion is limited to the evaluated mechanism, currently `--help` for `ls`/`ps`. No untested switch is recorded as tried. Actual help on another supported API takes precedence.

## Implemented heuristic

[AdbGenerationRules.json](../../config/AdbGenerationRules.json), version `2026-11-12.10`, declares `functionalityEvidence: FILE_LIST` for `ls`, `PROCESS_TABLE` for `ps`, and `noHelpWhenSwitchesExhausted: ["--help"]`. This generalizes the existing getprop evidence/probe policy; getprop keeps its two required switches and existing policy identifier.

- Recognize a coherent file listing only in known `ls` contexts, with multiple distinct filename-shaped rows. Arbitrary word lists from unrelated commands remain unknown.
- Process evidence needs the expected header plus actual numeric process rows, not the header alone.
- Bare evidence must be a successful complete capture or an intentional `SAMPLE_DATA` stop, without timeout, observed diagnostics, local error, or recognized native error lines. Unknown samples, binary stops, and size-limit failures do not qualify.
- Every required help probe must complete. Recognized argument rejection, a verified non-help data response, a successful empty response, or the ps-specific header-only response can establish that the evaluated query produced no help. Unknown errors or extra unexplained lines prevent the conclusion.
- If genuine help appears, retain it. Complete native help still requires complete capture; the policy does not accept truncated help.

`noHelpEvidence` records `FUNCTIONING_COMMAND_HELP_EXHAUSTED`, the functioning output type/attempt, checked switches, each probe's outcome/attempt, and whether the functioning sample was partial. Save zero-byte normalized documents while retaining original data and diagnostics in captures.

## Validation and cache preservation

[The native fixture](../../tests/fixtures/functioning-no-help-native.json) and [Test-AdbFunctioningNoHelp.ps1](../../tests/Test-AdbFunctioningNoHelp.ps1) provide 56 checks for the three real cases and negative examples: missing/opaque runtime output, headers without records, native errors, timeout, output limit, unknown sampling, failed/incomplete/unknown help, extra errors, nonzero empty responses, and actual help taking precedence.

All **249 offline checks pass in Windows PowerShell 5.1 and PowerShell 7**: 125 generation, 39 discovery, 29 registered/no-output, and 56 functioning/no-help checks.

The [replay report](../../.raw-adb-help/legacy-metadata/functioning-no-help-replay-2026-11-12.json) re-evaluated all 142 current cases using saved native captures and current rules. Uncaptured queries abort replay. Exactly the three declared transitions were accepted; all 113 normalized help documents and unaffected final invocation/availability results matched. No native queries were executed.

After verification, per-API results/capture assessments, probe decisions, version contexts, and review index were rebuilt. Entries record `OFFLINE_CAPTURE_REPLAY`; original capture files and native logs remain available through replay provenance. Before-state metadata is preserved locally under `.raw-adb-help/replays/functioning-no-help-2026-11-12/before/`.

The [artifact audit](../../.raw-adb-help/legacy-metadata/functioning-no-help-artifact-review-2026-11-12.json) validates 142 results, 193 native-matched capture references, 142 documents, and 719 pending child-help observations. All 113 help texts remain unchanged. No unresolved selected command cases remain; unverified child observations and wider API/command coverage are separate work.

## Current cumulative metrics

| API | Cases | Help | Functioning / no help | Registered / no output | Unavailable | Zero-byte docs | Unresolved |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 19 | 39 | 29 | 6 | 0 | 4 | 10 | 0 |
| 24 | 52 | 39 | 1 | 2 | 10 | 13 | 0 |
| 35 | 51 | 45 | 0 | 0 | 6 | 6 | 0 |
| **Total** | **142** | **113** | **7** | **2** | **20** | **29** | **0** |

These totals cover the selected pilot builds and cases only. Historical stages remain in the [registered/no-output review](REGISTERED_NO_OUTPUT_REVIEW.md), [svc/cmd native pilot](SVC_CMD_PILOT_REVIEW.md), and [sampled-discovery review](SAMPLED_DISCOVERY_REVIEW.md).
