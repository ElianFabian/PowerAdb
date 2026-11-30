# API 21, 26, 28, and 30 generation pilot

November 23, 2026. The pilot carried forward 60 command names and added `blkid`, `lsusb`, `lspci`, `readelf`, `getfattr`, `getcap`, `hostid`, `getsebool`, `filefrag`, and `elfdump`. The [local pilot root](../../.raw-adb-help/archive/api21-26-28-30-pilot/) contains the selection, captures, and audit.

| API | Cases | Nonempty help | Functioning without help | Unavailable | Failed | Unresolved |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 21 | 68 | 9 | 14 | 44 | 1 | 0 |
| 26 | 70 | 36 | 4 | 30 | 0 | 0 |
| 28 | 70 | 39 | 4 | 27 | 0 | 0 |
| 30 | 70 | 41 | 4 | 25 | 0 | 0 |
| Total | 278 | 125 | 26 | 126 | 1 | 0 |

API 21 provided help for `blkid` and `getsebool`, including their recorded diagnostics. API 30 listed `blkid` in `/system/bin`, but the shell reported it inaccessible or not found. The result retains the verified inventory proof and uses `LISTED_NOT_FOUND`. The single execution failure was `route` on API 21, which returned `Invalid argument`.

Run `20261123T191710691Z-ad258794` completed with no probe timeouts. All four emulators released their ports. The audit matched 456 command captures to native log events, verified all 277 generated document hashes and cache entries, and matched the `blkid` inventory proof to its native event.

## API 23 stdin verification

The exporter now sends EOF to shell commands inside Android by appending `</dev/null` after the stderr merge. In run `20261123T191632115Z-b7689db3`, all nine affected bare probes completed with exit code zero in 59–174 ms. All nine help hashes matched the earlier API 23 documents. The refreshed pilot metadata references the successful captures. The original timeout captures and events remain available. [Verification run](../../.raw-adb-help/archive/api23-stdin-verification/)

Offline replay revalidated earlier cases against the current exporter, preserving their existing classifications and help text. [Baseline replay record](../../.raw-adb-help/legacy-metadata/remote-eof-revalidation-2026-11-23.json)

The baseline and local pilots now cover 1,131 cases and 587 nonempty help documents across 20 API levels.
