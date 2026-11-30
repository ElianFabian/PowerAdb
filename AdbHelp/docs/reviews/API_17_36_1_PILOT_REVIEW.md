# API 17 and 36.1 generation pilot

November 23, 2026. The pilot carried forward the 30-command selection and added `od`, `hd`, `hexdump`, `split`, `join`, `expand`, `unexpand`, `tac`, `factor`, and `iconv`. The rules excluded `cmd` and `toybox` on API 17. Results and logs are in the [local pilot root](../../.raw-adb-help/archive/api17-36_1-pilot/).

| API | Cases | Nonempty help | Functioning without help | Not found | Failed | Unresolved | Zero-byte docs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 17 | 38 | 6 | 13 | 18 | 1 | 0 | 31 |
| 36.1 | 40 | 28 | 4 | 8 | 0 | 0 | 12 |
| Total | 78 | 34 | 17 | 26 | 1 | 0 | 43 |

The first run, `20261123T185242553Z-d80d49ca`, completed API 17 and stopped at API 36.1 because the image supplied an empty `ro.build.version.sdk_minor`. Android 16 QPR reads `ro.build.version.sdk_full`. The exporter now reads that property, checks agreement with the major property, and validates the complete version against the AVD. The retry, `20261123T185450030Z-47b48455`, observed `36.1` and finished both APIs. [AOSP runtime version implementation](https://android.googlesource.com/platform/frameworks/base/+/android16-qpr2-release/core/java/android/os/Build.java#436)

The API 17 follow-up, `20261123T185648511Z-2ee44985`, verified two cases:

- `mount` lists mounts when bare and rejects `--help`. The source prints usage when the device and target operands are missing. The probe `mount -t tmpfs` produced that usage line, and the API 17 rule now saves it. [Android 4.2.2 Toolbox source](https://android.googlesource.com/platform/system/core.git/+/android-4.2.2_r1/toolbox/mount.c)
- `dumpsys` printed the expected service-list prefix. The exact response `Can't find service: --help` showed it treated the switch as a service name. The follow-up confirmed the same behavior for `-h`. The pre-19 fallback recognizes the service-list prefix alongside the completed `--help` rejection and saves a zero-byte document. [Android 4.2.2 dumpsys source](https://android.googlesource.com/platform/frameworks/native/+show/android-4.2.2_r1/cmds/dumpsys/dumpsys.cpp)

Replay preserved all 33 help documents from the retry and added the API 17 `mount` help. API 17 `route` still records the observed argument failure. Emulator cleanup released the ports after each run. Earlier pilot and baseline captures remain reviewable. Their cache entries are keyed to the earlier generator and rules versions.

The baseline and three local pilots cover 468 cases and 287 nonempty help documents across nine API levels.
