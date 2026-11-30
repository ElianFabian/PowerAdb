# Dumpsys service help

## API 35 inventory

November 25, 2026. The API 35 emulator listed 281 distinct services. The exporter tested the configured service help switches in a read-only emulator with a five-second timeout and a 1 MiB output cap per probe. It closed the emulator after the run. The results below count services and exclude the parent help page. [Native run summary](../../.raw-adb-help/dumpsys-api35-pilot/.raw-adb-help/runs/20261125T132904855Z-317d882b/summary.json)

| Result | Services |
| --- | ---: |
| Independent help captured | 13 |
| Runtime output without help | 12 |
| Inconclusive | 254 |
| Probe failed | 2 |

`activity`, `appops`, `batterystats`, `dropbox`, `jobscheduler`, `meminfo`, `package`, `permissionmgr`, `procstats`, `settings`, and `window` accepted `-h`. `autofill` and `content_capture` returned help with `--help`. The last two and `permissionmgr` were recovered by accepting precise one-line usage synopses and replaying the original captures offline.

`dbinfo` reached the output cap. `phone` returned a permission diagnostic. The inconclusive cases have per-service status and capture references in the metadata. The inventory does not put them in the independent-help review queue. [Reassessed API 35 metadata](../../.raw-adb-help/dumpsys-api35-reassessed/metadata/api-35.json)

Processing the reassessed captures in isolation wrote 14 nonempty help pages, including the parent, and 12 empty pages for confirmed runtime output without help. The processed service pages use the existing `commands/android/common/dumpsys/subcommands/<service>/` layout. This preview contains a single API, so processing required no model calls. [Processed manifest](../../.raw-adb-help/dumpsys-api35-reassessed/processed/091722b9f9f80c1a478c61f02c5aa729a26db87950f65e6ef3dafe657c0bb6ac/manifest.json)

To plan the same API 35 scan, run the following from the repository root. Add `-Execute` to perform the scan. Use a separate output root to keep this pilot isolated from other generation runs.

```powershell
$pilotRoot = Join-Path (Resolve-Path .\AdbHelp) '.raw-adb-help/dumpsys-api35-repeat'
.\AdbHelp\scripts\Export-RawAdbData.ps1 -Root $pilotRoot -ApiLevels 35 -AvdName Pixel_8_Pro_API_35 -AllDumpsysServices -ReadOnly -TimeoutSec 5
```

## Cross-API coverage

November 26, 2026. The 13 services with verified help on API 35 were selected for read-only probes on APIs 24, 30, and 37.1. The table counts only service children. The parent was also captured on all three APIs.

| API | Selected | Help saved | Empty document | Absent from the service list |
| --- | ---: | ---: | ---: | ---: |
| 24 | 13 | 9 | 0 | 4 |
| 30 | 13 | 12 | 1 | 0 |
| 37.1 | 13 | 13 | 0 | 0 |
| Total | 39 | 34 | 1 | 4 |

API 24 did not list `autofill`, `content_capture`, `permissionmgr`, or `settings`. These observations describe the tested build. They do not create empty help pages.

