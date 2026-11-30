# Registered commands with silent responses

This preserves the registered-silent classification stage. [FUNCTIONING_NO_HELP_REVIEW.md](FUNCTIONING_NO_HELP_REVIEW.md) records the subsequent resolution of legacy ls/ps and the latest cumulative metrics; the silent-state policy below remains implemented.

November 12, 2026. `REGISTERED_NO_OUTPUT` is implemented as a separate generation result. It describes a registered `cmd` service whose evaluated invocations complete successfully without output. It does not establish successful functionality, absence of side effects, or that every possible help mechanism is unavailable.

## Evidence required

The `cmd` family explicitly declares `silentChildPolicy: REGISTERED_NO_OUTPUT` in [AdbGenerationRules.json](../../config/AdbGenerationRules.json), rules version `2026-11-12.9`. It is not a universal rule for empty output.

To classify a child, the generator requires all of the following:

1. A hash-verified, complete, successful saved LIST capture of `shell cmd -l` on the selected API, with no local error or detected diagnostic.
2. The child's exact, case-sensitive name parsed from that inventory by the configured `Cmd` extractor.
3. A completed bare invocation and every prepared help invocation. At least one distinct prepared help query is required.
4. Exit code 0, empty/whitespace-only stdout and local stderr, no diagnostic, no timeout, and no truncation for every evaluated attempt.

An empty generic command remains unresolved without this evidence. A rejected switch, missing implementation, nonzero exit, nonempty unknown response, transport error, or incomplete capture cannot qualify. Actual help takes precedence. Only the configured `cmd` child policy currently uses this category.

## Result and persistence

- `status` is `REGISTERED_NO_OUTPUT`; `hasHelp` is false for the evaluated mechanisms. `helpSwitch` and `switchAccepted` remain null: silent exit-zero responses do not prove a switch was recognized.
- Save a **zero-byte document**, without a BOM or newline. Keep all original responses.
- `noOutputEvidence` records the policy, exact registered name, parent LIST capture path/hash, source arguments/hash/line/evidence, and checked invocations.
- Whole-case reuse checks the registration capture as well as query/document hashes and normal context versions. Missing, changed, wrong-role, or wrong-command registration evidence invalidates reuse.
- The child leaves the eligible help queue after the prepared mechanism was evaluated without help. Its observation history remains in per-API metadata.
- Summary field `registeredNoOutput` counts these cases separately from functioning/no-help, unavailable, failed, and unresolved commands. They also count toward zero-byte documents.

This category says “registered and silent under these queries,” not “the command does nothing.” A quiet operation could have internal effects. No operational arguments were executed to test that hypothesis.

## Applied cases and offline verification

The saved API 24 captures establish the category for:

| Command | Bare response | Prepared help response | Registration |
| --- | --- | --- | --- |
| `shell cmd media.extractor` | Complete, empty, exit 0 | `shell cmd media.extractor help`: complete, empty, exit 0 | Exact name in successful `cmd -l` |
| `shell cmd batteryproperties` | Complete, empty, exit 0 | `shell cmd batteryproperties help`: complete, empty, exit 0 | Exact name in successful `cmd -l` |

The [native fixture](../../tests/fixtures/api24-registered-no-output.json) preserves the actual pilot captures. [Test-AdbRegisteredNoOutput.ps1](../../tests/Test-AdbRegisteredNoOutput.ps1) adds 29 checks for these positives, missing/wrong inventory evidence, diagnostic/error/timeout/partial responses, real help with exit 255, zero-byte persistence, cache tampering, queue removal, and metrics.

Together with the existing suites, **193 offline checks pass in Windows PowerShell 5.1 and PowerShell 7**: 125 generation, 39 discovery, and 29 registered-no-output checks.

The [replay record](../../.raw-adb-help/legacy-metadata/registered-no-output-replay-2026-11-12.json) verifies all 142 current results with the current rules/classifier and saved native responses. Uncaptured queries abort replay. Every normalized document and unaffected availability/invocation result matched. Exactly the two declared transitions were permitted; all **113 help documents were preserved**. No native queries were executed.

Only after that comparison were observation context hashes updated, the two empty documents saved, parent child statuses updated, and the derived queue rebuilt. Entries record `revalidation.kind: OFFLINE_CAPTURE_REPLAY`; original native outputs, timings, and historical run logs remain intact. Per-probe decisions were replayed into the new version context to avoid unnecessary device rediscovery. Pre-change metadata snapshots are preserved locally under `.raw-adb-help/replays/registered-no-output-2026-11-12/before/`.

The [artifact audit](../../.raw-adb-help/legacy-metadata/registered-no-output-artifact-review-2026-11-12.json) passed for 142 results, 193 native-matched capture references, 139 documents, and 719 pending observations.

## Current cumulative metrics

| API | Cases | Help | Functioning / no help | Registered / no output | Unavailable | Zero-byte docs | Unresolved |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 19 | 39 | 29 | 4 | 0 | 4 | 8 | 2 |
| 24 | 52 | 39 | 0 | 2 | 10 | 12 | 1 |
| 35 | 51 | 45 | 0 | 0 | 6 | 6 | 0 |
| **Total** | **142** | **113** | **4** | **2** | **20** | **26** | **3** |

Zero-byte documents include functioning/no-help, registered/silent, missing implementation, and not-found results. Their metadata preserves those different reasons. Remaining unresolved cases are `shell ls` on API 19 and `shell ps` on APIs 19/24. The earlier [svc/cmd pilot report](SVC_CMD_PILOT_REVIEW.md) preserves the outcomes before this evidence-based category was introduced.
