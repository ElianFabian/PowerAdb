# Help generation pilot review

November 12, 2026.

Historical initial-pilot report. For current cumulative counts and subsequent policy changes, use [SAMPLED_DISCOVERY_REVIEW.md](SAMPLED_DISCOVERY_REVIEW.md). Linked per-API metadata reflects later reruns; the dated validation record below preserves this pilot's results.

The later expansion to 30 additional commands on the same APIs is documented in [GENERATION_EXPANDED_PILOT_REVIEW.md](GENERATION_EXPANDED_PILOT_REVIEW.md): 90 new cases, 72 help documents, 17 empty documents, and one unresolved case. This report preserves the initial pilot's scope and results.

The reduced pilot covered 28 command/API combinations on three AVDs, run sequentially. It produced 26 help documents, one functioning-command/no-help result, and one missing implementation. The latter two now have zero-byte documents: `dumpsys` on API 19 and `cmd notification` on API 24. Actual captures exposed issues missing from the original examples.

Integrity checks found no unexplained content differences: help preserves every nonblank source line except explicitly recorded diagnostics. Hashes, capture references, and evidence lines match. The [validation record](../../.raw-adb-help/legacy-metadata/pilot-review-2026-11-12.json) contains the details.

These results validate the selected cases. Only candidates with evidence of independent help remain eligible. Querying a child still requires a prepared mechanism and explicit selection.

## Executed selection

The pilot queried `input`, `content`, `svc`, and `dumpsys` on API 19, 24, and 35. It then added `cmd` and `toybox` on 24/35, plus two selected children per `svc`, `cmd`, and `toybox` family.

| API | AVD | Metadata |
| --- | --- | --- |
| 19 | `Phone_API_19` | [api-19.json](../../.raw-adb-help/legacy-metadata/api-19.json) |
| 24 | `Medium_Phone_API_24` | [api-24.json](../../.raw-adb-help/legacy-metadata/api-24.json) |
| 35 | `Pixel_8_Pro_API_35` | [api-35.json](../../.raw-adb-help/legacy-metadata/api-35.json) |

Each result retains the full build fingerprint. The reserved serial was `emulator-5580`; identity/API were verified before command queries. At the end of this initial pilot, no emulator processes, ADB devices, or listeners on 5580/5581 remained. Later expanded runs have their own cleanup observations.

## Root-command help

“Diagnostic help” means documentation retained after identified diagnostics were separated. “No help obtained” is limited to evaluated pilot queries, with positive functionality evidence; it does not rule out every possible mechanism.

| Command | API 19 | API 24 | API 35 |
| --- | --- | --- | --- |
| `input` | Help with linker warning | Help | Help |
| `content` | Diagnostic help | Help with trailing diagnostic | Help with trailing diagnostic |
| `svc` | Help with linker warning | Help | Help |
| `dumpsys` | Functioning; no help obtained | Help | Help |
| `cmd` | Not selected | Brief bare help | Brief bare help |
| `toybox` | Not selected | Help | Help |

`content --help` produced help followed by `[ERROR] Unsupported operation: --help`. Bare invocation also produced help, ending with `[ERROR] Unsupported operation: null`. Both captures were retained. The selected bare invocation has an empty help switch and `switchAccepted: null`: a missing operation does not prove acceptance of a valid operation.

API 19 `dumpsys --help` responded `Can't find service: --help`; this was not treated as a missing binary. The `dumpsys -l` inventory established functionality without becoming parent help.

The initial `cmd` classification was wrong: its bare message documents how to list services. A JSON `helpPatterns` rule and offline reevaluation corrected this. Preserve the full line, including `cmd: no service specified` and the API 35 `-w` explanation. Exit code 20 does not invalidate the help. No new emulator run was needed for this correction.

## Selected child help

| Query | API 24 | API 35 |
| --- | --- | --- |
| `svc help power` | Help | Help |
| `svc help usb` | Help | Help |
| `cmd package help` | Help | Help |
| `cmd notification help` | Missing shell implementation | Help |
| `toybox --help ls` | Help | Help |
| `toybox --help id` | Help | Help |

API 24 `cmd notification help` returned exactly `No shell command implementation.`. It is `MISSING_IMPLEMENTATION`, distinct from rejected switches and functioning commands without help.

