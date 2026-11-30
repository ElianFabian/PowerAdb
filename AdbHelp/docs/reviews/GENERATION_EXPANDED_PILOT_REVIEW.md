# Expanded generation pilot review

Historical expansion report. For current cumulative counts and subsequent policy changes, use [SAMPLED_DISCOVERY_REVIEW.md](SAMPLED_DISCOVERY_REVIEW.md). Linked per-API metadata reflects later reruns; the dated review record preserves this batch's results.

November 12, 2026. Thirty additional commands were queried on API 19, 24, and 35: 90 combinations. The reviewed outcome is **72 help documents, 17 zero-byte documents, and one unresolved case**, with no blocked or timed-out help queries. Discovered children were not executed and range processing did not start.

The trial exposed errors in queries, classification, and cleanup. Fixes were checked with new queries and offline replay of originals. The [review record](../../.raw-adb-help/legacy-metadata/expanded-pilot-review-2026-11-12.json) retains per-case state, switch, size, hash, capture references, source runs, and review notes. Script completion alone was not considered validation.

## Selection and outcomes

Selection used actual `/system/bin` and `/system/xbin` inventories. API 19 has 164 `bin` names and 32 `xbin` names. API 24 yielded 213 readable `bin` names with 46 permission errors, and two `xbin` names. API 35 yielded 407 `bin` names; this image has no `xbin` directory. Partial inventories preserve complete error rows without tokenizing their words into commands.

Eight tools were selected from `xbin`: `sqlite3`, `dexdump`, `dexlist`, `strace`, `tcpdump`, `nc`, `procrank`, and `showmap`. Locations/availability change across builds. Queries resolve names through PATH; absence from these two inventories does not prove a command cannot run elsewhere.

Legend: **H** help; **HD** help after diagnostic separation; **NH** functioning with no help obtained through evaluated queries; **NF** shell reports not found/inaccessible; **?** insufficient evidence. NH/NF create zero-byte files; ? creates no document.

| Command | API 19 | API 24 | API 35 |
| --- | --- | --- | --- |
| am | HD | H | H |
| pm | HD | H | H |
| wm | HD | H | H |
| settings | HD | H | H |
| ime | HD | H | H |
| bmgr | HD | H | H |
| appops | NF | H | H |
| dpm | NF | H | H |
| sm | NF | H | H |
| logcat | H | H | H |
| screencap | H | H | H |
| screenrecord | H | H | H |
| getprop | NH | H | H |
| ps | NH | NH | H |
| top | H | H | H |
| df | NH | H | H |
| du | HD | H | H |
| ls | ? | H | H |
| id | NH | H | H |
| grep | H | H | H |
| ip | H | H | H |
| ping | H | H | H |
| sqlite3 | H | H | NF |
| dexdump | HD | HD | HD |
| dexlist | NF | HD | HD |
| strace | H | NF | NF |
| tcpdump | H | NF | NF |
| nc | H | NF | H |
| procrank | H | NF | H |
| showmap | H | NF | H |

API 19 has 21 help documents, eight empty files, and one unresolved case. API 24 has 24 help documents and six empty files. API 35 has 27 help documents and three empty files. The 17 empty files represent five NH and twelve NF outcomes, distinct from the unresolved case.

## Findings and corrections

1. **`top -h` changes meaning.** On API 19/24 it prints help; on 35 it enables usage graphs. The original capture contained terminal controls and runtime data and was not accepted as help. The modern rule uses only `--help`, whose document explicitly describes `-h`. The runtime command returned control, but that did not make it a correct help query.
2. **Headers alone do not establish functionality.** API 19 `df --help` prints a header and `--help: No such file or directory`. API 19 `ps --help` prints only a header; API 24 responds `bad pid '--help'`. Explicitly configured bare read-only queries produced actual data rows. Only those support NH. Error attempts stay in captures, not in empty documents.
3. **Old `getprop`/`id` return data.** API 19 `getprop --help` returns an empty line; the separate bare read-only query establishes functionality. `id --help` returns UID/GID. Neither is stored as help. An isolated empty response still does not establish success.
4. **Help with rejected arguments.** Several old Java tools print help plus `unknown command 'help'`. Explicit bare alternatives were added to the reviewed rules, preferring clean help. API 19 linker warnings remain captured and are separated from documents. API 19 `du` still provides help after rejecting `--help`, recorded as HD with `switchAccepted: false`.
5. **Modern `ime` heading.** API 35 `ime <command>:` is valid help recognized by a specific pattern. The placeholder does not create a child-help observation.
6. **DEX tools.** `dexdump -h` selects DEX file-header output, not help. Bare invocation prints syntax with a missing-file diagnostic; `dexlist` follows the same prepared mechanism. API 35 wraps lines in Android logger timestamps/PIDs/source locations. Remove only this configured wrapper, record `normalizationSteps`, and separate the initial diagnostic while preserving original text/hash. A specific pattern recognizes brief `dexlist` syntax.
7. **`showmap` also varies.** The old tool rejects `-h` but prints help; bare invocation gives clean help. Modern `-h` is clean while bare invocation adds a missing-PID diagnostic. Both mechanisms were queried/reviewed, selecting each API's clean alternative.
8. **Valid inventory names.** Preserve `check-lost+found` and the literal `[` applet. Recording them does not authorize queries or make them subcommands.
9. **Inventory and executability differ.** API 35 lists `tcpdump` in `bin`, but the shell returns `inaccessible or not found`, exit 127. NF preserves that ambiguity rather than claiming the file is absent. Actual output is retained in the capture/log.

