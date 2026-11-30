# Fifty additional shell commands

Historical batch-stage report. The later [listed/not-found review](LISTED_NOT_FOUND_REVIEW.md) adds the listed-but-unavailable distinction and resolves route's API 19 response as execution failure; use that review for current classification totals.

November 12, 2026. Fifty previously uncollected root commands were selected from saved `/system/bin` and `/system/xbin` inventories and queried on APIs 19, 24, and 35: **150 new cases**. No discovered children were executed. The [selection JSON](../../.raw-adb-help/legacy-metadata/fifty-command-selection-2026-11-12.json) contains the exact names and references the existing baseline instead of copying it.

Six names came from API 19 xbin: `librank`, `procmem`, `memtrack`, `ksminfo`, `showslab`, and `timeinfo`. The other 44 are pathname, identity, system-information, table, text-processing, environment, and shell utilities. Names resolve through the shell/PATH, so inventory presence does not guarantee the same implementation or an invocable file on another API. Bare invocation and the existing generic `--help` fallback were used, with closed stdin and bounded capture. No universal `-h` was added.

## New batch results

| API | Cases | Help | Functioning / no help | Unavailable | Zero-byte docs | Unresolved |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 19 | 50 | 6 | 1 | 30 | 31 | 13 |
| 24 | 50 | 33 | 0 | 12 | 12 | 5 |
| 35 | 50 | 40 | 0 | 6 | 6 | 4 |
| **Total** | **150** | **79** | **1** | **48** | **49** | **22** |

The denominator includes unavailable and unresolved cases. API 19's limited executable set explains many not-found responses. Every selected case has a saved result; there are no final `EXECUTION_FAILED` cases, although one unsuccessful probe timed out and one run needed resumption after a file-write failure.

## Findings and corrections

**Required-argument diagnostics.** Nine API 24 bare invocations returned real usage followed by `Needs 1 argument` or `Needs -fcb`: `basename`, `dirname`, `readlink`, `stat`, `which`, `seq`, `printf`, `cut`, and `tr`. The original classifier treated the tail as clean help and stopped early. An anchored `ARGUMENT_REQUIRED` diagnostic now removes only that recognized boundary line, retains the original, and permits trying explicit help. All nine were queried again; their selected documents now come from clean `--help` responses. Descriptions containing the same words are preserved. No previously accepted baseline help changed.

**Transient JSON replacement failure.** The first API 35 run failed while replacing the derived review index, after command data had been saved. Its owned emulator closed correctly. The resumed run reused 19 intact results and completed the remaining commands. Atomic JSON replacement now retries transient I/O/access failures up to eight attempts with 100 ms spacing; persistent failure still throws and preserves the original file. Tests exercise a real sharing lock released after 250 ms, a persistent lock, bounded return, and temporary-file cleanup. No unsafe overwrite fallback was added.

**Bounded runtime query.** Bare API 19 `memtrack` reached its ten-second query timeout; its prepared help query returned complete usable help with an identified argument diagnostic. The timeout remains in the log and capture; no truncated help was accepted. Its owned emulator was later closed. Intentional sample stops for other runtime output remain distinct from timeout.

**Aliases and exit codes.** `whoami --help` prints a native `logname` usage banner on APIs 24/35; it was retained under the actual queried command. Some complete help responses exit nonzero. In these captures, API 19 `false`/`test` return ADB-client code 0 while newer APIs expose different values. The captured code must not alone establish remote functionality or failure; it is the local process exit recorded by the executor.

## Unresolved cases retained with evidence

The [lean review JSON](../../.raw-adb-help/legacy-metadata/fifty-command-review-2026-11-12.json) identifies each API/command and a specific reason without repeating native output:

- API 19: `timeinfo`, `realpath`, `getenforce`, `uptime`, `lsmod`, `lsof`, `netstat`, `route`, `true`, `false`, `test`, `printenv`, `echo`.
- API 24: `realpath`, `true`, `false`, `test`, `echo`.
- API 35: `true`, `false`, `test`, `echo`.

These expose missing runtime signatures, silent/Boolean-command semantics, literal argument output, and unrecognized operand errors. For example, `echo --help` echoes `--help`; old `realpath --help` returns `//--help` after a bare syntax error; legacy `getenforce`, `uptime`, `printenv`, `lsof`, and `netstat` show runtime output rather than help. Such formats need reviewed fixtures/policies before automatic terminal classification. `lsmod` returns no text in either query. None was silently converted to a functioning/no-help or registered-service result. Their complete evidence remains in per-API captures and they do not block the rest of the batch.

## Runs and lifecycle review

- [API 24 original batch](../../.raw-adb-help/runs/20261112T160312019Z-889449f0/events.jsonl): existing `emulator-5554`, left running.
- [API 19 batch](../../.raw-adb-help/runs/20261112T160410909Z-a176bdc3/events.jsonl): owned AVD closed with ports free.
- [API 35 interrupted batch](../../.raw-adb-help/runs/20261112T160458735Z-266c7759/events.jsonl): file replacement failure recorded; owned AVD still closed.
- [API 35 resumed batch](../../.raw-adb-help/runs/20261112T160754632Z-76c4bcb6/events.jsonl): 19 results reused; completed and closed.
- [API 24 clean-help verification](../../.raw-adb-help/runs/20261112T161320985Z-bf5194be/events.jsonl): nine cases, existing AVD left running.

Review covered accepted help headers/bodies and tails, all unresolved responses, diagnostics, original/normalized line correspondence, JSON references, native events, and owned-emulator startup/shutdown logs. Nonfatal startup warnings remain in logs. Post-run checks found only the preexisting API 24 instance, free ports 5580/5581, and no remaining queried `find`/`lsof`/`netstat`/text-tool processes in that instance.

## Validation and metadata discipline

**257 offline checks pass in PowerShell 5.1 and 7:** 128 generation, 39 discovery, 29 registered/no-output, 56 functioning/no-help, and five JSON-persistence checks.

The [compact replay record](../../.raw-adb-help/legacy-metadata/fifty-command-replay-2026-11-12.json) verifies current rules/classification against all 292 saved results after the fixes, without native calls. An uncaptured query or unexpected state/text/invocation change aborts replay. This refreshes applicable cache contexts while keeping source provenance. The artifact audit passes for **292 cases, 441 native-matched capture references, 270 documents, and 719 pending observations**. All 113 pre-batch help hashes are unchanged.

[METADATA_POLICY.md](../METADATA_POLICY.md) defines actual consumers for retained fields. Redundant per-entry revalidation hash/query-count copies were removed. The report stores aggregate counts and issue reasons, not another full copy of per-command records/captures. Detailed sources remain in `api-*.json`, referenced captures, and run logs; those raw files remain ignored by Git.

## Current cumulative collection

| API | Cases | Help | Functioning / no help | Registered / no output | Unavailable | Zero-byte docs | Unresolved |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 19 | 89 | 35 | 7 | 0 | 34 | 41 | 13 |
| 24 | 102 | 72 | 1 | 2 | 22 | 25 | 5 |
| 35 | 101 | 85 | 0 | 0 | 12 | 12 | 4 |
| **Total** | **292** | **192** | **8** | **2** | **68** | **78** | **22** |

The new unresolved formats belong to this expansion; the earlier selected ls/ps cases remain resolved and all earlier help is retained. This validates selected builds/queries, not every Android command or API.
