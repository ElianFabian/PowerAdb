# Common Android help generation and processing

November 24, 2026. The run covers the 25 families in [CommonAndroidCommands.json](../../config/CommonAndroidCommands.json) at the top level. It uses the installed API matrix and the configured minimum APIs. The generator collected `cmd` and `svc` parent help and discovery evidence. Child help was outside this run's selection.

The cache reset removed three active discovery-cache files and four processing completion receipts. Raw captures, older reports, and Luna requests and replies were kept. The new generation root started with an empty cache. Every native query was sent to an emulator launched for this run.

## Generation review

The verified generation index contains 565 observations across all 23 installed API levels and references 648 saved captures. Ten command and API combinations fall below the configured minimum for `cmd` or `screenrecord`.

| Final state | Cases |
| --- | ---: |
| Help | 473 |
| Help with diagnostics | 32 |
| Confirmed no help | 13 |
| Not found | 24 |
| Skipped | 23 |
| Unresolved or execution failed | 0 |

The final three APIs used read-only copies of the installed AVD configurations after the original launchers reported locks. Each copy reported the same build fingerprint as the earlier inventory. The original lock files were left in place. All owned emulators were closed.

- `bugreport` is recorded as `SKIPPED`. A legacy shell implementation can connect to dumpstate without interpreting the requested switch as help. [AOSP bugreport implementation](https://android.googlesource.com/platform/frameworks/native/+/edaa9132971bd427553acdd35c8b42ee17594bf0/cmds/bugreport/bugreport.cpp)
- `getevent` uses `-h` and `logcat` uses `--help`. Bare runs of these commands can stream input events or log records. [AOSP getevent source](https://android.googlesource.com/platform/system/core/+/2f8efe00af7ae33fede46d84e1eb0bf8b02614a8/toolbox/getevent.c)
- The saved `run-as` captures exposed single-line and multi-line prefixed usage headings. An offline replay recovered 14 help documents from APIs 23 through 36. The new pattern requires the command synopsis after the prefix. The unrelated unknown-package response remains separate.
- The older `dumpsys` pages in commit `2afb702` explicitly identify themselves as hand-written emulator notes. The native API 19 capture returns a service-not-found diagnostic for `--help` and a service listing for `-l`. The comparison records the provenance of the old pages.

## Processing review

Requests contain Git hunks, captured observations, and the versioned prompt and schema. The local processor checks each saved reply and keeps undecided boundaries separate. Reuse requires the same command, access context, hunk text, and observed API pairs. Reviewed classifications in the evidence registry take precedence.

Processing classified all 158 changed comparisons, covering 352,826 diff characters. Another 322 adjacent comparisons had identical help. The initial run produced 201 reference files. Allowing equivalent help to span the excluded API 20 and to continue from the last observed minor release into the next major release produced 169 files covering the same 505 help observations and 13 confirmed no-help observations. Each file matched its selected capture by SHA-256. The manifest contains zero pending diff decisions.

The refreshed ranges include `input 19–25` and `ime 16–27`. Each manifest entry lists the observed APIs. The `log 26–32` and `log 33–36` ranges remain separate because API 33 documents reading a message from stdin. The classifier prepared 23 full-history requests and validated 21 Luna decisions across `input`, `ime`, and `log`. The rebuild used these replies and the existing validated decisions for the other histories. [Request index](../../.raw-adb-help/common-android-full-2026-11-24/command-history/requests.json)

| Classification | Comparisons |
| --- | ---: |
| `DIFFERENT-FEATURE_ADDED` | 82 |
| `DIFFERENT-FEATURE_REMOVED` | 2 |
| `DIFFERENT-FEATURE_UPDATED` | 58 |
| `SAME-BLANK_SPACE` | 1 |
| `SAME-MISCELLANEOUS` | 12 |
| `SAME-REORDERING` | 2 |
| `SAME-TYPO_FIX` | 1 |

For `screencap` API 28 → 29, Luna initially treated the wording change as cosmetic. AOSP shows that the operand changed from a built-in display index to a physical display identifier, and the default became the queried internal display ID. Both captures display zero. The accepted classification is `DIFFERENT-FEATURE_UPDATED`. Prompt v6 asks the classifier to compare operand meanings, units, and domains even when their displayed defaults match. [Android 9 source](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-9.0.0_r1/cmds/screencap/screencap.cpp#L43-L59) · [Android 10 source](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-10.0.0_r1/cmds/screencap/screencap.cpp#L103-L124)

Luna flagged `logcat` API 33 → 34 for review because the log rotation unit changed from “kbytes” to “KiB” in the help. Both tagged AOSP releases use 1024 bytes for rotation, parse the same three timestamp forms, and document the named-timezone format. The accepted classification is `SAME-MISCELLANEOUS`. [Android 13 source](https://android.googlesource.com/platform/system/logging/+/android-13.0.0_r1/logcat/logcat.cpp) · [Android 14 source](https://android.googlesource.com/platform/system/logging/+/android-14.0.0_r1/logcat/logcat.cpp)

The historical comparison uses versioned, top-level shell help from commit `2afb702439ae70a8bf77b3eeed444d74bde57bef`. It maps the old `logcat` filename to `shell logcat`. Service inventories, dispatcher's child help, device-specific captures, host commands, and unversioned files are excluded from the API comparison. The report records their counts, as well as text, formatting, and status differences.

| Historical comparison | Cases |
| --- | ---: |
| Text matches | 183 |
| Formatting differences | 23 |
| Other text differences | 78 |
| Status differences | 6 |
| Overlapping historical files | 1 |
| No versioned historical match | 274 |

The historical API 25 `screenrecord` reference contains overlapping files. The fresh capture returned `NOT_FOUND`. The API 27 capture documents a default bitrate of 20 Mbps, while the historical reference says 4 Mbps. On API 24, fresh `cmd` retains the diagnostic prefix before the same guidance about listing services. These are distinct comparison outcomes, so the historical files do not serve as ground truth for all builds.

The new discovery queue contains 3,048 pending `cmd` and 105 pending `svc` child observations. These counts are command/API observations and can repeat the same child name on different builds. The `setprop` notice on APIs 23–25 is a bare-invocation diagnostic, with the same documented operands and meaning as the adjacent captures. It remains visible in the preview's observation queue.

[Verified capture index](../../.raw-adb-help/common-android-full-2026-11-24/preview/index.json) · [Historical comparison](../../.raw-adb-help/common-android-full-2026-11-24/historical-comparison.json) · [Child discovery queue](../../.raw-adb-help/common-android-full-2026-11-24/metadata/subcommand-review.json)

## Reproduce the offline processing

The local replay uses the saved captures, diffs, and Luna replies. It does not launch an emulator or call a hosted API.

```powershell
Set-Location 'C:\Users\PC\Documents\GitHub\PowerAdb'
$root = (Resolve-Path 'AdbHelp/.raw-adb-help/common-android-full-2026-11-24').Path
& (Join-Path $root 'Run-Processing.ps1') -Root $root
& (Join-Path $root 'Verify-Run.ps1') -Root $root
```

[Processed manifest](../../.raw-adb-help/common-android-full-2026-11-24/processed/0a30936759333338339ba90fdc67ad244b6a706013571061bf786d994fc545fc/manifest.json) · [Verification summary](../../.raw-adb-help/common-android-full-2026-11-24/verification.json)
