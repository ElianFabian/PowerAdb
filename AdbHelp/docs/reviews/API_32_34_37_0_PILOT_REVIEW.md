# API 32, 34, and 37.0 generation pilot

November 23, 2026. The pilot carried forward 70 names and added `vmstat`, `iostat`, `lslocks`, `lscpu`, `lsmem`, `lsblk`, `findmnt`, `fuser`, `pmap`, and `pgrep`. The [local pilot root](../../.raw-adb-help/archive/api32-34-37_0-pilot/) holds the command selection, logs, and audit.

| API | Cases | Nonempty help | Functioning without help | Unavailable | Of which listed | Failed | Unresolved |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 32 | 80 | 44 | 4 | 32 | 1 | 0 | 0 |
| 34 | 80 | 44 | 4 | 32 | 1 | 0 | 0 |
| 37.0 | 80 | 46 | 4 | 30 | 1 | 0 | 0 |
| Total | 240 | 134 | 12 | 94 | 3 | 0 | 0 |

`vmstat`, `pmap`, and `pgrep` yielded help on all three APIs. All three images listed `blkid` in their installed binary inventories, while the shell reported it inaccessible or not found. The audit matched each `LISTED_NOT_FOUND` inventory proof to the native event. API 37.0 reported `37.0` through `ro.build.version.sdk_full`.

Run `20261123T192237599Z-ce546786` completed without probe timeouts, and each emulator released its ports. The audit matched all 404 command captures to native log events and verified all 240 document hashes and cache entries.

## Coverage across local images

The verified baseline and local pilots cover 1,371 cases and 721 help documents at all 23 configured API levels. The collection has 169 distinct command keys. Eighteen commands have observations at every level.

The captured `/system/bin` and `/system/xbin` inventories contain 7,340 observed binary/API pairs after deduplication within each API. Of those, 6,505 have no direct shell command observation in this collection. The figure counts only names visible in the captures because some directory inventories are partial. The [coverage audit](../../.raw-adb-help/archive/api32-34-37_0-pilot/coverage.txt) lists the per-API figures and frequently observed names for selecting the next command sample.
