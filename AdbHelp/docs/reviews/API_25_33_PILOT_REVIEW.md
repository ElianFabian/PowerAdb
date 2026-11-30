# API 25 and 33 generation pilot

November 23, 2026. The pilot used the current generation rules on `Phone_API_25` and `Phone_API_33`. The [local pilot root](../../.raw-adb-help/archive/api25-33-pilot/) stores results, captures, and the audit. The 20 command names from the API 22/29 selection were carried forward. Ten new names were added to the collection: `mount`, `cksum`, `cmp`, `comm`, `fold`, `nl`, `paste`, `rev`, `strings`, and `getopt`.

| API | Cases | Nonempty help | Functioning without help | Not found | Execution failures | Unresolved | Zero-byte documents |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 25 | 30 | 21 | 6 | 3 | 0 | 0 | 9 |
| 33 | 30 | 22 | 4 | 4 | 0 | 0 | 8 |
| Total | 60 | 43 | 10 | 7 | 0 | 0 | 17 |

Seven of the ten new command names provided help on both APIs. `fold`, `rev`, and `getopt` returned shell not-found diagnostics on both. API 25 `route` listed routes without arguments and printed help with `--help`. API 33 returned not found. API 25 `ps` printed a process table and treated `--help` as a PID. API 33 `ps --help` printed usage.

API 33 `realpath --help` returned native help headed `usage: readlink FILE...`. The stored document preserves that heading. API 33 `cmp --help` printed a complete usage document and exited with code 2. The recorded help status is valid and switch acceptance remains unknown. Both API 25 system binary inventories had usable names and permission diagnostics, so their completeness is recorded as partial.

Run `20261123T184827186Z-ef1f025a` finished with no probe timeouts and released the emulator ports after each run. The audit matched all 124 command captures to native log events and checked all 60 document hashes and cache entries. The child review queue contains 277 observations on API 25 and 423 on API 33.

The verified baseline and the two local pilots together cover 390 cases and 253 nonempty help documents across API 19, 22, 24, 25, 29, 33, and 35.
