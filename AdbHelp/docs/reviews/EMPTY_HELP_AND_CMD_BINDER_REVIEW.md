# Empty help pages and Binder service follow-up

The catalog contained 112 zero-byte text files at the start of this review. Every file had a corresponding `VALID_NO_HELP` observation. The shared cache covered 102 files. Local generation archives held the evidence for the other ten.

| Published pages | Files | Follow-up |
| --- | ---: | --- |
| `dumpsys` service pages for API 35 | 88 | Every service also appeared in another API's inventory. The empty page confirms the result only on the recorded image. Prioritize a different API when source code or earlier captures show a different help path. |
| `dumpsys permissionmgr` for API 30 | 1 | Prioritize APIs 31 and 32. The service was listed on both. API 30 returned runtime state, APIs 33 and 34 were registered and silent, and APIs 35 through 37.1 returned independent help. |
| Top-level `dumpsys` and `getprop` | 2 | Keep the existing legacy observations and the published help on later APIs. |
| Other shell commands | 21 | Three legacy observations still need complete captures to move into the shared cache. |

Forty of the 89 empty `dumpsys` service folders have a same-name `cmd` service with published help. Those pages describe a separate invocation. For example, the API 35 `dumpsys account` switches returned the same account state with exit code zero. That does not establish how the `dumpsys` handler behaves on other APIs, and its result is compatible with the existing `cmd account` help. [Dumpsys review](DUMPSYS_SERVICE_HELP_REVIEW.md) · [Cmd account help](<../../commands/android/common/cmd/subcommands/account/cmd account 28-37.1.txt>)

The archive-only observations were API 16 `date`, `df`, `dmesg`, `gzip`, `id`, `ifconfig`, and `printenv`, plus API 23 `df`, `gzip`, and `sleep`. The current generator reproduced seven of those results offline. Three remain archive-only because their bare probes are incomplete under the current evaluation rules. The affected pages are `dmesg` on API 16 and `gzip` on APIs 16 and 23.

## Binder instances registered under cmd

The archived bulk run collected 3,396 service and API observations. Of those, 352 used an instance path containing a slash. They represent 63 distinct service names.

| Response to the archived explicit help probe | Observations | Interpretation |
| --- | ---: | --- |
| `No shell command implementation.` | 16 | The shell fallback is explicit. Keep `MISSING_IMPLEMENTATION`. |
| Exit zero and empty output | 21 | One silent help attempt leaves the result unresolved. These observations cover `IStats`, `ISensorManager`, and `ICameraService`. |
| `Failed transaction (2147483646)` | 315 | The Binder call failed. Keep help availability unresolved and count these failures together. |

The AOSP `cmd` client prints the reported transaction status after `IBinder::shellCommand` fails. Android 15's Binder client can map both a failed reply and a frozen reply to `FAILED_TRANSACTION`. The AIDL declarations identify the camera and Bluetooth interfaces but do not establish the shell-command behavior of each emulator build. The transaction error therefore gives no basis for assigning `MISSING_IMPLEMENTATION`. [Android 15 Binder client](https://android.googlesource.com/platform/frameworks/native/+/refs/heads/android15-release/libs/binder/IPCThreadState.cpp) · [Cmd dispatch](https://android.googlesource.com/platform/frameworks/native/+/refs/heads/main/cmds/cmd/cmd.cpp) · [Camera interface](https://android.googlesource.com/platform/hardware/interfaces/+/9c5baa2bae8bae136945c1485cf45137eceb34d6/camera/provider/aidl/android/hardware/camera/provider/ICameraProvider.aidl) · [Bluetooth interface](https://android.googlesource.com/platform/hardware/interfaces/+/99817822f70c084e7d33d754ec8c5537d7191a36/bluetooth/aidl/android/hardware/bluetooth/IBluetoothHci.aidl)

The read-only emulator follow-up confirmed registration and two complete, silent, exit-zero invocations for `IStats` on APIs 31 through 37.1 and for `ISensorManager` on APIs 34 through 37.1. The collector verified the original AVD build fingerprints. All 15 observations now pass the normal generation-cache check as `REGISTERED_NO_OUTPUT`. Bulk mode uses a bare probe only for the recorded service and API pairs. These observations remain in the cache and the published service lists. No separate Binder help pages were produced.

