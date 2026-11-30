# Single-page help coverage

The audit identified 165 command identities with exactly one versioned shell page at the start of the review. A page covering a range counts as one page. Dispatcher inventories, immutable host help and separate privileged pages are outside this check.

The scope column uses binary inventories for top-level commands, recorded dispatcher listings or parent help for services, and parent binary inventories for the scoped `ip` and `lshal` children. A parent binary listing does not establish whether a particular child exists. API 20 is outside project coverage.

The follow-up replay recorded 190 reusable observations. Publication wrote 49 pages and replaced 16 earlier pages. Changed help texts retain separate pages when their semantic comparison is still pending.

## Resolution of the targeted gaps

The table below records the second pass. The detailed catalog table retains the scope and findings of the first pass for comparison.

| Command | APIs | Result |
| --- | --- | --- |
| `dumpsys battery` | 16 | Both help flags produce no output. A bare query returns the current battery state. The generator records a verified no-help result. |
| `dumpsys devicestoragemonitor` | 16 | The service appears in the indexed `service list`. Both help flags and the bare query complete silently. |
| `dumpsys devicestoragemonitor` | 23–25 | Both help flags return runtime state. Free and total memory include units separated by spaces. The state pattern accepts these values. |
| `dumpsys usb` | 16 | Both help flags return USB manager state. The generator records a verified no-help result. |
| `dumpsys backup` | 33 | The initial capture said `Inactive`. A later cold run produced help with `-h`. The generator retries the scoped help probe for a bounded time and does not record the inactive response as a terminal result. [AOSP backup service](https://raw.githubusercontent.com/aosp-mirror/platform_frameworks_base/android-13.0.0_r1/services/backup/java/com/android/server/backup/BackupManagerService.java#L1341) |
| `cmd color_display` | 31–34 | Shell returns exit 255 and empty output. A verified root retry captures the same command's help and stores it in the root context. [AOSP color display service](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/android12-release/services/core/java/com/android/server/display/color/ColorDisplayService.java) |
| `cmd file_integrity` | 35 | The selected production build returns exit 255 with empty output and rejects `adb root`. The AOSP shell handler is gated on a debuggable build. A debuggable API 35 image is needed to collect that variant. [AOSP file integrity service](https://android.googlesource.com/platform/frameworks/base.git/+/8ca4abde0e746248d1188d203237807b0bd8ef8b/services/core/java/com/android/server/security/FileIntegrityService.java#311) |
| `lshal wait` | 26–29 | The response is the parent command list, which omits `wait`. Android 10 registers only the other children and Android 11 registers `wait`. Processing keeps the help range at API 30 and later. [Android 10 dispatcher](https://android.googlesource.com/platform/frameworks/native/+/refs/tags/android-10.0.0_r1/cmds/lshal/Lshal.cpp#49) · [Android 11 dispatcher](https://android.googlesource.com/platform/frameworks/native/+/refs/tags/android-11.0.0_r1/cmds/lshal/Lshal.cpp#54) |

For `lshal list` on API 28 and later, `lshal help list` prints the synopsis while `lshal list --help` also prints the option table. The new generation rule requires the table. Replacing the short captures exposes actual differences in the default columns and accepted options. [Android 9 option table](https://android.googlesource.com/platform/frameworks/native/+/refs/tags/android-9.0.0_r1/cmds/lshal/ListCommand.cpp#952)

After replacing the summary captures, the single-page audit snapshot has no pending semantic comparisons. The full `lshal list` help groups into API 26, API 27, API 28, APIs 29–30 and APIs 31–37.1. Android 10 and 11 both emit the VINTF `X` marker, so the added note in API 30 is a documentation clarification. [Android 10 output formatter](https://android.googlesource.com/platform/frameworks/native/+/refs/tags/android-10.0.0_r1/cmds/lshal/TableEntry.cpp) · [Android 11 output formatter](https://android.googlesource.com/platform/frameworks/native/+/refs/tags/android-11.0.0_r1/cmds/lshal/TableEntry.cpp)

### Rebuilding from scratch

Use a fresh output root with the current generation rules and the same AVD images. Dynamic family scans need the appropriate bulk options. APIs 16–18 now discover the legacy services through `service list`. A native no-help result still produces an empty page when verified. A missing child stays outside its supported scope. A production image can still block a service, and a service that initializes late can still miss its retry window.

The default exporter invocation covers a small sample. `-ApiLevels @()` selects all supported installed levels, and `-CommandFilter @()` selects the registered rules. To cover binaries beyond the registry, supply their names from the device inventory. Re-running a sample from a new directory will still leave all combinations outside that sample uncovered.

Processing groups adjacent byte-identical help automatically. Reviewed decisions in Git are keyed by the command, access context and both normalized document hashes. A clean run reuses those decisions for the same documents, even if its local processing cache is empty. Changed inputs can create new comparisons, and a difference with no accepted decision stays split. Processing can use an accepted classifier replay or request a new review for those differences.

Fresh generation reproduced the API 16 service results and both AppSearch help documents on APIs 34 and 35. Each AppSearch document matched its published SHA-256 hash. Two processing runs with separate empty output directories produced the same two AppSearch groups and resolved the comparison through the reviewed decision.

## Toybox applet inventory

The first publication included five sampled applets. The full scan ran on all 17 installed APIs with Toybox. It found 217 distinct applet names accepted by the catalog and collected 3,204 usable help documents from 3,205 applet/API queries. Every child probe used `toybox --help NAME`. In API 23, `toybox --help top` completes with no text and remains unresolved. The literal `[` token is visible in the inventory on API 31 and later and falls outside the current catalog command-key format.

The applet pages are published in `commands/other/toybox/subcommands/`. The scan introduced 450 unresolved semantic comparisons. These affect range consolidation, while the verified help remains available in separate files. The previous Toybox parent range was retained where it spans multiple candidate groups.

## First-pass catalog audit

| Command | Starting page coverage | Verified inventory scope | New probes | First-pass page coverage | In scope without a page or cached result |
| --- | --- | --- | --- | --- | --- |
| `abcc` | 17 | 17 | — | 17 | — |
| `abx` | 31–37.1 | 31–37.1 | — | 31–37.1 | — |
| `abx2xml` | 31–37.1 | 31–37.1 | — | 31–37.1 | — |
| `alloctop` | 36–37.1 | 36–37.1 | — | 36–37.1 | — |
| `appwidget` | 21–37.1 | 21–37.1 | — | 21–37.1 | — |
| `avbctl` | 29–34 | 29–34 | — | 29–34 | — |
| `check_prereq` | 16–23 | 16–23 | — | 16–23 | — |
| `cmd account` | 28–37.1 | 24–37.1 | — | 28–37.1 | — |
| `cmd adb` | 30–37.1 | 29–37.1 | — | 30–37.1 | — |
| `cmd app_hibernation` | 31–37.1 | 31–37.1 | — | 31–37.1 | — |
| `cmd app_prediction` | 29–37.1 | 29–37.1 | — | 29–37.1 | — |
| `cmd binder_calls_stats` | 31–37.1 | 28–37.1 | — | 31–37.1 | — |
| `cmd color_display` | 35–37.1 | 29–37.1 | 31–34 | 35–37.1 | 31–34 |
| `cmd content` | 28–37.1 | 24–37.1 | — | 28–37.1 | — |
| `cmd content_capture` | 30–37.1 | 30–37.1 | — | 30–37.1 | — |
| `cmd content_suggestions` | 29–37.1 | 29–37.1 | — | 29–37.1 | — |
| `cmd contextual_search` | 35 | 35 | — | 35 | — |
| `cmd devicestoragemonitor` | 26–37.1 | 24–37.1 | — | 26–37.1 | — |
| `cmd dropbox` | 29–37.1 | 24–37.1 | — | 29–37.1 | — |
| `cmd feature_flags` | 35–37.0 | 35–37.0 | — | 35–37.0 | — |
| `cmd file_integrity` | 34 | 30–37.1 | 35 | 34 | 35 |
| `cmd grammatical_inflection` | 35–37.1 | 34–37.1 | — | 35–37.1 | — |
| `cmd healthconnect` | 37.0–37.1 | 34–37.1 | — | 37.0–37.1 | — |
| `cmd launcherapps` | 35–37.1 | 24–37.1 | — | 35–37.1 | — |
| `cmd looper_stats` | 29–37.1 | 29–37.1 | — | 29–37.1 | — |
| `cmd media.camera.proxy` | 35–37.1 | 24–37.1 | — | 35–37.1 | — |
| `cmd music_recognition` | 31–37.1 | 31–37.1 | — | 31–37.1 | — |
| `cmd network_watchlist` | 28–37.1 | 28–37.1 | — | 28–37.1 | — |
| `cmd pcc_sandbox` | 37.0–37.1 | 37.0–37.1 | — | 37.0–37.1 | — |
| `cmd print` | 28–37.1 | 24–37.1 | — | 28–37.1 | — |
| `cmd profiling_service` | 37.1 | 35–37.1 | — | 37.1 | — |
| `cmd protolog_configuration` | 36.1–37.1 | 36.1–37.1 | — | 36.1–37.1 | — |
| `cmd ranging` | 36.1–37.1 | 36–37.1 | — | 36.1–37.1 | — |
| `cmd resources` | 33–37.1 | 33–37.1 | — | 33–37.1 | — |
| `cmd sdk_sandbox` | 33–37.1 | 33–37.1 | — | 33–37.1 | — |
| `cmd search_ui` | 31–37.1 | 31–37.1 | — | 31–37.1 | — |
| `cmd slice` | 28–37.1 | 28–37.1 | — | 28–37.1 | — |
| `cmd smartspace` | 31–37.1 | 31–37.1 | — | 31–37.1 | — |
| `cmd supervision` | 36–37.1 | 36–37.1 | — | 36–37.1 | — |
| `cmd tare` | 34 | 33–34 | — | 34 | — |
| `cmd task_continuity` | 37.1 | 37.0–37.1 | — | 37.1 | — |
| `cmd testharness` | 29–37.1 | 29–37.1 | — | 29–37.1 | — |
| `cmd thread_network` | 36–37.1 | 36–37.1 | — | 36–37.1 | — |
| `cmd translation` | 31–37.1 | 31–37.1 | — | 31–37.1 | — |
| `cmd wallpaper` | 33–37.1 | 24–37.1 | — | 33–37.1 | — |
| `cmd wallpaper_effects_generation` | 33–37.1 | 33–37.1 | — | 33–37.1 | — |
| `codec` | 16–18 | 16–18 | — | 16–18 | — |
| `debuggerd64` | 22–23 | 22–23, 25 | — | 22–23 | — |
| `dexdiag` | 26–29 | 26–29 | — | 26–29 | — |
| `dexlist` | 24–29 | 24–29 | — | 24–29, 35 | — |
| `dexopt` | 16–19 | 16–19 | — | 16–19 | — |
| `dexoptanalyzerd` | 27 | 27–28 | — | 27 | — |
| `dnschk` | 25–28 | 25–28 | — | 25–28 | — |
| `dumpsys DockObserver` | 35 | 21–37.1 | 21–34, 36–37.1 | 21–37.1 | — |
| `dumpsys account` | 16–37.1 | 16–37.1 | — | 16–37.1 | — |
| `dumpsys adb` | 29–37.1 | 29–37.1 | — | 29–37.1 | — |
| `dumpsys adservices_manager` | 34–37.1 | 34–37.1 | — | 34–37.1 | — |
| `dumpsys ambient_context` | 33–37.1 | 33–37.1 | — | 33–37.1 | — |
| `dumpsys app_hibernation` | 31–37.1 | 31–37.1 | — | 31–37.1 | — |
| `dumpsys app_search` | 35 | 31–37.1 | 31–34, 36–37.1 | 34–37.1 | — |
| `dumpsys appwidget` | 17–37.1 | 16–37.1 | — | 17–37.1 | 16 |
| `dumpsys attestation_verification` | 35–37.1 | 33–37.1 | — | 35–37.1 | — |
| `dumpsys audio` | 18–37.1 | 16–37.1 | — | 18–37.1 | 16–17 |
| `dumpsys backup` | 35 | 16–37.1 | 16–34, 36–37.1 | 16–32, 34–37.1 | 33 |
| `dumpsys battery` | 35 | 16–37.1 | 16–34, 36–37.1 | 17–37.1 | 16 |
| `dumpsys binder_calls_stats` | 35 | 28–37.1 | 28–34, 36–37.1 | 28–37.1 | — |
| `dumpsys biometric` | 31–37.1 | 29–37.1 | — | 31–37.1 | — |
| `dumpsys blob_store` | 35 | 30–37.1 | 30–34, 36–37.1 | 30–37.1 | — |
| `dumpsys bluetooth_manager` | 30–37.1 | 30–37.1 | — | 30–37.1 | — |
| `dumpsys bugreport` | 34–37.1 | 29–37.1 | — | 34–37.1 | — |
| `dumpsys color_display` | 29–37.1 | 29–37.1 | — | 29–37.1 | — |
| `dumpsys companiondevice` | 31–37.1 | 30–37.1 | — | 31–37.1 | — |
| `dumpsys connmetrics` | 28–37.1 | 25–37.1 | — | 28–37.1 | 25–27 |
| `dumpsys device_state` | 31–37.1 | 31–37.1 | — | 31–37.1 | — |
| `dumpsys devicestoragemonitor` | 35 | 16–37.1 | 16–34, 36–37.1 | 17–22, 26–37.1 | 16, 23–25 |
| `dumpsys dreams` | 17–37.1 | 17–37.1 | — | 17–37.1 | — |
| `dumpsys emergency_affordance` | 30–37.1 | 30–37.1 | — | 30–37.1 | — |
| `dumpsys face` | 34–35 | 34–35 | — | 34–35 | — |
| `dumpsys fingerprint` | 24–37.1 | 21–37.1 | — | 24–37.1 | — |
| `dumpsys font` | 31–37.1 | 31–37.1 | — | 31–37.1 | — |
| `dumpsys game` | 33–37.1 | 31–37.1 | — | 33–37.1 | — |
| `dumpsys gpu` | 29–37.1 | 24–37.1 | — | 29–37.1 | — |
| `dumpsys hardware_properties` | 28–37.1 | 24–37.1 | — | 28–37.1 | — |
| `dumpsys incidentcompanion` | 29–37.1 | 29–37.1 | — | 29–37.1 | — |
| `dumpsys incremental` | 30–37.1 | 30–37.1 | — | 30–37.1 | — |
| `dumpsys inputflinger` | 31–37.1 | 29–37.1 | — | 31–37.1 | — |
| `dumpsys ipsec` | 28–37.1 | 28–37.1 | — | 28–37.1 | — |
| `dumpsys isms` | 29–37.1 | 16–37.1 | — | 29–37.1 | 16–18, 21 |
| `dumpsys lights` | 30–37.1 | 30–37.1 | — | 30–37.1 | — |
| `dumpsys location` | 17–37.1 | 16–37.1 | — | 17–37.1 | 16 |
| `dumpsys location_time_zone_manager` | 31–37.1 | 31–37.1 | — | 31–37.1 | — |
| `dumpsys lock_settings` | 26–37.1 | 16–37.1 | — | 26–37.1 | 16–18 |
| `dumpsys looper_stats` | 29–37.1 | 29–37.1 | — | 29–37.1 | — |
| `dumpsys media.camera` | 17–37.1 | 16–37.1 | — | 17–37.1 | 16 |
| `dumpsys media.extractor` | 24–37.1 | 24–37.1 | — | 24–37.1 | — |
| `dumpsys media.resource_manager` | 23–37.1 | 23–37.1 | — | 23–37.1 | — |
| `dumpsys media.resource_observer` | 31–37.1 | 31–37.1 | — | 31–37.1 | — |
| `dumpsys media_projection` | 21–37.1 | 21–37.1 | — | 21–37.1 | — |
| `dumpsys media_router` | 19–37.1 | 19–37.1 | — | 19–37.1 | — |
| `dumpsys media_session` | 21–37.1 | 21–37.1 | — | 21–37.1 | — |
| `dumpsys midi` | 23–37.1 | 23–37.1 | — | 23–37.1 | — |
| `dumpsys mount` | 16–37.1 | 16–37.1 | — | 16–37.1 | — |
| `dumpsys network_management` | 16–37.1 | 16–37.1 | — | 16–37.1 | — |
| `dumpsys network_score` | 21–37.1 | 21–37.1 | — | 21–37.1 | — |
| `dumpsys network_stack` | 29–37.1 | 29–37.1 | — | 29–37.1 | — |
| `dumpsys network_watchlist` | 28–37.1 | 28–37.1 | — | 28–37.1 | — |
| `dumpsys performance_hint` | 31–37.0 | 31–37.1 | — | 31–37.1 | — |
| `dumpsys pinner` | 24–37.0 | 24–37.1 | — | 24–37.1 | — |
| `dumpsys platform_compat` | 30–37.1 | 30–37.1 | — | 30–37.1 | — |
| `dumpsys power` | 17–37.1 | 16–37.1 | — | 17–37.1 | 16 |
| `dumpsys powerstats` | 31–37.1 | 31–37.1 | — | 31–37.1 | — |
| `dumpsys remote_provisioning` | 34–37.1 | 34–37.1 | — | 34–37.1 | — |
| `dumpsys role` | 29–37.1 | 29–37.1 | — | 29–37.1 | — |
| `dumpsys rollback` | 30–37.1 | 29–37.1 | — | 30–37.1 | — |
| `dumpsys runtime` | 29–37.1 | 29–37.1 | — | 29–37.1 | — |
| `dumpsys safety_center` | 34–37.0 | 33–37.1 | — | 34–37.0 | 33, 37.1 |
| `dumpsys sdk_sandbox` | 33–37.1 | 33–37.1 | — | 33–37.1 | — |
| `dumpsys servicediscovery` | 17–37.0 | 16–37.1 | — | 17–37.1 | 16 |
| `dumpsys soundtrigger` | 34–37.1 | 24–37.1 | — | 34–37.1 | — |
| `dumpsys soundtrigger_middleware` | 30–37.1 | 30–37.1 | — | 30–37.1 | — |
| `dumpsys stats` | 29–37.1 | 28–37.1 | — | 29–37.1 | 28 |
| `dumpsys statscompanion` | 28–37.1 | 28–37.1 | — | 28–37.1 | — |
| `dumpsys statusbar` | 16–37.1 | 16–37.1 | — | 16–37.1 | — |
| `dumpsys storaged` | 28–37.1 | 26–37.1 | — | 28–37.1 | — |
| `dumpsys system_server_dumper` | 31–37.1 | 31–37.1 | — | 31–37.1 | — |
| `dumpsys telecom` | 21–37.0 | 21–37.1 | — | 21–37.1 | — |
| `dumpsys telephony.registry` | 16–37.1 | 16–37.1 | — | 16–37.1 | — |
| `dumpsys tethering` | 30–37.1 | 30–37.1 | — | 30–37.1 | — |
| `dumpsys textclassification` | 29–37.1 | 28–37.1 | — | 29–37.1 | — |
| `dumpsys thermalservice` | 29–37.1 | 27–37.1 | — | 29–37.1 | — |
| `dumpsys time_zone_detector` | 30–37.1 | 30–37.1 | — | 30–37.1 | — |
| `dumpsys translation` | 31–37.1 | 31–37.1 | — | 31–37.1 | — |
| `dumpsys trust` | 21–37.1 | 21–37.1 | — | 21–37.1 | — |
| `dumpsys uimode` | 16–37.1 | 16–37.1 | — | 16–37.1 | — |
| `dumpsys updatelock` | 16–37.1 | 16–37.1 | — | 16–37.1 | — |
| `dumpsys usb` | 35 | 16–37.1 | 16–34, 36–37.1 | 17–37.1 | 16 |
| `dumpsys vcn_management` | 31–37.1 | 31–37.1 | — | 31–37.1 | — |
| `dumpsys vibrator_manager` | 31–37.1 | 31–37.1 | — | 31–37.1 | — |
| `dumpsys virtualdevice` | 33–37.0 | 33–37.1 | — | 33–37.1 | — |
| `dumpsys voiceinteraction` | 21–37.1 | 21–37.1 | — | 21–37.1 | — |
| `dumpsys vpn_management` | 31–37.1 | 31–37.1 | — | 31–37.1 | — |
| `dumpsys webviewupdate` | 26–37.1 | 21–37.1 | — | 26–37.1 | — |
| `dumpsys wifi` | 16–37.1 | 16–37.1 | — | 16–37.1 | — |
| `getevent` | 16–37.1 | 16–37.1 | — | 16–37.1 | — |
| `hid` | 23–37.1 | 23–37.1 | — | 23–37.1 | — |
| `httpurl` | 25–28 | 25–28 | — | 25–28 | — |
| `idmap` | 21–23 | 21–29 | — | 21–23 | — |
| `incident-helper-cmd` | 30–37.1 | 30–37.1 | — | 30–37.1 | — |
| `ip neighbor` | 24 | 16–17, 19–37.1 | 16–17, 19–23, 25–37.1 | 16–17, 19–37.1 | — |
| `layertracegenerator` | 34 | 34 | — | 34 | — |
| `lshal debug` | 28 | 26–37.1 | 26–27, 29–37.1 | 26–37.1 | — |
| `lshal list` | 28 | 26–37.1 | 26–27, 29–37.1 | 26–37.1 | — |
| `lshal wait` | 30 | 26–37.1 | 26–29, 31–37.1 | 30–37.1 | 26–29 |
| `memory_replay32` | 25–28 | 25–28 | — | 25–28 | — |
| `memtrack` | 19 | 19–22 | 21–22 | 19–22 | — |
| `ndk_translation_compiler` | 27 | 27 | — | 27 | — |
| `netcfg` | 16–22 | 16–22 | — | 16–22 | — |
| `pintool` | 35–37.1 | 35–37.1 | — | 35–37.1 | — |
| `profmand` | 27 | 27–28 | — | 27 | — |
| `setprop` | 16–37.1 | 16–37.1 | — | 16–37.1 | — |
| `svc bluetooth` | 27–37.1 | 27–32 | — | 27–37.1 | — |
| `svc nfc` | 24–37.1 | 24–37.1 | — | 24–37.1 | — |
| `svc system-server` | 29–37.1 | 29–37.1 | — | 29–37.1 | — |
| `unwind_info` | 29–34 | 29–34 | — | 29–34 | — |
| `unwind_symbols` | 29–34 | 29–34 | — | 29–34 | — |
