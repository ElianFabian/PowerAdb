# Thirty-command Android help batch

On 2026-11-27, the batch selected 30 Android shell commands with no top-level reference page. The saved inventory listed 251 command/API combinations across 23 AVDs. Generation collected 209 new combinations on read-only emulators and reused 42 verified captures from the Android diagnostics sample. The catalog scope is the sampled Android builds.

The captured help for `atrace` uses `--help` because a bare invocation can start a trace. The `bugreportz` probes use only `-h`, which prints usage before starting collection. Both probes are registered in the main generation rules. [Atrace source](https://android.googlesource.com/platform/frameworks/native/+/d0198af634f557f57d3c541eb00ca8d9a6460408/cmds/atrace/atrace.cpp) · [Bugreportz source](https://android.googlesource.com/platform/frameworks/native/+/master/cmds/bugreportz/main.cpp)

## Capture findings

- The raw inventory matched 24 additional `NOT_FOUND` responses to exact names on the same build. They were reassessed as `LISTED_NOT_FOUND` using the inventory references.
- The existing `dexlist` synopsis rule recovered three documents from saved output. The generation assessment now also preserves `abx2xml` help when the exact missing-arguments diagnostic precedes both converter synopses.
- A rejected `--help` can still print complete Dalvik usage. The generation assessment removes that diagnostic only next to the Dalvik synopsis and records the switch as rejected. Seventeen prior diff decisions remained valid after this normalization. Each transfer checked the edited lines and its original citations.
- The ART probes for `dex2oat` and `patchoat` returned their usage through logcat on the tested builds. The recovery reads logs from the exact help probe process and requires the expected usage heading before saving a page. The initial attempts remain archived. [Dex2oat source](https://android.googlesource.com/platform/art/+/18e9c376a83f0975ec27ef04e4dfedd6335be9ec/dex2oat/dex2oat.cc) · [Patchoat source](https://android.googlesource.com/platform/art/+/799e81c5bd283bdaed07c4712a3e9df014230d12/patchoat/patchoat.cc)

## Classification audit

The first paid pass used prompt version 18. Flash processed ten full histories and returned a valid classification for 50 of the 51 requested diffs. Both Flash and Pro requested evidence for `bugreportz -p` on API 24 → 25. The native parser change confirms that progress reporting was added. [AOSP bugreportz change](https://android.googlesource.com/platform/frameworks/native/+/8ea9d9a8f9c0c977fad9134f7d827badde17f116%5E2..8ea9d9a8f9c0c977fad9134f7d827badde17f116/)

Four `oatdump` comparisons were recategorized after checking the implementation. The displayed default for `--instruction-set` comes from the runtime architecture. These cases retain separate pages where the tested builds print different defaults. [AOSP oatdump source](https://android.googlesource.com/platform/art/+/d44f1a6/oatdump/oatdump.cc)

The second paid pass processed five histories changed by the ART recovery. The validator rejected the initial `dex2oat` reply because its request ID did not match. Pro proposed labels for seven comparisons and requested source evidence for the eighth. Android 8.0 downgrades the compiler filter to `extract` above the large-app threshold when a downgrade is needed. Android 8.1 uses `verify` instead. The comparison was recorded as `DIFFERENT-FEATURE_UPDATED`. Both paid passes used 15 Flash requests and two Pro requests, at an estimated total of **US$0.13769484**. [Android 8.0 source](https://android.googlesource.com/platform/art/+/android-8.0.0_r1/dex2oat/dex2oat.cc) · [Android 8.1 source](https://android.googlesource.com/platform/art/+/android-8.1.0_r2/dex2oat/dex2oat.cc)

## Publication results

| Result | Count |
| --- | ---: |
| Command/API combinations | 251 |
| Valid help without diagnostics | 138 |
| Valid help with diagnostics | 66 |
| Listed command returned `not found` | 47 |
| Unresolved captures or comparisons | 0 |
| Command families published | 26 |
| Reference pages published | 95 |

Four commands returned `LISTED_NOT_FOUND` on every sampled API and have no reference page. Their inventory and probe evidence remain in the capture metadata.

| Command | APIs |
| --- | ---: |
| `shell bootstat` | 16 |
| `shell dexoptanalyzer` | 4 |
| `shell idmap2` | 11 |
| `shell profman` | 6 |

A boot on API 27 timed out during the ART follow-up. The retry completed. The first pass recorded cleanup for all 23 AVDs and zero timeouts in help probes. The recovered data yielded 26 additional valid help responses within the original inventory scope. An offline repeat then verified the staging cache with zero provider calls. All 95 published pages match their staging hashes. The generation suite passed 183 offline checks in Windows PowerShell 5.1 and PowerShell 7.

The final manifest also records three candidates for independent `lshal` help. The follow-up below verifies and publishes them.

The run data is under `AdbHelp/.raw-adb-help/automatic-batch-30-2026-11-27`. From the repository root, these commands verify the saved captures and staging. The published document counts by command are in `published.json` in the same directory.

```powershell
$batch = './AdbHelp/.raw-adb-help/automatic-batch-30-2026-11-27'
& "$batch/Process.ps1"
python -B "$batch/Verify.py" --verify
Get-Content "$batch/published.json"
```

## Lshal child help follow-up

The manual check confirmed that each documented query prints a child-specific heading and synopsis. A second capture on the same API levels verified all three queries. The generator uses explicit help invocations and requires each child's heading at the beginning of the response. The API ranges for these rules cover the tested builds.

| Child | API | Native help query |
| --- | --- | --- |
| [`list`](../../commands/android/specialized/lshal/subcommands/list/lshal%20list%2028.txt) | 28 | `adb shell lshal help list` |
| [`debug`](../../commands/android/specialized/lshal/subcommands/debug/lshal%20debug%2028.txt) | 28 | `adb shell lshal help debug` |
| [`wait`](../../commands/android/specialized/lshal/subcommands/wait/lshal%20wait%2030.txt) | 30 | `adb shell lshal help wait` |

The staging replay used zero provider calls. Both PowerShell editions passed 186 offline checks, including checks that reject parent help for each child query. The captures and verification script are under `AdbHelp/.raw-adb-help/lshal-child-pilot`.
