# First end-to-end Android help batch

On 2026-11-27, the batch collected help for five previously uncaptured commands present in the inventory on APIs 28, 29, and 30. The generation plan was checked before launching the three read-only emulators. The capture log records successful cleanup for all three.

| Command | Help captures | Staged pages | Classified transitions |
| --- | ---: | ---: | ---: |
| `shell appwidget` | 3 | 1 | 0 |
| `shell bmgr` | 3 | 3 | 2 |
| `shell locksettings` | 3 | 1 | 0 |
| `shell logwrapper` | 3 | 1 | 0 |
| `shell sm` | 3 | 3 | 2 |
| **Total** | **15** | **9** | **4** |

The first pass captured 12 valid documents. On each API, bare `appwidget` printed its usage and ended with an unsupported operation diagnostic for the missing operation. The `--help` probe printed the same usage with a diagnostic rejecting that switch. The first pass recorded those three captures as unresolved while setting `hasHelp` to true, which made the preview fail its document consistency check.

Generation now recognizes those trailing diagnostics when the output contains the `appwidget` usage heading. It accepts the bare invocation, preserves the diagnostics in the capture, and sets `hasHelp` only when a normalized help document can be saved. Replaying the original responses produced three `VALID_WITH_DIAGNOSTICS` captures. The three emulators did not need to be restarted.

## Classification audit

DeepSeek Flash handled both commands with changed text in two requests. The recorded usage gives an estimated cost of **US$0.0038784**. Pro and the fallback provider received zero requests. The four accepted classifications were checked against the captured diffs and AOSP source.

