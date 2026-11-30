# Sampled discovery and cache validation

November 12, 2026.

Historical review before the full `svc` / sampled `cmd` follow-up. Its 123-case counts and 728-observation queue describe that stage. The latest cumulative collection and subsequent validation are in [SVC_CMD_PILOT_REVIEW.md](SVC_CMD_PILOT_REVIEW.md).

Sampled bare discovery and per-invocation caching are implemented. At this review, the validated collection had **103 nonempty help documents across 123 command/API cases**. All 98 previously accepted documents remained available. Five newly covered cases provided help: `service` on API 19/24/35, plus `svc power` and `svc usb` on API 19. These were added cases, not recovered help from previously confirmed no-help cases.

The [machine-readable review](../../.raw-adb-help/legacy-metadata/sampled-discovery-review-2026-11-12.json) contains results, baseline comparison, references, inventory coverage, cache proof, and review notes. Older pilot reports preserve their historical scope.

## Help coverage

| API | Selected cases | Nonempty help | Help / selected | Empty documents | Unresolved |
| --- | ---: | ---: | ---: | ---: | ---: |
| 19 | 37 | 27 | 72.97% | 8 | 2 |
| 24 | 43 | 36 | 83.72% | 6 | 1 |
| 35 | 43 | 40 | 93.02% | 3 | 0 |
| **Total** | **123** | **103** | **83.74%** | **17** | **3** |

Selected cases include roots and explicitly selected independent-help children. The denominator includes unavailable commands; it does not assume every binary should provide help. Previously accepted help supplies a measurable retention target: **98 expected, 98 retained, zero lost**.

The 17 empty files represent four functioning-command/no-help results and thirteen unavailable/missing-implementation results. They contain zero bytes, without BOM or newline. Unresolved cases have no document and are not disguised as confirmed no-help results.

The unresolved cases are `ps` and `ls` on API 19, and `ps` on API 24. Two previously empty results became unresolved because discovery deliberately retained only partial runtime data. Their cached decisions avoid repeated probing, but incomplete samples are not promoted to confirmed no-help documents. API 19 `ls` was already unresolved.

Filesystem inventory coverage is separate:

| API | Readable inventory names | Selected roots in those inventories | Inventory coverage |
| --- | ---: | ---: | ---: |
| 19 | 196 | 31 | 15.82% |
| 24 | 215 | 32 | 14.88% |
| 35 | 407 | 33 | 8.11% |

API 24's listing is partial because of 46 permission errors. API 35 has no `/system/xbin`, and some runnable tools resolve through other PATH locations. These counts are not a total of every possible command or a prediction of expected help. They expose the pilot's limited selection.

## Implemented behavior

- Automatically consider bare invocation before configured help queries. Explicitly selecting an unconfigured binary such as `service` creates a generic profile without a manual help-switch rule.
- Read an initial sample of at most 1000 characters by default. Recognized short streaming/interactive banners may stop earlier; ordinary finite short output reaches EOF.
- Continue the same process after a positive sample, then assess the complete document, including trailing/interior diagnostics.
- Read both streams incrementally with a combined retained-byte limit of 1 MiB by default. Close stdin and record timeouts, binary signals, and size limits explicitly.
- Preserve recorded operational exclusions, including wrapped applets. Keep reviewed explicit help mechanisms; do not invent a switch fallback for excluded unconfigured commands.
- Reuse complete command results by default. Cache per-invocation inconclusive and fixed-size-limit decisions without promoting them to complete help. Retry transient timeouts/execution failures.

`metadata/discovery-api-<api>.json` stores context, sample, decision, completeness, stop reason, and immutable capture path/hash. Context includes API/build, complete command/arguments, generator/rules/pattern versions, and time/size budgets. Context changes or missing/tampered captures invalidate reuse. Captures live under `.raw-adb-help/<api>/discovery-captures/`.

`-SkipExisting:$false` bypasses whole-command reuse while retaining probe decisions. `-RefreshDiscovery` forces fresh discovery. Per-run `summary.json` and `metadata/generation-summary.json` distinguish both cache layers.

