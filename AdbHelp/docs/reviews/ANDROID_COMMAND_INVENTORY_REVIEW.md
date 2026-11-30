# Android shell command inventory review

November 24, 2026. The live inventory collected 46 typed listings across all 23 installed AVDs. Every `/system/bin` listing succeeded. `/system/xbin` was present on 18 AVDs and absent on five. Each listing records the AVD name, API, and build fingerprint. The inventories used shell directory enumeration and did not run discovered binaries. [Live inventory, capture paths, and classifications](../../.raw-adb-help/full-command-inventory/inventory.json)

The older inventory had 635 names and included partial captures. The live pass found all of those names and 22 more. Four initial attempts needed a shell-quoting fix and then succeeded on retry. This inventory covers the two named directories on the installed emulator builds. [Earlier inventory](../../.raw-adb-help/processing-preview/binary-inventory-union.json)

## Help coverage as of November 30, 2026

Each row counts distinct executable or symlink names per API that were listed in either directory. Directory entries are excluded. A published page may contain standard or root help or be an empty page for a confirmed terminal result. Child invocations of dispatchers are outside these counts.

The 46 directory observations are also available as 35 versioned `!bin` and `!xbin` lists. Adjacent APIs share a file when their lists and directory states match. [Published inventory lists](../../commands/)

| Inventory category | Names | Listed command/API pairs | Pairs in the shared cache | Published help | Published empty |
| --- | ---: | ---: | ---: | ---: | ---: |
| Android | 311 | 3,070 | 1,305 | 1,185 | 13 |
| Other | 342 | 4,577 | 1,932 | 1,825 | 98 |
| Total | 653 | 7,647 | 3,237 | 3,010 | 111 |

The published pages cover 228 of the 653 names at one or more inventoried APIs. The remaining 4,526 command/API pairs have no published page. Of those, 4,410 have no recorded result in the shared generation cache. Inventory labels include daemons, internal helpers, and unit tests. Review their entry points and help behavior before probing them in bulk.

## Inventory categories

| Result | Unique names |
| --- | ---: |
| Common Android | 25 |
| Specialized Android | 286 |
| Other | 342 |
| Pending | 0 |
| Directories | 4 |
| Total | 657 |

