# Sixty-command Android help plan

The 2026-11-27 dry run selected the eight Android shell commands with partial published coverage and 52 commands without a published page. The resulting inventory contains 474 unpublished command/API combinations on 23 configured AVDs. Published pages are excluded from the capture queue. The plan records their API coverage and the matching verified raw history available for processing.

## Initial dry run

| Disposition | Cases | Meaning |
| --- | ---: | --- |
| `REUSE_HELP` | 3 | A matching build has a verified help capture |
| `REUSE_TERMINAL` | 10 | A matching build has verified terminal evidence |
| `CAPTURE_READY` | 77 | A configured or reviewed probe is available across 20 AVDs |
| `REVIEW_SAVED` | 1 | A saved probe warrants reassessment before a new capture |
| `REVIEW_PROBE` | 383 | The help invocation still needs validation |
| **Total** | **474** | **60 commands on 23 AVDs** |

The three reusable help captures cover `dexdump` on APIs 16, 23, and 29. The other ten reusable cases are `LISTED_NOT_FOUND` results for `dex2oat`, `dexoptanalyzerd`, `idmap`, and `profmand`. The one reassessment case is `timeinfo` on API 19. Reuse matches the AVD, API, and build fingerprint. It also verifies the capture and document hashes and the listing artifact for `LISTED_NOT_FOUND`.