## Live runs and cache proof

Final cold runs:

- [API 24](../../.raw-adb-help/runs/20261112T135314144Z-786918d4/events.jsonl), attached to verified preexisting `emulator-5554` and left running.
- [API 19 and 35](../../.raw-adb-help/runs/20261112T135622630Z-5afc40e5/events.jsonl), started sequentially and closed, releasing 5580/5581.

Final help queries had no timeouts. Intermediate testing found two ten-second waits on API 19: bare SQLite emitted a short interactive prompt and tcpdump emitted a short capture banner. Neither reached 1000 characters. The final reader recognizes those streaming banners early: SQLite stopped after 130 bytes and tcpdump after 149 bytes, in under a second. Their explicit help queries then produced complete documents. Finite short `df` output still reaches EOF.

The [warm API 24 rerun](../../.raw-adb-help/runs/20261112T140047400Z-83258f4c/events.jsonl) selected 37 roots:

| Metric | Result |
| --- | ---: |
| Whole-command results reused | 36 |
| Saved decisions reused for the remaining unresolved case | 2 |
| New help-query executions | **0** |
| Boot/identity/inventory verification queries | 7 |

The unresolved case remained unresolved. Caching did not turn it into success. Previously saved children remain in the cumulative collection even though the warm pass selected roots only.

Only the preexisting API 24 instance remained at completion. No owned emulator or listener on 5580/5581 remained. No shell-owned `top`, `sqlite3`, `tcpdump`, or `logcat` was left by these queries in the existing instance; its system-owned `logd` logcat process was retained.

## Artifact and regression validation

Validation checked **123 results, 171 referenced captures, 120 documents including empty files, and 728 pending child observations**. Every capture matches its native log by invocation, output, local error, and duration. Every nonblank help line matches the selected capture after only recorded diagnostic/logger-prefix removal. Hashes, UTF-8 without BOM, LF endings, final newlines, incomplete states, candidate roles, and evidence lines passed.

Two other issues were found and fixed:

1. Modern DEX logger prefixes consumed much of the initial sample. A `dexdump: [` syntax pattern recognizes documented help without increasing the sample budget or losing the complete document.
2. A bare HELP probe and a LIST query can have identical arguments, as with `toybox`. Persistence now matches both arguments and role, preventing candidates from referencing a truncated sample instead of the full inventory.

Manual review covered startup/shutdown logs, classifications, all five new help documents, DEX/interactive cases, unresolved outputs, JSON distinctions, and the warm-run event sequence. Nonfatal emulator warnings remain in their logs.

**164 offline regression checks** pass in PowerShell 5.1 and 7: 125 generation checks plus 39 discovery checks. They cover concurrency, exact/overflow byte budgets, binary output, UTF-8 boundaries, same-process continuation, trailing errors, EOF stdin, short streams, finite tables, invalidation/refresh, incomplete-decision reuse, exclusions, generic profiles, metrics, and LIST provenance.

Validate local saved artifacts without starting devices:

```powershell
.\AdbHelp\tests\Test-AdbGenerationArtifacts.ps1
```

Add `-NativeRunId` to check native-event correspondence. Raw logs/output remain ignored by Git; rules, tests, metadata, and reports remain in the project.


## getprop no-help policy update

The command rule now declares `noHelpWhenSwitchesExhausted: ["--help", "-h"]`. Recognized property output establishes functionality even when that sample was deliberately cut short. If both switches complete without help, the parent becomes `VALID_NO_HELP` and writes a zero-byte document. Metadata records `GETPROP_SWITCHES_EXHAUSTED`, the checked switches, and whether the property sample was partial. Timeouts, missing functionality evidence, and unknown errors do not satisfy the policy. Any actual help takes precedence.

On API 19 both switches returned only a line ending; the empty file was checked directly. API 35 help was verified live. The API 24 existing instance was no longer available, so its attach attempt was stopped before any help query and its complete saved native help was revalidated offline. Only getprop was queried again on devices; other results were revalidated from saved captures. Nonempty help remains 103; there are now 17 empty documents and three unresolved cases.