API 24 `dropbox` rejected both help switches and printed database entries. Older AOSP showed that the service appends a synopsis only when invoked without arguments. The follow-up probe verified that behavior. It saves the final synopsis and records the removed runtime prefix in the capture assessment. The probe is bounded and scoped to API 24. [AOSP footer](https://android.googlesource.com/platform/frameworks/base/+/android-7.1.2_r36/services/core/java/com/android/server/DropBoxManagerService.java#484) · [Follow-up execution log](../../.raw-adb-help/dumpsys-service-coverage/.raw-adb-help/runs/20261126T130641773Z-21457d0b/events.jsonl)

On API 30, `permissionmgr` returned the same permission-controller dump for both help switches. Replaying the original captures with the runtime signature produced `VALID_NO_HELP` and a zero-byte help document. API 35 and 37.1 still return independent help.

The audit matched 55 saved probe attempts across the four APIs to native log events and verified all 48 service document hashes and normalized texts. Manual review resolved all 19 diffs. The `jobscheduler --proto` and `meminfo --logstats`/`--unreachable` cases document already implemented options. The tag filter in `dropbox` remained usable even when the newer synopsis omitted it. [JobScheduler source](https://android.googlesource.com/platform/frameworks/base/+/9e6c6ca843de25a488a57f62a1d945b2179576dc/apex/jobscheduler/service/java/com/android/server/job/JobSchedulerService.java) · [Meminfo source](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/android15-release/services/core/java/com/android/server/am/ActivityManagerService.java#12525) · [Dropbox filter source](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/android11-mainline-release/services/core/java/com/android/server/DropBoxManagerService.java#706)

Processing used the reviewed labels and made no model calls. It produced a cache hit on repeat with zero pending comparisons. The reference gained 35 service pages under `commands/android/common/dumpsys/subcommands/`. All 13 existing API 35 pages matched the verified output. [Original batch log](../../.raw-adb-help/dumpsys-service-coverage/.raw-adb-help/runs/20261126T130355877Z-66daa236/events.jsonl) · [Processed manifest](../../.raw-adb-help/dumpsys-service-coverage/staged/e7c9dd997969ab3d6ef2db21a008d9be81144510f3899f6e737f8fb4fbbab394/manifest.json)

## API 25, 29, 33, and 36.1

The follow-up selected the same services on four more read-only emulators.

| API | Selected | Nonempty help | Registered and silent | Absent from the service list |
| --- | ---: | ---: | ---: | ---: |
| 25 | 13 | 9 | 0 | 4 |
| 29 | 13 | 11 | 0 | 2 |
| 33 | 13 | 12 | 1 | 0 |
| 36.1 | 13 | 13 | 0 | 0 |
| Total | 52 | 45 | 1 | 6 |

API 25 had the same four unlisted services as API 24. API 29 listed `autofill` and `settings` and still omitted `content_capture` and `permissionmgr`. The bare `dropbox` probe recovered the same synopsis on API 25 as on API 24. API 29 accepted `-h` and returned dedicated help. The transition check below locates the first successful probe at API 26.

API 33 listed `permissionmgr`. Both help switches and the bare invocation completed silently with exit code zero. The generator now records `REGISTERED_NO_OUTPUT` for that case with the verified list and three invocations. Its empty generation document and status remain in the capture metadata. The processed manifest preserves the status. API 30 produced a runtime dump and API 35 returned help.

The audit matched 53 retained service attempts to native events and verified 46 document hashes. Manual review recorded 19 new diff decisions and reused 10. Processing all eight APIs produced 78 reference pages with zero pending diffs. It added 45 files and archived 15 superseded filenames after checking that each replacement retained the earlier API coverage. The processor reused the staged snapshot on repeat and made no model calls. [Execution log](../../.raw-adb-help/dumpsys-service-coverage-next/.raw-adb-help/runs/20261126T132539866Z-a49c1af2/events.jsonl) · [Follow-up log](../../.raw-adb-help/dumpsys-service-coverage-next/.raw-adb-help/runs/20261126T132823771Z-1802f476/events.jsonl) · [Processed manifest](../../.raw-adb-help/dumpsys-service-coverage-next/staged/0cbbbe8ea6813d8139391ed7c75e0da4884c65997471594be0967bc9737b0784/manifest.json)

## Help switch transition check

`dumpsys dropbox -h` completed with exit code zero and returned its dedicated help on APIs 26, 27, and 28. Its normalized help is byte-identical on APIs 26 through 29. API 25 rejected the switch, so the transition occurs at API 26 on the tested builds. [Dropbox probe log](../../.raw-adb-help/dumpsys-transition-check/.raw-adb-help/runs/20261126T133643090Z-15674c76/events.jsonl)

API 34 listed `permissionmgr`. The initial `-h` and `--help` probes returned zero bytes with exit code zero. A follow-up confirmed the same result for both switches and the bare invocation. API 34 now shares the registered no-output rule with API 33. API 35 remains the earliest tested build that returned permission-manager help. [Initial API 34 log](../../.raw-adb-help/dumpsys-transition-check/.raw-adb-help/runs/20261126T133735083Z-4b8b039a/events.jsonl) · [Bare probe and list verification](../../.raw-adb-help/dumpsys-transition-check/.raw-adb-help/runs/20261126T133834520Z-00146faf/events.jsonl)

The Android 7.1 release source appends the synopsis during a bare `dropbox` dump. Android 8 adds a branch for `-h` and `--help` that prints the standalone help and returns before dumping entries. The Android 10 handler still checks dates and tags, even though the dedicated help synopsis omits the tag operand. This source check changes the reviewed API 25 to 29 label to `DIFFERENT-FEATURE_ADDED`. [Android 7.1 handler](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-7.1.2_r1/services/core/java/com/android/server/DropBoxManagerService.java#L351-L485) · [Android 8 handler](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-8.0.0_r1/services/core/java/com/android/server/DropBoxManagerService.java#L370-L387) · [Android 10 filter](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-10.0.0_r1/services/core/java/com/android/server/DropBoxManagerService.java#L584-L595)

Android 14's `PermissionManagerService` inherits Binder's empty default dump implementation. Android 15 overrides `dump()` and delegates it to the permission implementation. The implementation selected on Android 15 recognizes the app-ID and package selectors and prints the usage synopsis from its fallback branch. Both `-h` and `--help` fall into that branch. [Android 14 service](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-14.0.0_r1/services/core/java/com/android/server/pm/permission/PermissionManagerService.java) · [Binder default](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-14.0.0_r1/core/java/android/os/Binder.java#L1045-L1051) · [Android 15 delegate](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-15.0.0_r1/services/core/java/com/android/server/pm/permission/PermissionManagerService.java#L1741-L1745) · [Usage branch](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-15.0.0_r1/services/permission/java/com/android/server/permission/access/permission/PermissionService.kt#L2018-L2058)

## API 36 and 37.0 coverage

November 27, 2026. Both read-only emulators listed the 13 services with previously verified help. All 26 selected service/API cases returned help. The two parent captures also returned help. The processor included all saved histories for the selected services. Source review resolved the two new `batterystats` transitions, and the run made zero model requests.

- API 36 adds `--accumulated` to the battery usage query. [Android 16 parser](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-16.0.0_r1/services/core/java/com/android/server/am/BatteryStatsService.java#3346)
- API 36.1 adds `--sync` and indents `--accumulated` under `--usage` to show its existing relationship to the query. [Android 16 QPR2 parser](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/android16-qpr2-release/services/core/java/com/android/server/am/BatteryStatsService.java#3272)

The catalog gained 26 pages for these API levels. The publication keeps one page per new observation and preserves the existing filenames.

### Review of the API 35 captures

The audit verified the capture hashes for the 254 inconclusive and two failed services and grouped them by observed output.

| Probe pattern | Services |
| --- | ---: |
| Both switches returned identical nonempty output | 116 |
| Both completed silently with exit code zero | 97 |
| Both returned different nonempty output without a recognized help marker | 28 |
| At least one output contained a possible help marker | 7 |
| One or both switches returned an argument rejection | 6 |
| Output cap | 1 |
| Permission diagnostic | 1 |

The seven marker cases included one complete help block from `dumpsys binder_calls_stats -h`. The Android 15 handler prints a service-specific options block and returns when it sees `-h`. The generator now recognizes a complete block with that heading structure and the exact service name. It rejects the same block if it names another service or is followed by runtime data. Offline replay recovered the help, and the API 35 page was published. The other grouped signals are available for follow-up. In particular, an exit code of zero with no output on both switches does not establish what the service would do without arguments. [Binder calls stats handler](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/BinderCallsStatsService.java#349)

The inventory cross-check prepared 12 specialized command families for source review on APIs 36 and 37.0. These candidates have no saved result for either API in the scanned metadata. The list is a review input, with probe selection pending.

From the repository root, these commands verify the published pages, summarize the API 35 groups, and show the next batch. They run offline.

```powershell
$pilot = '.\AdbHelp\.raw-adb-help\dumpsys-modern-coverage'
python -I "$pilot/Publish.py"
Get-Content "$pilot/api35-unresolved-patterns.json" -Raw | ConvertFrom-Json |
    Select-Object count, signature, example
(Get-Content "$pilot/specialized-next-batch.json" -Raw | ConvertFrom-Json).commands |
    Select-Object command, candidateApis
Get-Content '.\AdbHelp\commands\android\common\dumpsys\subcommands\binder_calls_stats\dumpsys binder_calls_stats 35.txt'
```

### Identical-output sample

The sample checked eight of the 116 services that returned identical nonempty output for `-h` and `--help`. Both saved captures for each service were complete, returned exit code zero, and matched their recorded hashes. The Android 15 handlers explain three distinct outcomes.

| Services | Meaning of the output |
| --- | --- |
| `DockObserver` | Both switches reach a fallback help block listing two actions and the operand for the first action. The bare dump has its own state branch. [DockObserver dispatcher](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/DockObserver.java#390) |
| `adb` | Both switches reach a short unsupported-argument fallback. The state dump follows a separate branch for a bare invocation or a recognized argument. [ADB service dispatcher](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/adb/AdbService.java#579) |
| `account`, `ambient_context`, `app_hibernation`, `network_score`, `vcn_management`, `uimode` | The captured output describes service state. The handlers either ignore the switches or enter their usual state-dump branch. [Account Manager](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/accounts/AccountManagerService.java#5526) · [Ambient Context](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/ambientcontext/AmbientContextManagerService.java#672) · [App Hibernation](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/apphibernation/AppHibernationService.java#919) · [Network Score state and delegate](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/NetworkScoreService.java#886) · [VCN Management](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/VcnManagementService.java#1329) · [UI Mode](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/UiModeManagerService.java#985) |

The review uses matching output to prioritize source inspection. A state dump can be confirmed when the captured response matches a verified state-rendering branch. A fallback that documents action syntax needs its own help rule. The sample decisions are recorded for follow-up. The remaining 108 services retain their original classification.

```powershell
$review = '.\AdbHelp\.raw-adb-help\dumpsys-api35-identical-review'
python -I "$review/Audit-Sample.py"
Get-Content "$review/sample-review.json" -Raw | ConvertFrom-Json |
    Select-Object service, outcome, source
```

### Replay with source-reviewed rules

The API 35 registry now recognizes the complete `DockObserver` fallback as help and records `switchAccepted: false`. An exact fallback can therefore be saved without claiming that the service implements the switch. For each of the six services with verified state output, both help probes must complete successfully and match that service's state signature. The generator records `VALID_NO_HELP` and saves an empty page. The archived replay produced one help page and six empty pages, all published under `commands/android/common/dumpsys/subcommands`. `dumpsys adb` retained its earlier status because the archived probes only show an unsupported-argument fallback.

The second sample contained 12 previously unreviewed services from the identical-output group. The rules automatically resolved zero of the 12 when replayed without a source-backed signature for those services. A batch scan of the Android 15 Java syntax trees found seven dump overrides that do not read their argument array. The remaining five reference or forward it. This narrows the next review to checking that the seven archived outputs actually match the state-rendering code, and examining the five argument-handling paths separately. The batch scan does not change generation metadata. [Example without argument references](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/dreams/DreamManagerService.java#881) · [Example that consumes arguments](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/powerstats/PowerStatsService.java#222)

From the repository root, verify the published pages and inspect the replay and source triage. These commands run offline.

```powershell
$review = '.\AdbHelp\.raw-adb-help\dumpsys-api35-identical-review'
python -I "$review/Publish-Reviewed.py"
Get-Content "$review/replay-results.json" -Raw | ConvertFrom-Json |
    Select-Object service, selection, before, after
Import-Csv "$review/followup-source-triage.tsv" -Delimiter "`t"
Get-Content '.\AdbHelp\commands\android\common\dumpsys\subcommands\DockObserver\dumpsys DockObserver 35.txt'
```

### State signatures for the 12 follow-up services

The Android 15 source review matched the saved output of all 12 services to their state-rendering branches. Seven dump methods ignore the argument array. The other five check format selectors and render text for both captured help switches. Each API 35 rule requires both complete captures to match a signature from that service.

| Services | State evidence |
| --- | --- |
| `color_display`, `dreams`, `media_router`, `trust` | Service-specific header followed by current state fields. [Color Display](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/display/color/ColorDisplayService.java#1112) · [Dreams](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/dreams/DreamManagerService.java#336) · [Media Router](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/media/MediaRouterService.java#377) · [Trust](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/trust/TrustManagerService.java#1892) |
| `hardware_properties`, `looper_stats`, `pinner` | Hardware measurements, the Looper Stats CSV header, and the pinned-byte total, respectively. The Pinner signature requires the complete one-line total observed in this sample. [Hardware Properties](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/HardwarePropertiesManagerService.java#136) · [Looper Stats](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/LooperStatsService.java#106) · [Pinner](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/PinnerService.java#1426) |
| `appwidget`, `biometric`, `fingerprint`, `powerstats`, `statusbar` | Their format checks send both help switches to the ordinary text path. The signatures match providers, sensor state, power entities, or display state. [AppWidget](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/appwidget/java/com/android/server/appwidget/AppWidgetServiceImpl.java#885) · [Biometric](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/biometrics/BiometricService.java#937) · [Fingerprint](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/biometrics/sensors/fingerprint/FingerprintService.java#649) · [Power Stats](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/powerstats/PowerStatsService.java#222) · [Status Bar](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/statusbar/StatusBarManagerService.java#2517) |

All 12 replayed as `VALID_NO_HELP` and produced empty catalog pages. The original second-sample baseline remains available separately. Across the 116 identical-output cases, 19 now have verified results and 97 remain inconclusive, including `dumpsys adb`. The replay made no provider requests and required no new emulator captures.

```powershell
$review = '.\AdbHelp\.raw-adb-help\dumpsys-api35-identical-review'
& "$review/Replay-Followup.ps1"
python -I "$review/Publish-Followup.py"
Get-Content "$review/followup-replay-results.json" -Raw | ConvertFrom-Json |
    Select-Object service, after
```

### Source evidence pilot for 30 services

The pilot selected 26 framework services and four native HAL registrations from the pending identical-output group. It used 19 previously verified services as controls. The inspector parsed the Android 15 Java sources, identified `dump` overrides that receive an argument array, and looked for state text emitted by the handler or by a uniquely named helper. A candidate required two complete, matching archived probes and a source-backed state prefix. The report grouped the remaining cases by the missing evidence.

| Result | Pilot cases |
| --- | ---: |
| State signature reviewed and ready to publish | 8 |
| Handler reads or forwards its arguments | 10 |
| Handler located, state prefix unconfirmed | 7 |
| Java handler unresolved | 1 |
| Native HAL source unmapped | 4 |
| Total | 30 |

The eight candidates are `device_state`, `emergency_affordance`, `lights`, `lock_settings`, `media_session`, `midi`, `network_management`, and `performance_hint`. Their source branches and captured output were checked before replay. All eight replayed as `VALID_NO_HELP`, and the staging manifest contains eight verified empty documents. No emulator or model was needed. [Device state handler](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/devicestate/DeviceStateManagerService.java#1348) · [Media session handler](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/media/MediaSessionService.java#2310) · [Network management handler](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/net/NetworkManagementService.java#1436)

The inspector recovered seven of the 18 known state cases in the control set and left the known `DockObserver` help case for argument-path review. The initial pass found only two state controls before support for helpers on enclosing classes and formatted output was added. The source match is a proposal. Dispatch paths that inspect arguments, delegate to another object, or use a native implementation require additional evidence.

The investigation is complete. Generation reads the verified API 35 signatures from [AdbGenerationRules.json](../../config/AdbGenerationRules.json). Source links are stored in [AdbCommandSources.json](../../references/AdbCommandSources.json).

### Argument-path review and publication

The eight staged state signatures were added to the API 35 generation registry. The review then followed all ten handlers flagged for argument inspection. Nine also returned state. Their handlers select text output for both tested switches, forward the request to a state printer, or append a log to normal state output. The trace follows the relevant delegate where the entry point alone omits the rendering code. [Network Watchlist config](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/net/watchlist/WatchlistConfig.java#271) · [Time zone strategy](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/timezonedetector/TimeZoneDetectorStrategyImpl.java#902) · [Thermal state renderer](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/power/ThermalManagerService.java#652)

| Result | Services |
| --- | --- |
| State confirmed by the first source review | `device_state`, `emergency_affordance`, `lights`, `lock_settings`, `media_session`, `midi`, `network_management`, `performance_hint` |
| State confirmed after following the argument path | `attestation_verification`, `connmetrics`, `face`, `network_watchlist`, `role`, `telephony.registry`, `thermalservice`, `time_zone_detector`, `vibrator_manager` |
| Unsupported-argument fallback | `adb` |

All 17 frozen capture pairs replayed as `VALID_NO_HELP`. The catalog now contains the corresponding 17 zero-byte pages, and the staging manifest links each observation to its AOSP implementation. The pilot has 13 cases remaining. The original group of 116 identical-output cases now has 36 verified results and 80 pending. All validation used archived captures and required zero model calls.

From the repository root, replay the verified rules, check the published pages, and list the confirmed services offline.

```powershell
$pilot = '.\AdbHelp\.raw-adb-help\dumpsys-source-pilot-30'
& "$pilot/Stage-ArgumentReview.ps1"
python -I "$pilot/Publish-ArgumentReview.py"
(Get-Content "$pilot/verified-argument-replay/metadata/api-35.json" -Raw | ConvertFrom-Json).commands.PSObject.Properties |
    Select-Object Name, @{n='Status';e={$_.Value.status}}
```

### Remaining cases from the 30-service pilot

Eight more archived pairs replayed as `VALID_NO_HELP` after matching their state rendering. The seven Java services are `companiondevice`, `font`, `ipsec`, `media_projection`, `platform_compat`, `rollback`, and `translation`. `gpu` uses a native Binder service. Its dump flag parser selects the full state output for both help switches. The registered signatures match that observed output. [Companion associations](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/companion/java/com/android/server/companion/association/AssociationStore.java#518) · [Font state renderer](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/graphics/fonts/FontManagerShellCommand.java#167) · [Native GPU dump](https://android.googlesource.com/platform/frameworks/native/+/refs/tags/android-15.0.0_r1/services/gpuservice/GpuService.cpp#173)

The read-only API 35 emulator reproduced the two `dumpsys adb` argument rejections and returned the ADB state dump when the exporter ran the service without arguments. The exporter now recognizes this result when the two rejection messages and the separate state capture match. The bare probe is configured for this verified API 35 case. Nine zero-byte pages were published, including `adb`. [ADB dump paths](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/adb/AdbService.java#579)

All four native HAL registrations in the pilot returned a Binder `FAILED_TRANSACTION` message for both switches despite the outer command returning exit code zero. The generator recognizes the exact requested service in this diagnostic and saves `EXECUTION_FAILED`. The archived failure evidence remains in metadata. [Native dumpsys diagnostic](https://android.googlesource.com/platform/frameworks/native/+/refs/tags/android-15.0.0_r1/cmds/dumpsys/dumpsys.cpp#409)

The 30-service pilot finished with 26 verified no-help pages and four execution failures. In the original group of 116 identical-output cases, 45 now have verified pages, four have explicit execution failures, and 67 remain inconclusive. Processing used zero model calls.

```powershell
$pilot = '.\AdbHelp\.raw-adb-help\dumpsys-source-pilot-30'
python -I "$pilot/Publish-Remaining.py"
Get-Content "$pilot/remaining-replay-results.json" -Raw | ConvertFrom-Json |
    Select-Object service, status, document
(Get-Content "$pilot/adb-state-check/metadata/api-35.json" -Raw | ConvertFrom-Json).commands.'shell dumpsys adb' |
    Select-Object status, noHelpEvidence, document
```

### Closing the API 35 identical-output group

The follow-up replay verified the archive hash for both switches on each of the remaining 67 services and checked that both captures were complete. The same Binder diagnostic identified 37 execution failures. In each case it named the exact requested service. The processor reports those rows as `PENDING` because it has no document to publish, while generation metadata records `EXECUTION_FAILED`. [Native dumpsys diagnostic](https://android.googlesource.com/platform/frameworks/native/+/refs/tags/android-15.0.0_r1/cmds/dumpsys/dumpsys.cpp#409)

The API 35 USB service prints a usage page for unrecognized arguments. Both archived switches reached that fallback, so the catalog stores the page and the generation record marks the selected switch as unaccepted. The normal dump branch handles a bare invocation separately. [USB argument routing](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/usb/java/com/android/server/usb/UsbService.java#1093) · [USB fallback usage](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/usb/java/com/android/server/usb/UsbService.java#1354)

The other 29 pairs matched service-specific output paths in the Android 15 AOSP tag. Examples include network state, native storage I/O counters, and the stats service's text response when no proto output is requested. The rules are scoped to API 35 and require both complete probes to match without diagnostics. The source registry records the relevant AOSP file and line for each service. [NetworkStack dump](https://android.googlesource.com/platform/packages/modules/NetworkStack/+/refs/tags/android-15.0.0_r1/src/com/android/server/NetworkStackService.java#430) · [Storaged counters](https://android.googlesource.com/platform/system/core/+/refs/tags/android-15.0.0_r1/storaged/storaged_service.cpp#143) · [Stats dump](https://android.googlesource.com/platform/packages/modules/StatsD/+/refs/tags/android-15.0.0_r1/statsd/src/StatsService.cpp#312)

| Outcome | Follow-up cases | Total in the 116-case group |
| --- | ---: | ---: |
| Published help | 1 | 2 |
| Published zero-byte no-help page | 29 | 73 |
| Recorded execution failure | 37 | 41 |
| Inconclusive | 0 | 0 |

The staged pages were verified against their document hashes and published from archived captures. Processing used zero model calls. From the repository root, inspect the USB help and list the 37 failures recorded in the local replay.

```powershell
$catalog = '.\AdbHelp\commands\android\common\dumpsys\subcommands'
Get-Content -LiteralPath "$catalog\usb\dumpsys usb 35.txt"

$review = '.\AdbHelp\.raw-adb-help\dumpsys-api35-remaining'
Get-Content -LiteralPath "$review\report.json" -Raw | ConvertFrom-Json |
    Where-Object status -eq 'EXECUTION_FAILED' |
    Select-Object service, status
```

### API 35 help recovered from other output groups

Five services previously classified as unresolved had a complete help response in the archive. Each heading is now recognized by a service-specific API 35 rule. Both archived attempts were checked separately to distinguish help for a supported switch from a normal dump or an argument rejection. The published pages were verified against the staged document hashes.

| Service | Verified help switches | Implementation |
| --- | --- | --- |
| [`app_search`](../../commands/android/common/dumpsys/subcommands/app_search/dumpsys%20app_search%2035.txt) | `-h` | [AppSearch dump handler](https://android.googlesource.com/platform/packages/modules/AppSearch/+/refs/tags/android-15.0.0_r1/service/java/com/android/server/appsearch/AppSearchManagerService.java#2570) |
| [`backup`](../../commands/android/common/dumpsys/subcommands/backup/dumpsys%20backup%2035.txt) | `-h`, `--help` | [Backup dump handler](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/backup/java/com/android/server/backup/BackupManagerService.java#1519) |
| [`battery`](../../commands/android/common/dumpsys/subcommands/battery/dumpsys%20battery%2035.txt) | `-h` | [Battery help renderer](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/BatteryService.java#959) |
| [`blob_store`](../../commands/android/common/dumpsys/subcommands/blob_store/dumpsys%20blob_store%2035.txt) | `-h`, `--help` | [Blob store argument parser](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/apex/blobstore/service/java/com/android/server/blob/BlobStoreManagerService.java#1844) |
| [`devicestoragemonitor`](../../commands/android/common/dumpsys/subcommands/devicestoragemonitor/dumpsys%20devicestoragemonitor%2035.txt) | `-h` | [Storage monitor help renderer](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/storage/DeviceStorageMonitorService.java#444) |

The archive also contains option-like lines in the `gfxinfo` and `media.audio_policy` state dumps. Those lines were insufficient to publish a help page. The Widevine factory's output describes options, but its argument handling has not been verified in this review. The batch ran offline and made zero model calls.

### API 35 services with two silent help probes

The audit verified both archived captures for all 97 services in this group. The follow-up used the same API 35 build and ran each selected service with `-h`, `--help`, and no arguments on a read-only emulator. The source review limits the bare probe to the services selected for these checks. [Default Java Binder dump](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/core/java/android/os/Binder.java#1211)

| Result | Services | Evidence |
| --- | ---: | --- |
| `REGISTERED_NO_OUTPUT` | 21 | Verified registration and three silent exit-zero captures for Binder implementations that inherit the empty dump handler |
| `REGISTERED_NO_OUTPUT` | 1 | `country_detector` returned silently for all three captures. Its dump exits when the compile-time debug flag is false. [CountryDetector handler](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/CountryDetectorService.java#245) |
| `VALID_NO_HELP` | 1 | Both help probes for `game` were silent. The bare invocation produced the GameManager state header. [GameManager handler](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/app/GameManagerService.java#276) |
| `UNRESOLVED` | 74 | The archived help probes were silent. These services still require review. |

Processing kept the 22 registered-silent statuses in its manifest and published the zero-byte `dumpsys game 35!.txt` page under `dumpsys/subcommands/game/`. The explicit API 35 rules preserve the difference between these outcomes. The emulator shut down after each run and released the ports. Processing made zero model calls.

From the repository root, inspect all observations in the local audit without starting an emulator.

```powershell
$review = '.\AdbHelp\.raw-adb-help\dumpsys-api35-silent'
$rows = Get-Content -LiteralPath "$review\audit.json" -Raw | ConvertFrom-Json
$rows | Group-Object status | Select-Object Count, Name
$rows | Where-Object status -ne 'UNRESOLVED' | Select-Object service, status
```

### Follow-up batch of 25 Binder services

A single read-only boot of the same API 35 image verified 25 additional registrations. The reviewed service implementations inherit the default Binder dump, including stubs published through a separate service class and the entries registered by Activity Manager. Each selected service completed all three invocations silently. The audit checks the original and new capture hashes, build identity, exact service registration, and generated empty artifact. [Activity Manager registrations](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/am/ActivityManagerService.java#2059) · [Default Binder dump](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/core/java/android/os/Binder.java#1211)

The generator records all 25 results as `REGISTERED_NO_OUTPUT` on API 35. Processing preserved the statuses and source URLs in the manifest without publishing help pages. The emulator released its ports at the end of the run. Processing made zero model calls.

| Result across the original 97 services | Count |
| --- | ---: |
| `REGISTERED_NO_OUTPUT` | 47 |
| `VALID_NO_HELP` | 1 |
| `UNRESOLVED` | 49 |

The remaining set includes framework services whose custom dump can depend on current state. For example, the search service iterates initialized per-user search state. Its initial silent captures cannot establish that its dump is empty under all conditions. [Search service dump](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/search/SearchManagerService.java#347)

From the repository root, list the 49 remaining services from the combined audit.

```powershell
$review = '.\AdbHelp\.raw-adb-help\dumpsys-api35-silent-next'
Get-Content -LiteralPath "$review\audit.json" -Raw | ConvertFrom-Json |
    Where-Object status -eq 'UNRESOLVED' |
    Select-Object -ExpandProperty service
```

### Closing the API 35 silent-probe group

The final read-only run checked all 49 remaining services on the same build. It verified that each service still appeared in `dumpsys -l` and saved the responses for `-h`, `--help`, and the bare invocation. Of these, 47 completed all three probes silently and are recorded as `REGISTERED_NO_OUTPUT`. This status describes the observed build and state. A custom handler can produce output in a different device state.

Both help switches were silent for `incidentcompanion` and `safety_center`. The bare invocation displayed the pending-report count and the Safety Center state, respectively. The Android 15 source confirms that the first handler prints the count when no arguments are supplied, while the second interprets nonempty arguments as a list of state sections. The API 35 rules recognize both state outputs and processing published their zero-byte no-help pages. [Incident state handler](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-15.0.0_r1/services/core/java/com/android/server/incident/PendingReports.java#245) · [Safety Center state handler](https://android.googlesource.com/platform/packages/modules/Permission/+/refs/tags/android-15.0.0_r1/service/java/com/android/safetycenter/SafetyCenterService.java#792)

| Result | Final batch | Total in the 97-service group |
| --- | ---: | ---: |
| `REGISTERED_NO_OUTPUT` | 47 | 94 |
| `VALID_NO_HELP` | 2 | 3 |
| Inconclusive | 0 | 0 |

The audit checks the capture hashes, build identity, probe arguments, exit codes, and service registrations. It also verifies that the two published files match their staged hashes. The final run shut down the emulator and released its ports. Processing made zero model calls.

From the repository root, read the combined audit for the 97 services offline.

```powershell
$review = '.\AdbHelp\.raw-adb-help\dumpsys-api35-silent-final'
$rows = Get-Content -LiteralPath "$review\audit.json" -Raw | ConvertFrom-Json
$rows | Group-Object status | Select-Object Count, Name
$rows | Where-Object status -eq 'VALID_NO_HELP' | Select-Object service, status
```
