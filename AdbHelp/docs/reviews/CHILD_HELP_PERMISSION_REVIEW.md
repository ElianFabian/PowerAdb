# Child help and shell permissions

November 23, 2026. The [local child-help pilot](../../.raw-adb-help/archive/child-help-pilot/) tested eight entries on API 25, 29, and 37.1. It selected `toybox uname`, `toybox readlink`, `toybox mountpoint`, `cmd activity`, `cmd package`, `cmd wifi`, `svc power`, and `svc usb`.

| API | Child cases | With help | Missing implementation | Execution failed |
| --- | ---: | ---: | ---: | ---: |
| 25 | 8 | 7 | 1 | 0 |
| 29 | 8 | 7 | 0 | 1 |
| 37.1 | 8 | 8 | 0 | 0 |

All 52 captures from run `20261123T194329736Z-b6e6c246` matched native events. All 24 child states match the status recorded against their parent observation. Nine repeated parent help hashes matched the earlier documents. The run had no query timeouts and all three emulators released their ports. The combined collection contains 1,500 distinct command/API cases and 835 nonempty help documents.

## Permission boundary

`cmd wifi` returned `No shell command implementation.` on API 25. On API 29 both the bare and explicit help probes threw a security exception for shell UID 2000. The API 29 framework checks for root before command dispatch and defines a help response in the source. On API 37.1 the standard shell obtained help. [AOSP API 29 permission check](https://android.googlesource.com/platform/prebuilts/fullsdk/sources/android-29/+/refs/heads/androidx-annotation-annotation-experimental-release/com/android/server/wifi/WifiShellCommand.java#221)

The exporter supports `-RetryHelpAsRoot` on an emulator it starts. For API 29, the root retry returned the Wi-Fi help and the exporter verified that ADB returned to UID 2000. The standard-shell permission failure remains recorded. The [API 29 JSON](../../.raw-adb-help/archive/root-help-pilot/metadata/api-29.json) includes `requiresRoot: true`. Its `rootHelp` object references the denied invocation, privileged capture, and help document, with a hash for each.

## Svc child-help processing pilot

On API 25 and 37.1, the exporter found `power` and `usb` in the `svc` help and recorded `HELP` as their discovery source. Both bare child invocations returned independent help with exit code zero on both images. The four child records passed cache verification. This pilot selected the two children from the configured family workflow.

Luna classified the sampled histories for `svc`, `svc power`, and `svc usb` with no review flags. It returned no additional child-help candidates from these diffs. The publisher wrote six sampled pages and reused the verified manifest on a second pass. The pilot covers two API endpoints. [Svc pilot output](../../.raw-adb-help/common-android-full-2026-11-24/svc-help-pilot/processed/09d6f84f3e184316b3cb5073a7cd523fd1716099caf2cc5a4fa841c0adb5706e/commands/android/shell%20svc/)

## Full svc help coverage

On November 25, 2026, the exporter collected the parent help on all 23 installed API levels. It captured all 105 children advertised by the Java dispatcher with `svc help <child>`. These queries returned independent help with exit code zero. The `help` action did not enter the child list. AOSP's dispatcher prints a selected child's long help to stderr. [AOSP dispatcher](https://android.googlesource.com/platform/frameworks/base/%2B/a57e982/cmds/svc/src/com/android/commands/svc/Svc.java)

The shell wrapper supplied 27 additional child pages. The verified standalone usage rules cover `data` and `wifi` from API 30 and `bluetooth` from API 33, through API 37.1. The no-argument queries returned complete usage text with exit code one. Luna classified the corresponding removals from the Java parent list as discoverability changes because the shell wrapper preserves those command forms. [AOSP shell wrapper](https://android.googlesource.com/platform/frameworks/base/%2B/76769dc120ba/cmds/svc/svc)

Luna classified 20 diffs across six changed histories. Two child histories had identical help across their observed APIs. The publisher saved 24 pages covering all 155 observations, with zero pending classifications. A second publication verified a cache hit. [Published svc help](../../.raw-adb-help/common-android-full-2026-11-24/svc-coverage/processed/29788a1194d9f8270515262a044e84b6b696574f0c11b9e4e6dc33f33f7100a5/commands/android/shell%20svc/) · [Publication receipt](../../.raw-adb-help/common-android-full-2026-11-24/svc-coverage/publication.json)

Against `2afb702`, 96 observations matched after whitespace normalization, 51 differed in text, seven returned help where the reference used a status marker, and one had no historical page. The seven status-marker pairs are `bluetooth` on APIs 27–29 and `nfc` on APIs 36–37.1. These captures establish that the dispatcher prints help. The reference supplies no API 32 page for `svc usb`. [Per-API comparison](../../.raw-adb-help/common-android-full-2026-11-24/svc-coverage/reference-comparison.json)