API 19 `ls` remains **UNRESOLVED**: `--help` is rejected without help. The pilot neither tried `-h` indiscriminately nor inferred that every possible help mechanism was absent. Its `hasHelp` and `document` are null, and the capture remains available. Its mechanism is an explicit follow-up item.

## Logs and execution

The exporter now writes `.raw-adb-help/runs/<run-id>/events.jsonl`. Each query has start/end events with arguments, merged remote output, local stderr, code, duration, timeout, and incompleteness. Owned-emulator stdout/stderr logs are separated by run and API rather than overwritten on repetition.

Events, outputs, and startup/shutdown messages were manually reviewed. Two operational incidents remain recorded:

- Restricted attempt `20261112T123742234Z-67e1c69f` could not create Android-profile locks or start ADB. It was interrupted before boot and retried with SDK permissions.
- Run `20261112T123822607Z-4fadc2aa` completed API 19 but could not start API 24 because Android Studio already owned that AVD. One boot-check query timed out; it was not a help query. Failure/cleanup logs remain. The unrelated instance was not closed.

Final runs:

- [API 24](../../.raw-adb-help/runs/20261112T124403830Z-f11a3af4/events.jsonl): attached with `-ExistingSerial emulator-5554`, verified name/API/fingerprint, completed with `RUN_COMPLETED`, and left the instance running. This run has no startup logs for an emulator it did not start.
- [API 19 and 35](../../.raw-adb-help/runs/20261112T124438451Z-d11650f6/events.jsonl): started sequentially on `emulator-5580`, closed both instances, released 5580/5581, and ended with `RUN_COMPLETED`.

These final runs contain 142 queries including boot, identity, inventories, and shutdown. Every start has a completion, with no timeouts or incomplete captures. Nonfatal emulator configuration/shutdown warnings were retained. Final API 35 stderr contains only `pc_memory_init: above 4g size: 40000000`.

Clean API 24/35 `showmap -h` captures came from earlier recorded passes and were reused when evaluating final rules. Each capture retains `sourceRun` and `sourceTimestamp`. The review record distinguishes final execution runs from additional capture sources. Later replay invoked no ADB queries.

At completion only preexisting API 24 `emulator-5554` remained. No owned emulator instance or listener on 5580/5581 remained.

## Documents and JSON validation

Manual review covered classification, selected invocations, help headings/tails, diagnostics, and empty/unresolved cases. Outputs responsible for fixes were read completely; long documents also underwent complete-content correspondence checks against selected captures.

Integrity checking covered all **118 accumulated results**: 146 referenced captures and 117 documents including empty files. It found no unexplained content changes. Every nonblank document line matches the original after removing only recorded diagnostics and documented DEX prefixes. Checks included hashes, UTF-8 without BOM, LF endings, absence of terminal controls in documents, and cache behavior. Only unresolved API 19 `ls` has no document.

The 90 new results reference 108 captures. Metadata distinguishes empty `helpSwitch` from null, `switchAccepted` from `hasHelp`, an empty document from a missing one, and command state from child-review state. No ordinary actions without independent help were added: the queue retains the initial pilot's 728 eligible observations.

All 108 new references match their original logged query: arguments, output, local stderr, code, duration, and capture conditions. Every pending candidate was checked for eligibility/name, source hash, and exact evidence line.

All **125 regression checks** pass in Windows PowerShell 5.1 and PowerShell 7. They include real new edge-case captures, bounded return of a blocked local process, and JSONL logs with Unicode/multiline output. Offline checks never start emulators.

Raw logs/documents remain ignored by Git under `.raw-adb-help`. Reports, rules, metadata, and fixtures stay in the project. Coverage supports the executed cases. Resolve API 19 `ls` and review independent-child-help mechanisms before further expansion.
