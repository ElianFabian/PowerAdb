# API 16, 18, 23, and 36.0 generation pilot

November 23, 2026. The pilot carried forward the 50-command sample and added `md5`, `sha224sum`, `sha384sum`, `sha3sum`, `b2sum`, `ascii`, `egrep`, `fgrep`, `diff`, and `column`. The [local pilot root](../../.raw-adb-help/archive/api16-18-23-36_0-pilot/) contains the selection, results, and audit. The exporter stores API 36.0 under the key `36`.

| API | Cases | Nonempty help | Functioning without help | Not found | Failed | Unresolved | Zero-byte docs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 16 | 58 | 7 | 13 | 37 | 1 | 0 | 50 |
| 18 | 58 | 7 | 14 | 36 | 1 | 0 | 50 |
| 23 | 59 | 24 | 10 | 25 | 0 | 0 | 35 |
| 36.0 | 60 | 39 | 4 | 17 | 0 | 0 | 21 |
| Total | 235 | 77 | 41 | 115 | 2 | 0 | 156 |

Bare `md5` printed `md5 file ...` on API 16 and 18. The rule recognizes that exact synopsis so the successful bare capture becomes the help document. `md5` was unavailable on API 23 and 36.0.

On API 16, 18, and 23, native `mount --help` returned an invalid option. The follow-up verified that `mount -t tmpfs` prints usage when invoked without a device or mount point. The API 16–23 rule now tries this fallback after `--help`. Offline replay preserved the original 72 help documents and recovered five more from these two patterns. [Android 4.1.2 Toolbox source](https://android.googlesource.com/platform/system/core/+show/android-4.1.2_r1/toolbox/mount.c) · [Android 4.3.1 Toolbox source](https://android.googlesource.com/platform/system/core/+show/android-4.3.1_r1/toolbox/mount.c) · [Android 6.0.1 Toolbox source](https://android.googlesource.com/platform/system/core/+show/android-6.0.1_r1/toolbox/mount.c)

All nine timeouts in the main run occurred on API 23 bare probes of utilities that can read stdin. Each affected command provided help on its explicit probe. The failed rows in the table are `route` on API 16 and 18, which returned `Invalid argument`. API 23 `route` provided help. API 36.0 reported `36.0` through `ro.build.version.sdk_full`.

In the isolated stdin control, bare `cksum`, `od`, and `expand` each reached a four-second timeout. All three exited successfully in 70–110 milliseconds with stdin redirected to `/dev/null` inside Android. The control is stored separately from the command statuses. [Control captures](../../.raw-adb-help/archive/api23-stdin-control/)

The main run was `20261123T190740738Z-046cb151` and the mount follow-up was `20261123T191110201Z-e0618486`. The audit matched all 386 retained command captures to native events and verified document hashes and cache eligibility. Both runs recorded released emulator ports for each AVD.

Offline replay revalidated the earlier 618 cases against the expanded rule registry and preserved the classifications and existing help text. [Baseline replay record](../../.raw-adb-help/legacy-metadata/legacy-mount-revalidation-2026-11-23.json)

The baseline and local pilots now cover 853 cases and 462 nonempty help documents across 16 API levels.
