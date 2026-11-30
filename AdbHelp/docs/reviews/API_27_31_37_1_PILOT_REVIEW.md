# API 27, 31, and 37.1 generation pilot

November 23, 2026. The pilot carried forward the 40-command sample and added `sha512sum`, `md5sum`, `sha1sum`, `sha256sum`, `base64`, `base32`, `tsort`, `sum`, `fmt`, and `pr`. The [local pilot root](../../.raw-adb-help/archive/api27-31-37_1-pilot/) contains the command list, output, and audit.

| API | Cases | Nonempty help | Functioning without help | Not found | Failed | Unresolved | Zero-byte docs |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 27 | 50 | 31 | 4 | 15 | 0 | 0 | 19 |
| 31 | 50 | 33 | 4 | 13 | 0 | 0 | 17 |
| 37.1 | 50 | 34 | 4 | 12 | 0 | 0 | 16 |
| Total | 150 | 98 | 12 | 40 | 0 | 0 | 52 |

The four checksum commands and `base64` provided help on all three APIs. `fmt` provided help on API 31 and 37.1. `base32`, `tsort`, `sum`, and `pr` were unavailable on all three images. Among the carried-forward cases, `getopt` provided help on API 37.1 and was unavailable on API 27 and 31.

Checksum commands printed a digest of empty input during bare discovery. The saved document for each was collected with `--help`. The API 37.1 `sha512sum` document retains the shared Toybox heading `usage: ???sum` as printed. The API 37.1 runtime returned `37.1` from `ro.build.version.sdk_full`, providing a second native check of minor API handling.

Run `20261123T190111107Z-2c478edb` completed without probe timeouts, and each emulator released its ports during cleanup. The audit verified 150 document hashes and cache entries and matched all 278 saved command captures to native log events. The pilot produced 1,180 pending child observations across the three APIs.

Offline replay also revalidated the 292-case baseline and the 98 API 22/29 and 25/33 cases against the current generator and rules. It preserved the classifications and help contents. [Baseline replay record](../../.raw-adb-help/legacy-metadata/sdk-full-revalidation-2026-11-23.json)

The baseline and four local pilots now cover 618 cases and 385 nonempty help documents across 12 API levels.
