# Blind help discovery pilot

The November 27, 2026 pilot selected 30 unpublished binary names from the saved inventory on APIs 27, 30, and 35. None had an explicit generation rule. The selection was frozen before execution. The first pass used the current generator defaults, including the bounded bare command followed by `--help` when needed. All three AVDs ran in read-only mode.

The sample consists primarily of shell utilities. Twenty-six names were eligible on all three APIs. Four names were held on all three APIs based on their expected operational behavior. This was a selected sample and has no estimate of coverage for the full shell inventory.

| Outcome | First pass | After offline replay |
| --- | ---: | ---: |
| Captures with verified help | 75 | 78 |
| Commands verified to work without help | 0 | 0 |
| Executed captures requiring review | 3 | 0 |
| Cases held before execution | 12 | 12 |
| Total planned command/API cases | 90 | 90 |
| Capture timeouts | 0 | 0 |

The baseline recovered help for 75 of the 78 executed cases (96.2%), or 75 of the 90 planned cases (83.3%). It selected `--help` for all 75. The first pass saved 156 probe attempts. Three bare `yes` invocations were stopped at the 1,000-character sample limit. Three bare `bzip2` invocations ended with binary output. The later `--help` probes succeeded for both commands. The `bunzip2`, `bzcat`, and `bzip2` captures share the compressor's help heading.

## Review and replay