The ready rules preserve the existing probes for `dexdump`, `procrank`, `showmap`, and `timeinfo`. On API 19 the plan also carries forward the earlier bounded probes for `memtrack`, `procmem`, and `showslab`. AOSP confirms that both reviewed `librank` implementations handle `-h`, `unwind_reg_info` displays usage when required operands are missing, and `viewcompiler` displays usage before compiling when required arguments are missing. [Generation rules](../../config/AdbGenerationRules.json) · [API 19 pilot](FIFTY_COMMAND_PILOT_REVIEW.md) · [Legacy librank](https://android.googlesource.com/platform/system/extras/+/cbbc907a4dd1549348311bd0001260c6eb4a3046/librank/librank.c) · [Modern librank](https://android.googlesource.com/platform/system/core/+/3c5cc318244f3836230824afffc8b6f0354727a4/libmeminfo/tools/librank.cpp) · [Unwind register information](https://android.googlesource.com/platform/system/core/+/8ec2afb91400818b0a8843b8917c05aba75b00db/libunwindstack/tools/unwind_reg_info.cpp) · [View compiler](https://android.googlesource.com/platform/frameworks/base/+/a1474266bf1d563cc9fbc42ca875a8fba2140ed9/startop/view_compiler/main.cc)

The exporter reproduced all 77 eligible command/API/AVD combinations with `-StartNextAvd -Execute -WhatIf`. It also verified the 23 AVDs through an inventory-only plan. Both plans completed without invoking ADB or an emulator.

## First AOSP probe review

The source review added 26 version-scoped rules and made 225 more cases eligible for capture. Each new rule specifies the exact invocation and disables further probe discovery for that case. The exporter dry run reproduced all 302 planned queries for 32 commands on 23 AVDs. The new rules are based on the reviewed source revisions. The corresponding emulator output still needs to be captured.

| Disposition | Cases | Meaning |
| --- | ---: | --- |
| `CAPTURE_READY` | 302 | A configured or reviewed query is available |
| `REUSE_HELP` | 3 | A matching build has a verified help capture |
| `REUSE_TERMINAL` | 10 | A matching build has verified terminal evidence |
| `REVIEW_PROBE` | 151 | The invocation or implementation still needs validation |
| `REVIEW_SAVED` | 1 | The saved `timeinfo -h` result on API 19 contains data and covers only one probe |
| `HOLD_SOURCE` | 7 | Source review found that `watchprops` enters its watch loop without parsing help options |
| **Total** | **474** | **60 commands on 23 AVDs** |

- For the legacy `debuggerd` implementation, a bare call starts the daemon. The reviewed query is `debuggerd -b` without a thread ID, which reaches usage before any dump. The legacy `debuggerd64` alias shares that implementation. The client used from API 26 prints usage on a bare call. [Legacy debuggerd](https://android.googlesource.com/platform/system/core/+/android-4.1.2_r1/debuggerd/debuggerd.c) · [Legacy build rules](https://android.googlesource.com/platform/system/core/+/android-7.1.1_r1/debuggerd/Android.mk) · [Android 8 client](https://android.googlesource.com/platform/system/core/+/android-8.0.0_r1/debuggerd/debuggerd.cpp)
- The reviewed `procmem` invocation uses no arguments because it requires a PID and treats `-h` as a filter that hides zero rows. `storaged -h` reaches usage before service startup in both reviewed implementations. [Procmem](https://android.googlesource.com/platform/system/extras/+/android-8.1.0_r1/procmem/procmem.c) · [Legacy storaged](https://android.googlesource.com/platform/system/core/+/fdd67a54ec43b47616893f8138d6d7029d14513b/storaged/main.cpp) · [Current storaged](https://android.googlesource.com/platform/system/core/+/main/storaged/main.cpp)
- The seven `watchprops` cases are held out of the capture plan. The reviewed implementations enter a long-running property watch loop. The plan records the source evidence separately from runtime classifications. [Android 4.1 watchprops](https://android.googlesource.com/platform/system/core/+/android-4.1.2_r1/toolbox/watchprops.c) · [Android 6 watchprops](https://android.googlesource.com/platform/system/core/+/android-6.0.0_r1/toolbox/watchprops.c)

## MCLinker and Bionic linker review

AOSP build definitions identify `ld.mc` as the MCLinker executable. The option table accepts `--help` and the driver exits after printing usage, before linking or emitting a file. The driver can return a failure exit code with that help text. The inventory lists the executable on 17 target images from API 23 through 37.1. The plan schedules only `ld.mc --help` for those images. The source review samples Android releases and the current branch. Runtime capture will verify each installed binary. [Android 6 build definition](https://android.googlesource.com/platform/frameworks/compile/mclinker/+/android-6.0.0_r1/tools/mcld/Android.mk) · [Android 16 option table](https://android.googlesource.com/platform/frameworks/compile/mclinker/+/refs/tags/android-16.0.0_r1/tools/mcld/Options.td) · [Current driver](https://android.googlesource.com/platform/frameworks/compile/mclinker/+/main/tools/mcld/Main.cpp)

| Image API | Bionic behavior on direct execution | Plan |
| --- | --- | --- |
| 16–19 | The reviewed loader startup has no CLI help parser | Hold 4 cases |
| 21–23 | The direct-execution branch reports a fatal error | Hold 5 cases |
| 24–28 | The direct-execution branch prints one descriptive line and exits successfully | Hold 8 cases |
| 29 onward | `--help` prints documented usage before selecting an executable | Keep the existing help queries |

The holds cover the available `linker` and `linker64` inventory rows. They are source findings and carry no runtime status. [Android 4.4 startup](https://android.googlesource.com/platform/bionic/+/android-4.4.4_r2/linker/linker.cpp) · [Android 6 fatal branch](https://android.googlesource.com/platform/bionic/+/android-6.0.0_r1/linker/linker.cpp) · [Android 7 direct execution](https://android.googlesource.com/platform/bionic/+/refs/tags/android-7.0.0_r1/linker/linker.cpp) · [Android 9 direct execution](https://android.googlesource.com/platform/bionic/+/android-9.0.0_r1/linker/linker_main.cpp) · [Android 10 help branch](https://android.googlesource.com/platform/bionic/+/android-10.0.0_r1/linker/linker_main.cpp)

The plan builder also searched workspace metadata and found four additional verified API 19 results. It reused help for `memtrack`, `procmem`, and `showslab`, plus a `VALID_NO_HELP` result for `timeinfo`. The build identity and artifact hashes matched.

| Current disposition | Cases |
| --- | ---: |
| `CAPTURE_READY` | 316 |
| `REUSE_HELP` | 6 |
| `REUSE_TERMINAL` | 11 |
| `REVIEW_PROBE` | 117 |
| `HOLD_SOURCE` | 24 |
| **Total** | **474** |

The exporter reproduced the 316 planned queries for 32 commands on 23 AVDs without starting an emulator. The largest pending groups are `flags_health_check` and `preopt2cachename` with 11 cases each, followed by `keystore_cli`, `sanitizer-status`, and `vintf` with nine each.

## Recovery and preopt utility review

Both executables appear on 11 images from API 29 through 37.1. The review moved those 22 cases to `HOLD_SOURCE` with separate reasons.

- `flags_health_check` has no help branch in the reviewed sources. Its missing-operand and invalid-mode paths log diagnostics. The two recognized modes can reset configuration. Keep it out of help probing and retain the source finding without assigning a runtime status. [Source-derived command notes](../../commands/android/specialized/flags_health_check/SOURCE_NOTES.md) · [Android 10 entry point](https://android.googlesource.com/platform/system/server_configurable_flags/+/refs/tags/android-10.0.0_r1/disaster_recovery/disaster_recovery.cc) · [Current entry point](https://android.googlesource.com/platform/system/server_configurable_flags/+/refs/heads/main/disaster_recovery/disaster_recovery.cc)
- `preopt2cachename` logs its usage when called without arguments and returns exit code 2 before processing a path. Android's default libbase logger sends the line to `logd` outside the standard streams. [Android 10 entry point](https://android.googlesource.com/platform/system/extras/+/refs/tags/android-10.0.0_r1/preopt2cachename/preopt2cachename.cpp) · [Current entry point](https://android.googlesource.com/platform/system/extras/+/refs/heads/main/preopt2cachename/preopt2cachename.cpp) · [Android 10 logger](https://android.googlesource.com/platform/system/core/+/refs/tags/android-10.0.0_r1/base/logging.cpp) · [Current logger](https://android.googlesource.com/platform/system/libbase/+/refs/heads/main/logging.cpp)

### Preopt runtime check

On API 33, the standard shell could not access the binary. The root invocation exited 2 with no command output. A query to the main log buffer filtered by PID and tag returned `usage: preopt2cachename preopt-location`. The exporter repeated the result in a separate run and saved the log query as part of the root capture. API 29 did not run the binary under the standard shell. API 35 denied access and its production image rejected `adb root`. The separate API 33 rule supports the existing opt-in root retry. This batch's standard-shell allowlist keeps its original counts.

| Current disposition | Cases |
| --- | ---: |
| `CAPTURE_READY` | 316 |
| `REUSE_HELP` | 6 |
| `REUSE_TERMINAL` | 11 |
| `REVIEW_PROBE` | 95 |
| `HOLD_SOURCE` | 46 |
| **Total** | **474** |

The exporter dry run still schedules 316 queries on 23 AVDs. The largest pending groups are `keystore_cli`, `sanitizer-status`, and `vintf`, with nine cases each.

## Help channel verification

The exporter verified `STDERR` for `input` on API 24 and `STDOUT` for the same invocation on API 33. The API 33 root retry of `preopt2cachename` recorded `LOGCAT`. Each observation keeps the channel with the capture and build identity. Older merged-stream captures omit the channel.

## Keystore, VINTF, and sanitizer review

- The nine remaining `keystore_cli` cases can use a bare probe. The argument-count guard prints usage before opening the keystore socket or connecting to Binder. [Android 4.2 source](https://android.googlesource.com/platform/system/security/+/refs/tags/android-4.2.2_r1/keystore/keystore_cli.cpp) · [Android 8 source](https://android.googlesource.com/platform/system/security/+/refs/tags/android-8.0.0_r1/keystore/keystore_cli.cpp)
- Seven `vintf` cases from API 28 onward can use `--help`. The two Android 8 cases stay on hold because their entry point ignores arguments and produces a compatibility metadata dump. [Android 8.1 source](https://android.googlesource.com/platform/system/libvintf/+/refs/tags/android-8.1.0_r1/main.cpp) · [Android 9 source](https://android.googlesource.com/platform/system/libvintf/+/refs/tags/android-9.0.0_r1/main.cpp)
- Nine `sanitizer-status` cases stay on hold. The reviewed implementations run self-tests on a bare invocation and have no help branch. The generator excludes the binary from automatic discovery. [Android 10 source](https://android.googlesource.com/platform/tools/security/+/refs/tags/android-10.0.0_r1/sanitizer-status/sanitizer-status.c) · [Android 14 source](https://android.googlesource.com/platform/tools/security/+/refs/tags/android-14.0.0_r1/sanitizer-status/sanitizer-status.cpp)

| Current disposition | Cases |
| --- | ---: |
| `CAPTURE_READY` | 332 |
| `REUSE_HELP` | 6 |
| `REUSE_TERMINAL` | 11 |
| `REVIEW_PROBE` | 68 |
| `REVIEW_SAVED` | 1 |
| `HOLD_SOURCE` | 56 |
| **Total** | **474** |

The exporter reproduced all 332 queries in a dry run. The saved API 33 `preopt2cachename` case contains a standard-shell denial and a separate verified root document. The new `keystore_cli` and `vintf` queries remain to be captured on the target images.

## Remaining probe review

The review covered all 68 pending command/API pairs. It added 39 capture queries, put 20 cases on hold with source evidence, and left nine cases pending because the image-specific implementation could not be verified. Source references in the table are representative. The local review JSON records the other inspected revisions and the plan lists the exact target images.

| Command | New cases | Decision |
| --- | ---: | --- |
| `abcc` | 1 | Bare invocation reaches usage before file handling. [AOSP](https://android.googlesource.com/platform/frameworks/compile/libbcc/+/refs/tags/android-4.2.2_r1/tools/abcc/Main.cpp) |
| `alloctop` | 4 | `--help` returns before reading allocation data. [AOSP](https://android.googlesource.com/platform/system/memory/libmeminfo/+/refs/tags/android-17.0.0_r1/tools/alloctop/src/main.rs) |
| `check_prereq` | 7 | Bare invocation reaches usage before checking properties. [AOSP](https://android.googlesource.com/platform/build/+/refs/tags/android-6.0.0_r1/tools/check_prereq/check_prereq.c) |
| `codec` | 3 | `-h` exits before starting media processing. [AOSP](https://android.googlesource.com/platform/frameworks/av/+/refs/tags/android-4.3_r1/cmds/stagefright/codec.cpp) |
| `dnschk`, `httpurl` | 8 | Bare invocation reaches usage before any network operation. [Shared AOSP parser](https://android.googlesource.com/platform/system/extras/+/refs/tags/android-9.0.0_r1/multinetwork/common.cpp) |
| `idlcli` | 5 | `--help` reaches usage through argument rejection before dispatch. Capture may include a diagnostic. [AOSP parser](https://android.googlesource.com/platform/frameworks/native/+/refs/tags/android-14.0.0_r1/cmds/idlcli/IdlCli.h) · [Usage dispatcher](https://android.googlesource.com/platform/frameworks/native/+/refs/tags/android-11.0.0_r1/cmds/idlcli/utils.h) |
| `incident` | 3 | `-h` on the remaining recent images exits before requesting a report. [AOSP](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-17.0.0_r1/cmds/incident/main.cpp) |
| `iorap.inode2filename` | 3 | `--help` exits before scanning paths. [AOSP](https://android.googlesource.com/platform/system/iorap/+/refs/tags/android-12.0.0_r1/src/inode2filename/main.cc) |
| `layertracegenerator` | 1 | On API 34, three operands reach the usage guard. The first two operands are paths beneath `/dev/null` to prevent file access if the installed parser differs. [AOSP](https://android.googlesource.com/platform/frameworks/native.git/+/refs/tags/android-14.0.0_r1/services/surfaceflinger/Tracing/tools/main.cpp) |
| `pbtombstone` | 4 | `--help` exits before opening a tombstone. [AOSP](https://android.googlesource.com/platform/system/core/+/refs/tags/android-17.0.0_r1/debuggerd/pbtombstone.cpp) |

| Held command | Cases | Reason |
| --- | ---: | --- |
| `apexd-lsof.sh` | 3 | The argument guard emits a log-only diagnostic. A valid path starts an operational listing. [AOSP](https://android.googlesource.com/platform/system/apex/+/refs/tags/android-17.0.0_r1/tools/apexd-lsof.sh) |
| `cpu-target-features` | 4 | The entry point ignores arguments and prints feature data. [AOSP](https://android.googlesource.com/platform/bionic/+/refs/tags/android-16.0.0_r1/cpu_target_features/main.cpp) |
| `halutil` | 3 | A bare invocation prints usage if initialization succeeds. The historical implementation attempts to bring `wlan0` up, initializes the Wi-Fi HAL, and starts an event thread before reaching usage. The `-h` option runs a scan test. The exact emulator variant needs identification. [Initialization](https://android.googlesource.com/platform/frameworks/opt/net/wifi/+/c6249cc/service/tools/halutil/halutil.cpp#120) · [Usage guard](https://android.googlesource.com/platform/frameworks/opt/net/wifi/+/c6249cc/service/tools/halutil/halutil.cpp#1192) |
| `mediacodeclist_generator` | 2 | The entry point starts a Binder service. [AOSP](https://android.googlesource.com/platform/frameworks/av/+/refs/tags/android-17.0.0_r1/media/mediacodeclist_generator/main.cpp) |
| `memtrack` | 2 | The root check runs before parsing. A privileged `--help` should reach usage through the unknown-option branch. Keep this outside the standard-shell batch. [AOSP](https://android.googlesource.com/platform/system/extras/+/refs/tags/android-5.1.1_r1/memtrack/memtrack.cpp) |
| `mm_events` | 5 | The service script arms a Perfetto trace and has no help parser. [AOSP](https://android.googlesource.com/platform/external/perfetto/+/refs/tags/android-15.0.0_r1/tools/mm_events) |
| `printflags` | 1 | The entry point ignores arguments and reads flag data. [AOSP](https://android.googlesource.com/platform/build.git/+/refs/tags/android-15.0.0_r1/tools/aconfig/printflags/src/main.rs) |

At planning time, the saved inventory established the names of `add-property-tag` on APIs 16, 17, 18, 19, 21, 22, 23, and 25 and `ndk_translation_compiler` on API 27. Their queries were later verified in the [static review follow-up](#static-review-follow-up). At this stage, the source registry included 61 verified release/API links.

| Current disposition | Cases |
| --- | ---: |
| `CAPTURE_READY` | 371 |
| `REUSE_HELP` | 6 |
| `REUSE_TERMINAL` | 11 |
| `REVIEW_PROBE` | 9 |
| `REVIEW_SAVED` | 1 |
| `HOLD_SOURCE` | 76 |
| **Total** | **474** |

The dry run reproduced all 371 scheduled queries on 23 AVDs before the native capture.

## Native capture and replay

The November 27 generation run executed all 371 scheduled cases in read-only mode and used one launch for each of the 23 AVDs. It completed in 10 minutes and 14 seconds. Each build fingerprint matched the inventory used in the plan. Four sampled `procrank` attempts stopped at 1,000 characters. No recorded probe reached the execution timeout.

| Outcome | Native classifier | After offline replay |
| --- | ---: | ---: |
| Valid help | 259 | 264 |
| Valid help with diagnostics | 28 | 31 |
| Confirmed runtime output without help | 6 | 6 |
| Listed and reported as inaccessible or not found | 32 | 32 |
| Shell reported not found without a matching verified listing | 11 | 11 |
| Unresolved | 35 | 27 |
| **Total** | **371** | **371** |

The offline replay recovered five `pintool` documents by matching their usage heading and syntax line. It recovered three `gsi_tool` documents by removing the exact service-readiness warning at the output boundary when the capture contained complete usage. The rejected switch remains a diagnostic. The original raw captures remain available for both changes.

| Capture issue after the first replay | Cases | Evidence |
| --- | ---: | --- |
| `hid` | 13 | Empty shell output with exit 1. A separate API 33 test recorded `Usage: hid [FILE]` in the process-scoped `HID` log. [AOSP](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-14.0.0_r1/cmds/hid/src/com/android/commands/hid/Hid.java#37) |
| `simpleperf_app_runner` | 7 | Empty shell output with exit 1 on APIs 29–35. API 36 and later yielded shell help. The API 33 follow-up recorded SELinux denials for inherited ADB sockets and no usage message. |
| `bootctl` | 5 | The tool reported an unavailable boot-control module before it could print usage. |
| `aflags` | 2 | APIs 36 and 36.1 reported that root is required. |

The processing preview combines the 371 captured cases, 17 verified results reused for previous gaps, and 36 verified observations from already published API ranges. All referenced documents and captures are checked before the diffs are prepared.

## Initial processed staging snapshot

The preview verified 424 observations, including 337 with help, and prepared 44 distinct diffs. It skipped 248 identical adjacent comparisons. DeepSeek processed one complete diff history per selected command. Flash made 14 calls, and Pro made two calls for the five unresolved decisions. The combined peak-rate estimate from recorded usage was $0.0768051.

The first `librank` response failed validation because one citation referenced a context line. The reviewed result treats removal of a rejected-switch diagnostic as a presentation change and marks the three actual option additions separately. For `incident`, the source confirms that Android 9 already resolved the unspecified privacy policy to AUTOMATIC. The new `-r` and `-s` options therefore determine the classification. Five reviewed decisions were saved by exact diff ID and replayed without further provider calls. [Android 12 librank options](https://android.googlesource.com/platform/system/memory/libmeminfo/+/refs/tags/android-12.0.0_r1/tools/librank.cpp#372) · [Android 14 OOM option](https://android.googlesource.com/platform/system/memory/libmeminfo/+/refs/tags/android-14.0.0_r1/tools/librank.cpp#131) · [Android 9 incident privacy fallback](https://android.googlesource.com/platform/frameworks/base/+/refs/tags/android-9.0.0_r1/cmds/incidentd/src/Privacy.cpp#62)

All four usage-heading review groups were resolved against the captured output and AOSP. The registry records explanations for 26 command/API/build observations. The initial snapshot held 95 documents, with 38 commands ready, four commands with unresolved captures, and six with no staged help. All 44 diffs had an accepted decision.

## Capture follow-up

- `hid` returned the same one-line usage on all 13 affected images. The invocation had no operands. The exporter matched the exact usage line for the launched PID under the case-sensitive `HID` tag and recorded `helpChannel: LOGCAT`. The normalized document hash matches API 26.
- `simpleperf_app_runner` returned help with exit code 1 using `adb shell -tt` on all seven images from API 29 through 35. The standard non-TTY transport captured no usage on these builds. AOSP grants this command access to the terminal on older images. The one new diff spans API 30 to 31. The Android 12 parser adds `--user` and `--show-app-type`, supporting a `DIFFERENT-FEATURE_ADDED` decision. [AOSP SELinux policy](https://android.googlesource.com/platform/system/sepolicy/+/refs/heads/android13-qpr3-c-s3-release/private/simpleperf_app_runner.te) · [Android 11 parser](https://android.googlesource.com/platform/system/extras/+/refs/tags/android-11.0.0_r1/simpleperf/simpleperf_app_runner/simpleperf_app_runner.cpp#188) · [Android 12 parser](https://android.googlesource.com/platform/system/extras/+/refs/tags/android-12.0.0_r1/simpleperf/simpleperf_app_runner/simpleperf_app_runner.cpp#181)
- The `bootctl` captures on APIs 30–34 exit with code 70 and report that the boot control HAL is unavailable. AOSP obtains the HAL before printing usage. Offline replay marks the exact diagnostic as `DEPENDENCY_UNAVAILABLE` and the result as `EXECUTION_FAILED`. [AOSP bootctl change](https://android.googlesource.com/platform/system/extras/+/b8e0d188d0b6b0d1a20f4fcd8f9cfaea56633291%5E2..b8e0d188d0b6b0d1a20f4fcd8f9cfaea56633291/)
- The `aflags` wrapper prints `Error: must be root` with exit code 0 on APIs 36 and 36.1. The exporter now classifies the message as `PERMISSION_DENIED`. Both images rejected the root retry with `adbd cannot run as root in production builds`. [AOSP aflags root check](https://android.googlesource.com/platform/packages/modules/ConfigInfrastructure/+/main/aflags/src/main.rs#330)

The follow-up brings the batch to 315 valid help captures out of 371 (84.9%). Seven probes ended in confirmed execution failures. The full preview contains 424 observations, including 357 with valid help. The updated staging snapshot contains 96 documents and 45 accepted diffs, with 40 commands ready, two blocked by the execution failures, and six with no staged help. Processing reused the existing classifier replies and applied the AOSP-backed decision by diff ID without sending more model requests. The current manifest path is recorded in `processing/batch.json`.

## Catalog publication

The 40 ready command families were checked against the catalog. Publication added 86 pages with 317 API observations, including 32 new command families. For commands with existing coverage, the publication split staged ranges at existing page boundaries and copied only uncovered API spans. The published `librank` page at API 16 and `procrank` page at API 35 differ from their staging group's representative text, so those API-specific pages were retained. All existing catalog text files and all new pages matched their expected hashes after the copy.

The local `published.json` receipt lists the added files, hashes, APIs, and preserved observations. The two blocked families and the six families without help retain their staging records.

## Static review follow-up

The nine outstanding `REVIEW_PROBE` cases had no verified help invocation. The review extracted the two installed programs directly from the SDK system images with 7-Zip and matched each image's fingerprint to the original inventory. It examined the program arguments and usage branches with LLVM disassembly. Extracted programs, file hashes, and string offsets are recorded under the local `static-review` directory.

- A bare `add-property-tag` reaches the missing-operand usage branch before opening the properties file. It returned an identical 266-byte help document on all eight affected images. The saved pages cover APIs 16–23 and 25. [Published help](../../commands/android/specialized/add-property-tag/)
- The API 27 `ndk_translation_compiler` parser rejects `-h` and prints its embedded `Usage: compiler` text. The capture retains the rejected-switch diagnostic and records `switchAccepted: false`. The build-specific heading is recorded in the review registry. [Published help](../../commands/android/specialized/ndk_translation_compiler/)

The read-only emulator run verified all nine native queries. All normalized help texts matched the embedded usage strings. The combined processing snapshot contains 433 observations, 366 with help, and 99 staged documents. The 45 accepted diffs were reused without additional model calls. Three new pages were added to the specialized Android catalog. The saved `timeinfo` result on API 19 already records verified runtime output without help.

## Root image follow-up

The SDK now includes the API 36 AOSP x86_64 image (revision 2) and the API 36.1 Google APIs x86_64 image (revision 4). The local diagnostic AVD directory is `%USERPROFILE%\.android\poweradb-diagnostics-avd`. Its two profiles are `PowerAdb_Root_API_36` and `PowerAdb_Root_API_36_1`. Select this directory with `ANDROID_AVD_HOME` when launching these AVDs.

Both images are `userdebug` builds. The exporter captured `aflags --help` with UID 0, verified the transition from UID 2000 to UID 0 and back to UID 2000 on each emulator, and shut down both emulators. Each API metadata entry records `requiresRoot: true`, the specific image fingerprint, and references to the original denial and privileged capture. The help texts matched byte for byte and were published as one privileged page. Captures and the processed manifest are under `AdbHelp/.raw-adb-help/root-image-diagnostics`. [Published root help](../../commands/android/specialized/aflags/root/aflags%2036-36.1.txt)

The five `bootctl` cases still require images with the boot control HAL.

## Local plan files

The run data is under `AdbHelp/.raw-adb-help/plan-60-2026-11-27`.

- `plan.json` lists the 60 commands, their published API ranges, and the disposition of each unpublished case by AVD.
- `aosp-review.json` records the reviewed version ranges, exact arguments, and source links.
- `ready-rules.json` contains the explicit per-API rules for the capture-ready subset.
- `exporter-dry-run.json` records the 371 queries planned by the exporter.
- `Build.py` reconstructs the inventory and verifies reusable results from workspace and raw capture metadata.
- `capture-audit.json` records the native outcomes, probe stops, and issue signatures. The `capture-reassessment.json` links the eight offline decisions to their independent raw captures.
- `silent-usage-logcat-api33.json` contains the separate PID-scoped diagnostic captures for `hid` and `simpleperf_app_runner`.
- `capture-followup.json` links all 27 cases to their original and reviewed captures. The `hid-followup`, `aflags-followup`, and `simpleperf_app_runner-followup` directories retain the native logs.
- `static-review/image-evidence.json` records the installed binary hashes and usage offsets. `static-review/runtime-verification.json` links those findings to the nine saved native captures.

Group new verified probes by AVD before capture to reuse each launch. The ready subset already spans all 23 AVDs. The source holds and remaining review cases retain their own dispositions and stay outside the exporter allowlist.