| Metric after follow-up | Count |
| --- | ---: |
| Reusable entries in the shared generation cache across all commands | 4,965 |
| Original empty catalog pages with shared generation evidence | 109 of 112 |
| Confirmed missing shell implementation in the 352 Binder instance observations | 16 |
| Confirmed registered without output in those observations | 15 |
| Remaining Binder transaction failures with unresolved help availability | 315 |
| Remaining silent help probes with unresolved help availability | 6 |

The six silent probes still to check are `android.frameworks.cameraservice.service.ICameraService/default` on APIs 34 through 37.1. This identity is separate from `media.camera` and the `ICameraProvider` HAL instances.

## Account service coverage

The read-only AVD follow-up tested `dumpsys account -h`, `dumpsys account --help` and `dumpsys account` on APIs 19, 30 and 37.1. All nine probes completed with exit code zero. On each image, both help invocations returned the same account state as the bare invocation. The current AOSP dump handler also falls back to account state for both help arguments. [AccountManagerService dump handler](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/services/core/java/com/android/server/accounts/AccountManagerService.java#5594)

The collection rules recognize the verified state header on those three APIs. The shared cache records `VALID_NO_HELP` for each image. The processor published individual zero-byte pages for APIs 19, 30 and 37.1 alongside the existing API 35 page. The catalog has no coverage claim for the 16 other APIs where the service was listed.

## Empty page range publication

The full follow-up covered 23 emulator API levels from 16 through 37.1. API 20 is outside the project coverage target. The 89 `dumpsys` services with empty published pages were probed on every image that listed them. Collection used `dumpsys -l` on APIs 19 and newer and `service list` on APIs 16 through 18. The API 17 and 18 inventories identified `wifi` and `wifip2p` for a targeted follow-up. The 17 top-level commands with empty pages used verified archive evidence and new probes where coverage was missing.

| Result in the 1,279 listed service and API pairs | Pairs |
| --- | ---: |
| Confirmed runtime state without help | 1,093 |
| Registered with no output | 63 |
| Independent help | 5 |
| Unresolved or incomplete | 118 |

The 118 unresolved observations comprise 58 pairs with identical but unrecognized output, 39 with different switch responses, ten silent pairs without enough corroboration, eight incomplete state results and three diagnostics. The publisher does not span these gaps or treat an unlisted service as a confirmed empty observation.

Processing used 1,468 verified observations across 106 commands. It replaced 103 old empty pages with 98 verified empty pages and added 13 help pages. The 38 unresolved semantic comparisons between nonempty help texts kept separate pages. Existing nonempty pages were preserved and publication used no model calls.

- `dumpsys account 16-37.1!.txt` replaces the four individual API pages. API 16 uses the older `User 0:` state header.
- `dumpsys permissionmgr 30-32!.txt` covers the three verified state dumps. APIs 33 and 34 were registered and silent. Independent help starts with the tested API 35 image.
- `dmesg 16-22!.txt` and `gzip 16-23!.txt` include the newly verified legacy captures. The shared cache now contains the three observations previously held only in local archives.

### Follow-up on the unresolved captures

The second review compared the archived switch responses with the bare invocation. It resolved 75 previously inconclusive pairs and corrected one existing result. The remaining 43 pairs include 17 identical responses without a verified state signature, 13 differing switch responses, ten silent pairs and three diagnostics. The [per-command review](EMPTY_HELP_COVERAGE_BY_COMMAND.md) lists all 106 commands, including the APIs where each service was absent.

- `dumpsys adb` returns the same no-commands notice for both help switches on every tested API from 29 through 37.1. The bare invocation returns the ADB manager state. These observations now form one no-help range.
- `dumpsys media.metrics --help` returns a complete option list on APIs 30 through 37.1. The normalizer removes the trailing NUL found in this specific help response. All ten normalized pages match byte for byte. The published help replaces the API 35 empty page. APIs 26 through 29 retain their verified no-help result.

In the updated catalog, 1,158 of the 1,279 listed service/API pairs have verified state without help, 63 are registered and silent, and 15 have independent help.
