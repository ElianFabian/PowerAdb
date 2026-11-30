# Offline ADB help processing pilot

The pilot processes four command identities from the saved generation preview and replays existing Luna JSON replies through the classifier validator. It writes a local reference under `AdbHelp/.raw-adb-help/processing-preview/processed-pilot` and leaves the public `commands/` tree alone. No devices, emulators, hosted models, or API credentials are required.

| Command | Files | Review result |
| --- | ---: | --- |
| `shell input` | 12 | The cosmetic API 23 → 24 reorder falls inside the 21–25 group, which uses the full API 25 capture. New syntax splits the verified 25 → 26 transition. |
| `shell realpath` | 6 | Confirmed no-help produces zero-byte files for 16–19 and 21–25. API 20 has no capture and neither range covers it. API 26 starts the first help group. Cosmetic changes now allow groups for 26–32 and 34–36.1. |
| `shell cmd wifi` | 2 | The API 29 document stays under `root/`. Standard shell on API 29 was an execution failure and API 25 was missing implementation. Both states remain in the manifest. Standard help appears on API 37.1. |
| `shell cmd package` | 4 | Identical API 24 and 25 help shares one file. The changed documents at APIs 29, 35, and 37.1 each have a separate file. |

The final 24 files match their latest selected capture by SHA-256. The groups cover 53 unique command, access, and API combinations. The manifest retains 55 observations including the two status-only Wi-Fi observations. The pilot keeps API minor levels in numerical order and breaks ranges across unobserved API levels.

The initial 27-file run verified cache reuse, output recovery, and reply validation. After altering the generated API 29 Wi-Fi file, the next run restored the correct bytes and reproduced the original manifest hash. A subsequent run hit the cache again. A reply with a substituted request ID was rejected before output. The pilot rechecks source document hashes on every run. It caches the validated local manifest and reuses an output directory only when its receipt and output hashes match.

## Review of the eight remaining diffs

All eight v4 decisions passed the schema and citation checks. The manual review kept seven labels and corrected the API 32 → 33 `input` classification. [Request and response](../../.raw-adb-help/processing-preview/luna-processing-pilot/)

| Command | APIs | Accepted label | Evidence |
| --- | --- | --- | --- |
| `input` | 19 → 21 | `SAME-REORDERING` | The sources move. API 20 is unobserved, so the two help files stay separate. |
| `input` | 28 → 29 | `DIFFERENT-FEATURE_ADDED` | The help documents optional display selection and an `event` operation. |
| `input` | 32 → 33 | `DIFFERENT-FEATURE_UPDATED` | The help adds optional duration and calls out the effect of key order. Android 12L uses a fixed tap timeout and sends key-down events with zero modifier state. Android 13 defaults to zero hold duration and accumulates modifier state in the supplied key order. [Android 12L source](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-12.1.0_r1/services/core/java/com/android/server/input/InputShellCommand.java#L433-L481), [Android 13 source](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-13.0.0_r1/services/core/java/com/android/server/input/InputShellCommand.java#L466-L526) |
| `realpath` | 30 → 31, 34 → 35, 35 → 36, 36.1 → 37.0 | `SAME-MISCELLANEOUS` | Only the Toybox banner changes. The pilot still keeps 36.1 and 37.0 in separate ranges under its conservative minor-to-major coverage rule. |
| `realpath` | 33 → 34 | `DIFFERENT-FEATURE_UPDATED` | API 33 prints shared `readlink` help. API 34 prints a dedicated interface with changed options. The older AOSP command table registers the alias and the newer source shows the dedicated interface. [Alias table](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-13.0.0_r28/android/device/generated/newtoys.h), [Dedicated help](https://android.googlesource.com/platform/external/toybox/+/988e2e2ba7c9a7540de39bb77185f20c83da8eb6/android/device/generated/help.h) |

Prompt v5 asks the classifier to evaluate new wording about defaults or constraints alongside an optional parameter, and to request review when that distinction could change the label. The v5 replay passed validation and requested review despite receiving the AOSP comparison in its request. The evidence registry supplies the manually accepted label to the processor. The final run reused the cache with zero pending decisions. [Version 5 replay](../../.raw-adb-help/processing-preview/luna-processing-pilot/prompt-v5/)

## Reproduce locally

This uses PowerShell 7.4 or later and the existing ignored preview and Luna artifacts. The registry's reviewed labels take priority. Replay order now has no effect on the selected decisions or cache key. If two unreviewed replies disagree, the manifest records both labels under `REPLAY_CONFLICT` and keeps the corresponding help pages separate. It also records request IDs for accepted replay decisions.

```powershell
Set-Location 'C:\Users\PC\Documents\GitHub\PowerAdb'
$preview = Join-Path $PWD 'AdbHelp/.raw-adb-help/processing-preview'
$common = Join-Path $preview 'luna-common-android-trial'
$heldOut = Join-Path $preview 'luna-common-held-out'
$replays = @(
    "$preview/luna-processing-pilot/prompt-v5"
    "$preview/luna-processing-pilot"
    "$heldOut/prompt-v4/batch-03"
    "$heldOut/batch-04"
    "$common/optional-additions-regression"
    "$common/evidence-regression"
    "$common/batch-02"
    "$common/batch-04"
    "$common/batch-05"
    "$common/batch-06"
    "$preview/luna-contract-regression"
    "$preview/luna-contract-trial"
)
$pilot = @{
    PreviewDirectory = $preview
    Command = 'shell input', 'shell realpath', 'shell cmd wifi', 'shell cmd package'
    ReplayDirectory = $replays
    OutputDirectory = Join-Path $preview 'processed-pilot'
}
& ./AdbHelp/scripts/Publish-AdbHelpPilot.ps1 @pilot
```

Use the returned manifest to inspect `groups`, `pending`, and `observations`. The final pilot has zero pending comparisons. Publication conventions for missing implementation, other empty states, and emulator-console help remain part of the processing design.