All three unresolved cases belonged to `ulimit`. A bare invocation printed the active limit. The `--help` invocation printed an unknown-option diagnostic and then a usage line for the builtin with a shell prefix. The generator now recognizes a matched shell-prefixed diagnostic and usage line for the invoked command, removes the prefix from the synopsis, and retains the rejected switch in diagnostics. Replaying the original captures recovered the three pages. The API 35 synopsis differs from the earlier APIs. No emulator relaunch was needed. [AOSP mksh option handling](https://android.googlesource.com/platform/external/mksh/+/refs/heads/android15-automotiveos-dev/src/ulimit.c)

The held commands were `fallocate`, `fsck.f2fs`, `mktemp`, and `wificond`. They cover file allocation, file system checking, temporary file creation, and a system daemon. Their selection records the reason for holding each command. The hold applies to this experiment.

The pilot data is under `AdbHelp/.raw-adb-help/discovery-blind-30`. From the repository root, verify the original captures and replay the three changed results with these commands.

```powershell
$pilot = '.\AdbHelp\.raw-adb-help\discovery-blind-30'
python -I "$pilot/Audit.py"
& "$pilot/Replay.ps1"
```

## Boot control HAL follow-up

Offline inspection covered the installed Google APIs x86_64 vendor images for APIs 30–34. It found 180 VINTF manifest files and fragments across the five images. None declared `android.hardware.boot` or `IBootControl`, and the vendor file listings had no matching Boot Control implementation paths. The sole vendor APEX identified by the scan was Widevine on API 34. These observations agree with the earlier runtime errors from `bootctl` on those images. The five runtime captures remain blocked. The inspected paths and manifest results are in the local `boot-hal-images.json` report. [VINTF manifest loading](https://source.android.com/docs/core/architecture/vintf/objects#device-manifest) · [AOSP BootControl client](https://android.googlesource.com/platform/hardware/interfaces/+/1de834a671dffc17dbd9a01956203016ae34e4e6/boot/aidl/client/BootControlClient.cpp)

## Held command follow-up

The follow-up used the same APIs. `toybox --help mktemp` and `toybox --help fallocate` returned six valid help captures. Toybox routes these queries to its help dispatcher. A bare `fsck.f2fs` reaches the missing-device check on the reviewed implementations. The three emulator shells returned exit code 127 even though the saved inventories include the name. `getprop init.svc.wificond` reported `running` on all three. The reviewed `wificond` entry point starts the service directly, with no help parser. [Toybox dispatcher](https://android.googlesource.com/platform/external/toybox/+/8d95074/main.c) · [F2FS argument check](https://android.googlesource.com/platform/external/f2fs-tools/+/a9066a4e23ec95265941e69eed12a2c1306d1527/fsck/main.c#799) · [Wificond entry point](https://android.googlesource.com/platform/system/connectivity/wificond/+/refs/tags/android-17.0.0_r1/main.cpp)

The same run queried DeviceConfig through its read-only shell interface. API 30's `device_config list` succeeded with an empty output on the tested build. On API 35, `device_config list_namespaces` listed 108 names and `device_config list_namespaces --public` listed eight. The exact names and build fingerprints are in the local `held-followup/device-config-namespaces.json` report. The 108 names match the complete set of `NAMESPACE_*` string constants in the Android 15.0.0_r1 ConfigInfrastructure source. The shell handler enumerates those fields by reflection for the full list and uses `getPublicNamespaces()` for the public list. [Android 15 declarations](https://android.googlesource.com/platform/packages/modules/ConfigInfrastructure/+/refs/tags/android-15.0.0_r1/framework/java/android/provider/DeviceConfig.java#87) · [Android 15 shell handler](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/packages/SettingsProvider/src/com/android/providers/settings/DeviceConfigService.java#463)

The Android 10 and 11 framework namespaces are declared in `DeviceConfig.java` in `frameworks/base`. [Android 10 declarations](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-10.0.0_r1/core/java/android/provider/DeviceConfig.java#73) · [Android 11 declarations](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-11.0.0_r1/core/java/android/provider/DeviceConfig.java#74)

The individual namespace follow-up ran `device_config list NAMESPACE` for every declared name, using the Android 10 and 11 source lists and the API 35 AVD's own list. All 176 calls returned exit code 0. API 29 had 28 empty results and API 30 had 40. API 35 returned keys for 60 namespaces and empty output for 48. For example, `clipboard` returned `auto_clear_enabled` and `auto_clear_timeout`. The namespace statuses, key names, and build fingerprints are in the local `held-followup/device-config-namespace-probe-results.json` report.

## Published shell utility help

The catalog now contains 84 verified pages for 28 commands on APIs 27, 30, and 35. Each page covers exactly one sampled API. The batch compared 56 adjacent observations in the sampled histories. Twelve were byte-identical, and 44 produced diffs. Flash received the full sampled history for each of the 23 commands that needed classification. Pro reviewed the four uncertain transitions. The reports account for 27 requests with a combined peak-cost estimate of USD 0.12 based on returned usage.

| Transition | Accepted label | Source finding |
| --- | --- | --- |
| `fallocate` 30 → 35 | `SAME-MISCELLANEOUS` | The option specification and allocation call are unchanged. [Android 11 code](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-11.0.0_r1/toys/other/fallocate.c#7) · [Android 15 code](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-15.0.0_r1/toys/other/fallocate.c#7) |
| `hwclock` 30 → 35 | `DIFFERENT-FEATURE_UPDATED` | The default device lookup and the timezone-setting syscall changed. [Android 11 code](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-11.0.0_r1/toys/other/hwclock.c#82) · [Android 15 code](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-15.0.0_r1/toys/other/hwclock.c#44) |
| `pidof` 27 → 30 | `DIFFERENT-FEATURE_ADDED` | The later parser accepts `-x` for script matching. [Android 8.1 code](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-8.1.0_r1/toys/lsb/pidof.c#8) · [Android 11 code](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-11.0.0_r1/toys/lsb/pidof.c#8) |
| `setsid` 30 → 35 | `DIFFERENT-FEATURE_UPDATED` | Repeating `-c` now requests control of a terminal already assigned to another session. [Android 11 code](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-11.0.0_r1/toys/other/setsid.c#41) · [Android 15 code](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-15.0.0_r1/toys/other/setsid.c#46) |

The final offline replay reused the original responses alongside the reviewed labels. It made zero provider requests and left zero pending comparisons. The published pages match the staging manifest by SHA-256. From the repository root, verify the pages or read the saved reviews offline.

```powershell
$pilot = '.\AdbHelp\.raw-adb-help\discovery-blind-30'
python -I "$pilot/Publish.py"
(Get-Content "$pilot/processing/review-paid.json" -Raw | ConvertFrom-Json).reviews |
    Select-Object command, status, reviewer
```

## Android-specific discovery pilot

The second sample used the same generator defaults on APIs 29, 33, and 35. Seven of 30 names were eligible for the live probe. The other 23 include daemons, operational tools, and two candidates whose argument handling could not be verified across the sample. The selection was saved before execution. All three emulators ran in read-only mode and were shut down by the exporter.

| Outcome | Command/API cases |
| --- | ---: |
| Help captured | 9 |
| Execution failed | 6 |
| Operational listing without independent help | 3 |
| Unavailable to the shell | 3 |
| Held before execution | 69 |
| Total planned | 90 |

The nine help captures came from bare `dmctl`, `linker_asan64`, and `ndc` on all three APIs. There were no probe timeouts across the 30 attempts. The help rate was 42.9% of the 21 executed cases, and sample selection limits comparison with the 96.2% utility result.

`toolbox` listed its applets without arguments and rejected `--help` as an applet name. The generator marked those three cases unresolved. The outputs support treating the bare invocation as a list query. `vdc` was listed on APIs 33 and 35, but shell execution returned 127 on all three APIs. API 29 only produced a partial live binary inventory because of permission errors. [AOSP Toolbox dispatch](https://android.googlesource.com/platform/system/core/+/e925245/toolbox/toolbox.c)

Both `app_process` entry points returned exit code 134 with a Dalvik cache ownership error for both attempted forms. The source reaches cache setup before the missing-class usage path. The generator now excludes these two binaries from both automatic probes, and dry runs in PowerShell 5.1 and 7 show the exclusion. [AOSP app_process entry point](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/android15-platform-release/cmds/app_process/app_main.cpp#311)

The Android pilot captures are saved locally. The following commands show their statuses and read one captured help page.

```powershell
$capture = '.\AdbHelp\.raw-adb-help\android-discovery-pilot\capture'
foreach ($api in '29', '33', '35') {
    $apiData = Get-Content "$capture/metadata/api-$api.json" -Raw | ConvertFrom-Json
    $apiData.commands.PSObject.Properties |
        Select-Object @{n='API';e={$api}}, Name, @{n='Status';e={$_.Value.status}}
}
Get-Content "$capture/.raw-adb-help/35/shell/dmctl/dmctl.txt"
```

### Publication and Toolbox replay

Nine verified help pages for `dmctl`, `linker_asan64`, and `ndc` are published under `commands/android/specialized`, with one page per sampled API. Three comparisons showed changes. Between the API 29 and API 33 samples, `dmctl` gained five dispatch entries and the linker gained `--list`. API 35 added `message` and `ima` to `dmctl`. The API 35 help also added `replace`, which the Android 13 dispatch table already supported. The three `ndc` captures were identical. The batch used source-based decisions and made no provider requests. [Android 10 dmctl](https://android.googlesource.com/platform/system/core/+/refs/tags/android-10.0.0_r1/fs_mgr/tools/dmctl.cpp#338) · [Android 13 dmctl](https://android.googlesource.com/platform/system/core/+/refs/tags/android-13.0.0_r1/fs_mgr/tools/dmctl.cpp#524) · [Android 15 dmctl](https://android.googlesource.com/platform/system/core/+/refs/tags/android-15.0.0_r1/fs_mgr/tools/dmctl.cpp#633) · [Android 13 linker](https://android.googlesource.com/platform/bionic/+/refs/tags/android-13.0.0_r1/linker/linker_main.cpp#777)

The Toolbox rule runs the bare list query from API 26 onward. The Android 7.1.1 release source prints a banner, and the Android 8.0 release source enumerates applets. The replay of the API 29, 33, and 35 captures found 1, 5, and 5 applets respectively, excluding the dispatcher itself. A complete list records `VALID_NO_HELP` with an empty help file and preserves the list in the raw capture. The rule has no child help template because arguments are passed directly to the named applet. [Android 7.1.1 Toolbox](https://android.googlesource.com/platform/system/core/+/refs/tags/android-7.1.1_r1/toolbox/toolbox.c) · [Android 8.0 Toolbox](https://android.googlesource.com/platform/system/core/+/refs/tags/android-8.0.0_r1/toolbox/toolbox.c#48)

```powershell
$pilot = '.\AdbHelp\.raw-adb-help\android-discovery-pilot'
python -I "$pilot/Publish.py"
Get-Content '.\AdbHelp\commands\android\specialized\dmctl\dmctl 35.txt'
$toolbox = (Get-Content "$pilot/toolbox-replay/metadata/api-35.json" -Raw | ConvertFrom-Json).commands.'shell toolbox'
$toolbox | Select-Object status, discovery
(Get-Content "$pilot/toolbox-replay/.raw-adb-help/35/$($toolbox.captures[0].path)" -Raw |
    ConvertFrom-Json).capture.output
```

## Source-reviewed specialized tools

The next pilot reviewed 12 tools against the Android 16 and 17 release sources. It ran nine tools on the read-only API 36 and 37.0 emulators and held three after checking their entry points. Each eligible invocation was selected before execution. The table summarizes both builds.

| Command | Invocation | Result |
| --- | --- | --- |
| `bu` | `bu --help` | Help on stderr in both builds. Offline replay recovered the Android 16 synopsis and the Android 17 help with its deprecation warning recorded as a diagnostic. [Android 16 entry point](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-16.0.0_r1/cmds/bu/src/com/android/commands/bu/Backup.java#58) · [Android 17 entry point](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-17.0.0_r1/cmds/bu/src/com/android/commands/bu/Backup.java#100) |
| `requestsync` | `requestsync --help` | Help on stderr. The help branch returns before the sync operation. A bare invocation uses the default sync action. [Argument parsing](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-17.0.0_r1/cmds/requestsync/src/com/android/commands/requestsync/RequestSync.java#138) |
| `settaskprofile` | `settaskprofile` | Help on stderr with exit code 1. The argument-count check returns before attempting to apply a profile. [Entry point](https://android.googlesource.com/platform/system/core/+/refs/tags/android-17.0.0_r1/libprocessgroup/tools/settaskprofile.cpp#33) |
| `vr` | `vr` | Help on stdout. The inherited command runner prints usage before dispatch when there are no arguments. [Usage](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-17.0.0_r1/cmds/vr/src/com/android/commands/vr/Vr.java#48) · [Base runner](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-17.0.0_r1/core/java/com/android/internal/os/BaseCommand.java#52) |
| `incident_helper`, `kcmdlinectrl`, `mtectrl`, `prefetch` | `-h`, bare, bare, and `--help`, respectively | All eight command/API cases were listed in the inventory but inaccessible or missing when invoked from the shell. The reviewed code has a usage path for each invocation. [Incident helper](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-17.0.0_r1/cmds/incident_helper/src/main.cpp#84) · [Kernel command-line control](https://android.googlesource.com/platform/system/extras/+/refs/tags/android-17.0.0_r1/kcmdlinectrl/kcmdlinectrl.cc#136) · [Memory tagging control](https://android.googlesource.com/platform/system/extras/+/refs/tags/android-17.0.0_r1/mtectrl/mtectrl.cc#313) · [Prefetch parser](https://android.googlesource.com/platform/system/core/+/refs/tags/android-17.0.0_r1/init/libprefetch/prefetch/src/args/args_argh.rs#307) |
| `tradeinmode` | `tradeinmode`, `tradeinmode --help` | Both probes failed. The first returned `Expected command` and the second returned `Command not available` on both builds. The reviewed dispatchers have no help branch. [Dispatcher](https://android.googlesource.com/platform/packages/apps/DeviceDiagnostics/+/refs/tags/android-17.0.0_r1/tradeinmode/src/com/android/devicediagnostics/commands/Commands.kt#80) |
| `abb`, `gsid`, `misctrl` | Held | `abb` reads internal Binder bridge protocol frames from stdin. `gsid` enters its service loop. `misctrl` ignores arguments and writes its control message. These entry points are excluded from generic help discovery. [ADB Binder bridge](https://android.googlesource.com/platform/packages/modules/adb/+/refs/tags/android-17.0.0_r1/daemon/abb.cpp#84) · [GSI daemon](https://android.googlesource.com/platform/system/gsid/+/refs/tags/android-17.0.0_r1/daemon.cpp#49) · [Misc control entry point](https://android.googlesource.com/platform/bootable/recovery/+/refs/tags/android-17.0.0_r1/bootloader_message/misctrl_main.cpp#81) |

The catalog gained eight verified pages for the four help-producing tools. It uses separate pages for the two tested levels and makes no coverage claim for API 36.1. The only text diff belonged to `bu`. Both handlers already use stdout for backup and stdin for restore and support widget and compression options. The Android 17 handler displays usage before the per-user availability check and also surfaces unknown backup options on stderr. This changes CLI behavior alongside the help corrections. The classification used source evidence and required no provider calls. [Android 16 parser](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-16.0.0_r1/cmds/bu/src/com/android/commands/bu/Backup.java#58) · [Android 17 parser](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-17.0.0_r1/cmds/bu/src/com/android/commands/bu/Backup.java#100)

The following commands verify published page hashes and show the corrected `bu` capture metadata. They run offline from the repository root.

```powershell
$pilot = '.\AdbHelp\.raw-adb-help\specialized-source-pilot'
python -I "$pilot/Publish.py"
foreach ($api in '36', '37.0') {
    (Get-Content "$pilot/verified/metadata/api-$api.json" -Raw | ConvertFrom-Json).commands.'shell bu' |
        Select-Object status, helpSwitch, helpChannel, document
}
```

## API range and root follow-up

The publisher now treats APIs 36.1 and 37.1 as known boundaries even when they are missing from a preview. An identical capture on API 36 and API 37.0 produces two pages when the history lacks API 36.1. When the three levels are present and their help is equivalent, the publisher may group them. The rule that skips API 20 is preserved.

The range audit verified all 541 published shell help range filenames against groups from saved manifests, matching the command, access mode, page hash, and every API in the claimed span. This includes 166 ranges that cover API 36.1. The three `36-37.0` pages for `librank`, `procrank`, and `showmap` have observations for all three levels in their original manifest. They were published as subsets of larger verified ranges.

The AOSP API 36 `userdebug` emulator ran the same four source-reviewed help invocations first with UID 2000 and then with UID 0. All four normal shell invocations returned 127, and the corresponding path checks reported permission denied. All four privileged invocations returned valid help. The run restored UID 2000 and stopped the emulator. The pages apply to the recorded AOSP build. The earlier API 37.0 shell-only results are unchanged.

| Command | Help invocation | Help channel |
| --- | --- | --- |
| `incident_helper` | `incident_helper -h` | stdout. The raw capture retains a startup notice on stderr. |
| `kcmdlinectrl` | `kcmdlinectrl` | stderr |
| `mtectrl` | `mtectrl` | stderr |
| `prefetch` | `prefetch --help` | stdout |

Four pages were published under their respective `root/` directories. The capture metadata records `requiresRoot: true`, the source fingerprint, and references to the paired permission denial and privileged output. The processing manifest also records the implementation source URL.

Run these checks from the repository root. They use saved records and do not start an emulator.

```powershell
$pilot = '.\AdbHelp\.raw-adb-help\api-range-and-root-check'
.\AdbHelp\tests\Test-AdbHelpApiRanges.ps1
python -I "$pilot/Audit-Ranges.py"
python -I "$pilot/Publish-Root.py"
(Get-Content "$pilot/capture/metadata/api-36.json" -Raw | ConvertFrom-Json).commands.PSObject.Properties |
    Select-Object Name, @{n='RequiresRoot';e={$_.Value.requiresRoot}}, @{n='HelpChannel';e={$_.Value.rootHelp.helpChannel}}
```

### Automatic root retry on API 36.1

The exporter now checks the path of a listed binary when an explicit help probe returns exit code 127 and `-RetryHelpAsRoot` is enabled. It reuses the exact configured arguments when the path check returns permission denied. It preserves the original shell reply, the path-check capture, and the privileged reply. Selecting a custom `-AvdDirectory` also supplies that directory to the emulator launcher.

The Google APIs x86_64 `userdebug` image for API 36.1 returned valid root help for `incident_helper`, `kcmdlinectrl`, `mtectrl`, and `prefetch`. Each shell invocation returned 127 and each path check reported permission denied. The exporter verified UID 2000 before each retry, UID 0 during the retry, and UID 2000 after restoring normal access. It stopped the owned emulator and confirmed both ports were released.

Each root help document is byte-identical to its API 36 counterpart. Four published `36-36.1` ranges replace the four earlier single-API pages. The publication archived the earlier copies and verified their hashes. Both API metadata files retain their separate build fingerprints and `requiresRoot: true` evidence. No provider calls were needed. The API 36.1 `incident_helper` channel was recovered by replaying the original split capture with the updated channel detection.

Use these commands from the repository root to check the local results offline.

```powershell
$pilot = '.\AdbHelp\.raw-adb-help\root-retry-api36_1'
.\AdbHelp\tests\Test-AdbListedNotFound.ps1
python -I "$pilot/Publish-RootRanges.py"
(Get-Content "$pilot/capture/metadata/api-36.1.json" -Raw | ConvertFrom-Json).commands.PSObject.Properties |
    Select-Object Name, @{n='RequiresRoot';e={$_.Value.requiresRoot}}, @{n='HelpChannel';e={$_.Value.rootHelp.helpChannel}}
```

### Root help cache reuse

The first API 36.1 run populated the cache under the current generator version. The second run on the same AVD reused all four results and issued zero help probes or root transitions. It still started the emulator to verify the build identity. Both runs shut down the owned emulator.

Reuse requires the matching AVD, build fingerprint, generation rules, and generator version. The exporter verifies the normal captures and the root evidence, including the denial, the privileged invocation, and its resulting document. The offline checks reject changes to each privileged artifact and to the build and rules identifiers.

```powershell
.\AdbHelp\tests\Test-AdbListedNotFound.ps1
& '.\AdbHelp\.raw-adb-help\root-cache-api36_1\Verify-Cache.ps1'
```