Only printed children with a concrete independent-help mechanism remain candidates. The pilot did not install packages, change USB, reboot, or modify notifications. It did not execute `screenrecord`; offline checks verified exclusion of bare recording queries. The later expansion separately queried its explicit help option.

## Discovery and pending observations

| Source | API 19 | API 24 | API 35 |
| --- | --- | --- | --- |
| `svc` children extracted from help | 4 | 5 | 4 |
| Supported service names from `dumpsys -l` | 75 | 114 | 237 |
| Supported service names from `cmd -l` | Not selected | 114 | 237 |
| `toybox` applets | Not selected | 157 | 207 |

On API 35, each `cmd`/`dumpsys` list also contains 46 slash-containing interface names, such as `android.hardware.usb.IUsb/default`. Preserve these in captured inventories without queueing help until a query mechanism supports that format. Extraction incompleteness does not invalidate positive parent-inventory evidence.

The actual API 35 image lists `power`, `usb`, `nfc`, and `system-server` under `svc`. The historical API 29–35 reference had seven names. Actual capture takes precedence for this build; do not copy historical names to hide the difference.

The first generic heuristic incorrectly added ten `cmd package` action groups on API 24, 86 on API 35, and all 16 `cmd notification` actions. Restoring the previous project's independent-help requirement excludes ordinary `package` actions and keeps only `notification post`, which documents `--help`. Parent help remains complete.

The [review queue](../../.raw-adb-help/legacy-metadata/subcommand-review.json) contains 728 eligible observations: 4 on API 19, 275 on 24, and 449 on 35. There are 13 global-help observations, 714 configured family-help observations, and one explicit inline-help observation (`post`). Counts are per API/parent, not globally unique names.

`input`/`content` syntax placeholders do not create pending children. `dumpsys` services remain inventory without a generic independent-help template. API 24 `cmd notification` is excluded because its query established missing implementation.

Superseded extractor observations remain in metadata as explained, ineligible `REJECTED` history. They were neither silently deleted nor all approved.

## Corrections established by the pilot

1. **Legacy newlines.** API 19 `CR CR LF` is one logical newline in help and inventories, preventing stray CR characters and artificial blank rows.
2. **Partial inventories.** API 24 `ls` returned exit 1 with 213 usable names and 46 permission errors. Filter error rows before tokenization, record partial coverage, and continue the configured selection. Do not turn words such as `Permission` into commands.
3. **Invocation diagnostics.** Separate explicit switch rejection, missing `content` operations, and old `dumpsys` treating `--help` as a service.
4. **List options.** Accept colon-delimited descriptions such as `-l: only list services`.
5. **Nested descriptions.** Entry indentation separates names from multiline descriptions; an inner `Options:` section does not terminate the outer list.
6. **Independent states.** Parent help, functionality, and discovery completeness are separate.
7. **Reproducible reuse.** Validate module/script fingerprint as well as rules, image, references, and hashes. Heuristic changes invalidate previous cache contexts.
8. **Emulator lifecycle.** Retain startup logs and wait for owned ports to be released before the next AVD. Cleanup targets only the owned instance.

After heuristic fixes, saved originals were reevaluated without reissuing Android queries.

## Checks and follow-up

Offline tests include actual pilot captures, historical documents, and simulated cases. Integrity validation covers 38 referenced captures, 26 help documents, two zero-byte documents, and observation provenance. The empty-file persistence correction used offline replay without starting emulators.

At this initial review stage, 104 regression checks passed in Windows PowerShell 5.1 and PowerShell 7. They covered brief/nonzero-exit `cmd` help, pattern isolation, placeholder exclusion, independent-help filtering, terminal empty documents, cache tampering, and stale-content truncation. A local process sleeping for 30 seconds returned in under 10 with a one-second timeout; it remained a failure without an empty no-help document. Concurrent stream reads prevent buffer deadlock. Syntax checks passed for the module, exporter, and tests. The expanded pilot subsequently increased the suite to 125 checks.

Review remaining child-help mechanisms before further expansion. Ordinary parent-documented actions without independent help remain outside the queue; do not reopen `input` merely for mentioning `<command>`.

The generator plans by default and requires `-Execute` for devices. Range processing has not started, and generation made no AI-provider calls.