| Command | API transition | Accepted classification | Source check |
| --- | --- | --- | --- |
| `shell bmgr` | 28 → 29 | `DIFFERENT-FEATURE_UPDATED` | The direct package restore path changes from invoking restore to reporting that the syntax is unsupported and directing users to a restore token. [Android 9 source](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-9.0.0_r1/cmds/bmgr/src/com/android/commands/bmgr/Bmgr.java#L663-L678) · [Android 10 source](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-10.0.0_r1/cmds/bmgr/src/com/android/commands/bmgr/Bmgr.java#L718-L745) |
| `shell bmgr` | 29 → 30 | `DIFFERENT-FEATURE_ADDED` | Android 11 dispatches `autorestore`. [Android 10 source](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-10.0.0_r1/cmds/bmgr/src/com/android/commands/bmgr/Bmgr.java#L112-L178) · [Android 11 source](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-11.0.0_r1/cmds/bmgr/src/com/android/commands/bmgr/Bmgr.java#L115-L122) |
| `shell sm` | 28 → 29 | `DIFFERENT-FEATURE_ADDED` | Android 10 adds the `stub` filter for `list-volumes` and dispatches `set-isolated-storage`. [Android 9 source](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-9.0.0_r1/cmds/sm/src/com/android/commands/sm/Sm.java) · [Android 10 source](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-10.0.0_r1/cmds/sm/src/com/android/commands/sm/Sm.java#L96-L126) |
| `shell sm` | 29 → 30 | `DIFFERENT-FEATURE_ADDED` | Android 11 adds `start-checkpoint` and `supports-checkpoint`. [Android 10 source](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-10.0.0_r1/cmds/sm/src/com/android/commands/sm/Sm.java) · [Android 11 source](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-11.0.0_r1/cmds/sm/src/com/android/commands/sm/Sm.java#L96-L105) |

## Staging verification

All five commands are `READY`, with zero pending comparisons and zero unresolved captures. An offline repeat hit the staging cache with zero provider calls. The verification script checked the saved replies against the native probe log, the selected documents against their recorded hashes, and the nine staged pages against the staging manifest. This run ended at staging.

The local work directory is `AdbHelp/.raw-adb-help/automatic-batch-2026-11-27`. It contains the capture logs under `capture`, the paid request summaries under `live-receipts`, the original `appwidget` metadata under `before-reassessment`, and the manifest and pages under `staged`. From the repository root, the following command verifies those local artifacts again.

```powershell
python -B './AdbHelp/.raw-adb-help/automatic-batch-2026-11-27/Verify-Batch.py'
```

## Full inventory coverage and publication

The expanded batch collected 81 additional help captures on 20 read-only AVDs and reused the 15 captures from APIs 28–30. This covers every API where the five commands appear in the saved inventory. All 20 emulator instances were cleaned up and none of the recorded help probes timed out.

| Command | APIs with verified help | Published pages |
| --- | ---: | ---: |
| [`shell appwidget`](../../commands/android/specialized/appwidget/) | 19 | 1 |
| [`shell bmgr`](../../commands/android/specialized/bmgr/) | 23 | 8 |
| [`shell locksettings`](../../commands/android/specialized/locksettings/) | 14 | 5 |
| [`shell logwrapper`](../../commands/android/specialized/logwrapper/) | 23 | 2 |
| [`shell sm`](../../commands/android/specialized/sm/) | 17 | 8 |
| **Total** | **96** | **24** |

The API 23 `sm` probe returned a complete usage section followed by `Error: java.lang.IllegalArgumentException`. The assessment now recognizes that exact trailing diagnostic for `sm` on API 23 when the output starts with the storage manager usage heading. The original response is preserved. Replaying it yielded `VALID_WITH_DIAGNOSTICS`, bringing the final capture counts to 75 `VALID` and 21 `VALID_WITH_DIAGNOSTICS`. The generation suite passed 178 offline checks in Windows PowerShell 5.1 and PowerShell 7. [AOSP original storage manager change](https://android.googlesource.com/platform/frameworks/base/+/5a5745b30cbd7049ab77154301b5eb112c1badc1/)

The full histories contained 20 changed comparisons. Four already had reviewed labels. Flash received one history per command with new comparisons and issued four replies. `appwidget` had identical normalized help across its APIs. The validator rejected the `bmgr` reply because a citation pointed to an unchanged context line. Pro then proposed labels for the five outstanding `bmgr` comparisons. Those proposals were verified against the changed synopsis and descriptions. The five requests cost an estimated **US$0.03587976** in total, including the rejected Flash reply.

The audit confirmed eight of the eleven labels from valid Flash replies and corrected three with AOSP evidence.

| Command | APIs | Flash label | Reviewed label | Evidence |
| --- | --- | --- | --- | --- |
| `shell locksettings` | 32 → 33 | `DIFFERENT-FEATURE_UPDATED` | `DIFFERENT-FEATURE_ADDED` | Android 12L already supported `--user`, `sp`, `remove-cache`, and `set-resume-on-reboot-provider-package`. Android 13 adds `require-strong-auth`. [Android 12L](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-12.1.0_r1/services/core/java/com/android/server/locksettings/LockSettingsShellCommand.java) · [Android 13](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-13.0.0_r1/services/core/java/com/android/server/locksettings/LockSettingsShellCommand.java#L68-L130) |
| `shell locksettings` | 34 → 35 | `DIFFERENT-FEATURE_UPDATED` | `SAME-MISCELLANEOUS` | Both releases parse `--old` and dispatch `get-disabled` and `set-disabled` before credential checks. The handlers are equivalent. The newer help clarifies the existing behavior. [Android 14](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-14.0.0_r1/services/core/java/com/android/server/locksettings/LockSettingsShellCommand.java) · [Android 15](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-15.0.0_r1/services/core/java/com/android/server/locksettings/LockSettingsShellCommand.java) |
| `shell sm` | 27 → 28 | `DIFFERENT-FEATURE_UPDATED` | `DIFFERENT-FEATURE_ADDED` | Android 9 retains `true` and `false` as aliases for `on` and `default`. It adds a distinct `off` mode and the `idle-maint` command. [Android 8.1](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-8.1.0_r1/cmds/sm/src/com/android/commands/sm/Sm.java#L135-L139) · [Android 9](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-9.0.0_r1/cmds/sm/src/com/android/commands/sm/Sm.java) |

The eight reviewed decisions are saved with the four from the initial run in `AdbHelpReviewEvidence.json`. Prompt version 18 generalizes the source check to apparent removals and retained aliases. This batch used version 17 for the paid requests. Offline processing reused their verified replies and confirmed a staging cache hit with zero provider calls and zero pending comparisons. All 24 published pages were checked against the staged page hashes. Content from the five previously published single-API pages was preserved in the new coverage.

The work directory `AdbHelp/.raw-adb-help/automatic-batch-expanded-2026-11-27` holds the native logs, the original provider receipts, and the staging manifest. The following commands reproduce the offline staging check and verify the published files from the repository root.

```powershell
$batch = './AdbHelp/.raw-adb-help/automatic-batch-expanded-2026-11-27'
& "$batch/Process.ps1"
python -B "$batch/Verify.py" --published
```