The 311 Android-related names are in [AndroidCommands.json](../../config/AndroidCommands.json). This category covers commands that operate on Android facilities and binaries specific to those facilities, including platform daemons, internal helpers, and Android-specific diagnostics. The remaining inventory names form the other category, including general-purpose tools and standalone framework unit tests. A listing establishes that a name was observed. Shell access, built-in help, and supported options still depend on the build and on the help capture. General-purpose tools include `sleep`, `ip`, `pidof`, `toybox`, and the `perfetto` client. The Android memory-pressure service `mm_events` is Android-related. [AOSP shell history](https://android.googlesource.com/platform/system/core/+/master/shell_and_utilities/README.md), [Perfetto Android service](https://android.googlesource.com/platform/external/perfetto/+/2f529c1cd8249b3512d47e672f3d0ff5aabcbe6b/perfetto.rc)

Each dispatcher determines the category for all its descendants. For example, `shell cmd activity` is Android-related and `shell toybox logcat` goes under Other, while the separately invoked `shell logcat` is Android-related. The emulator console retains its own category.

[CommonAndroidCommands.json](../../config/CommonAndroidCommands.json) identifies the 25 Android command families to show first. It favors shell entry points used for app and device control, settings, automation, and everyday diagnostics. The remaining Android families appear under Specialized platform tools. For example, `am`, `service`, and `input` are common, while `dalvikvm`, `debuggerd`, and `gsid` are specialized.

`adb reboot` is a host-side ADB command and is outside shell help collection. The saved inventories also found a separate `/system/bin/reboot` binary, which is retained in the specialized inventory. The common shell capture plan excludes it. [ADB manual](https://android.googlesource.com/platform/packages/modules/adb/+/ef5ecc5ae3b084748ee82fa322a23239e864cba8/docs/user/adb.1.md)

## AOSP checks

| Examples | Evidence |
| --- | --- |
| `alloctop`, `blank_screen`, `kcmdlinectrl`, `misctrl`, `mtectrl`, `sfdo` | AOSP system-image build declarations and init or framework references identify these as platform components. [Image build declarations](https://android.googlesource.com/platform/build/+/refs/heads/main/target/product/generic/Android.bp) |
| `bdt`, `record`, `recordvideo`, `stream`, `sf2`, `layertracegenerator` | The Android Bluetooth test, Stagefright tools, and SurfaceFlinger trace generator are identifiable in their build files and source. [Bluetooth test](https://android.googlesource.com/platform/system/bt/+/cd0199a%5E%21/), [Stagefright build](https://android.googlesource.com/platform/frameworks/av/+/8d38c0af65139fec3b77d09614a315d3aae7459c/cmds/stagefright/Android.mk), [`sf2` source](https://android.googlesource.com/platform/frameworks/base/+/09175735c562652be1a1b0dc0f941d36ac4f076a/cmds/stagefright/sf2.cpp), [SurfaceFlinger trace generator](https://android.googlesource.com/platform/frameworks/native/+/4df8eb6269a0c2d395013c4f80715741d984a0a5/services/surfaceflinger/Tracing/tools/LayerTraceGenerator.cpp) |
| `anrd`, `pbtombstone`, `pintool`, `pmgd` | Their AOSP sources identify the ANR daemon, tombstone utility, Android PinnerService tool, and memory guardian service. [ANR daemon](https://android.googlesource.com/platform/system/extras/+/bdf80cf9aa982ddeec35be3458916599e18145d2%5E2..bdf80cf9aa982ddeec35be3458916599e18145d2/), [Tombstone build](https://android.googlesource.com/platform/system/core/+/41e9d7d3a2afb78c32274ae530d3cbca444d0314/debuggerd/Android.bp), [Pinner tool](https://android.googlesource.com/platform/system/extras/+/HEAD/pinner/), [Memory guardian service](https://android.googlesource.com/platform/system/memory/guardian/+/refs/heads/android17-release/pmgd.rc) |
| `showlease`, `ff_debug` | Kept under Other. The identified implementations handle DHCP lease files and Shill debugging. [DHCP lease reader](https://android.googlesource.com/platform/external/dhcpcd/+/refs/tags/android-wear-n-preview-1/showlease.c), [Shill debug tool](https://chromium.googlesource.com/chromiumos/platform/shill/+/master/bin/ff_debug) |
| `bootstrap`, `hw` | AOSP refers to executables below these paths, confirming they are directories. [Android init](https://android.googlesource.com/platform/system/core/+/refs/heads/android13-release/rootdir/init.rc), [SELinux file contexts](https://android.googlesource.com/platform/system/sepolicy/+/76a62dfb3ec6108e53e3a1a84a4d228911114017/private/file_contexts) |
| `BasicHashtable_test`, `BlobCache_test`, `Looper_test`, `String8_test`, `Unicode_test`, `Vector_test` | Library unit tests. Classified as Other. [AOSP libutils test build](https://android.googlesource.com/platform/system/core/+/077a9ffe402c0776328bd5a4e85230bba458dc47/libutils/tests/Android.mk) |
| `InputChannel_test`, `InputDispatcher_test`, `InputEvent_test`, `InputPublisherAndConsumer_test`, `InputReader_test` | Tests of the input stack. Classified as Other. [AOSP input tests](https://android.googlesource.com/platform/frameworks/native/+/refs/heads/main/libs/input/tests/), [AOSP input service tests](https://android.googlesource.com/platform/frameworks/native/+/refs/heads/main/services/inputflinger/tests/) |
| `ObbFile_test`, `ZipFileRO_test` | Tests of framework archive handling. Classified as Other. [AOSP archive test build changes](https://android.googlesource.com/platform/frameworks/native/+/aae73e7%5E%21/) |
| `aisealhostservice`, `hidservice` | Both occur in the API 37.0 and 37.1 inventories. Android 17 SELinux policy assigns distinct executable labels to both exact `/system/bin` paths. Classified as Android system executables. [Android 17 file contexts](https://android.googlesource.com/platform/system/sepolicy/+/android17-release/private/file_contexts) |
| `audioloop`, `codec`, `btool` | Android media tools and a framework backup tool. [Stagefright audio build](https://android.googlesource.com/platform/frameworks/base/+/cb5863e022938fe98e0ddbfe1700082750a8761f/cmds/stagefright/Android.mk), [Stagefright codec build](https://android.googlesource.com/platform/frameworks/av/+/8d38c0af65139fec3b77d09614a315d3aae7459c/cmds/stagefright/Android.mk), [Framework backup build diff](https://android.googlesource.com/platform/frameworks/base/+/97bf092e6132dee3e7c8a718f8780faedf3f73ae%5E2..97bf092e6132dee3e7c8a718f8780faedf3f73ae/) |
| `cpu-target-features`, `httpurl`, `kfmapp`, `prefetch` | Android build-target diagnostics, an HTTP diagnostic that uses Android network handles, a TI WiLink tool shipped in Android products, and Android boot I/O prefetching. [Bionic feature printer](https://android.googlesource.com/platform/bionic/+/917dd90302cd4af58b01a6201d1a71e908a564bd), [Android multinetwork test](https://android.googlesource.com/platform/system/extras/+/20e3c1bc9429230b7377fd0c918f76af27/multinetwork/quick_test.sh), [TI product modules](https://android.googlesource.com/platform/hardware/ti/wpan/+/fb2460b616379e075a42ef6be0ca4d6723d36239/ti-wpan-products.mk), [Prefetch policy](https://android.googlesource.com/platform/system/sepolicy/+/cd0d80b72e9f1e4488163225a9a4e34b9e4890bb%5E1..cd0d80b72e9f1e4488163225a9a4e34b9e4890bb/) |
| `decoder`, `dumpcache`, `ioshark_bench`, `udptest` | Kept under Other as an H.264 test harness, Linux page-cache inspector, I/O benchmark, and UDP test harness. [Decoder build](https://android.googlesource.com/platform/frameworks/av/+/2339dc7/media/libstagefright/codecs/on2/h264dec/Android.mk), [Page-cache tools](https://android.googlesource.com/platform/system/extras/+/58e889aeb4c22a7087c4b3d34cdb6438e3e7357f%5E2..58e889aeb4c22a7087c4b3d34cdb6438e3e7357f/), [I/O benchmark build](https://android.googlesource.com/platform/system/extras/+/26d94ee676a285179ed0a9e27d0ca619bbcc5b6d/ioshark/Android.bp), [UDP test source](https://android.googlesource.com/platform/frameworks/av/+/android-4.2.2_r1.2/media/libstagefright/wifi-display/udptest.cpp) |

## Live inventory additions

- Specialized Android gained 18 names. They include the ADB daemon, Android runtime and media services, and Goldfish emulator network components such as `execns`, `ipv6proxy`, and the Ranchu init scripts. [ART profile manager](https://android.googlesource.com/platform/art/+/master/profman/profman.cc), [Android media services](https://android.googlesource.com/platform/docs/source.android.com/+/a16639dbac0cb27601c1d1d222005a4b7ecc7e30/src/devices/media/framework-hardening.jd), [Goldfish init](https://android.googlesource.com/device/generic/goldfish/+/acbb1b6d7a4599f1ee31308c6c23337503bf79b5/init.ranchu.rc)
- Other gained four names: `[`, `check-lost+found`, `hostapd`, and `wpa_supplicant`.
- The typed listings verified `arm`, `arm64`, `bootstrap`, and `hw` as directories. All observed names now have a disposition.

No emulator runs are required to review this document.
