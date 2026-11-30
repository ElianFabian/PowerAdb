# Inventory-directed command pilot

November 23, 2026. The sample selected command/API pairs observed in the existing binary inventories that had no direct shell result. It added 15 commands on API 16 and 30 each on API 23, 30, and 37.1. The [local pilot root](../../.raw-adb-help/archive/inventory-directed-sample/) contains the selection, native captures, and audit.

| API | Cases | Nonempty help | Functioning without help | Unresolved |
| --- | ---: | ---: | ---: | ---: |
| 16 | 15 | 8 | 7 | 0 |
| 23 | 30 | 26 | 4 | 0 |
| 30 | 30 | 29 | 1 | 0 |
| 37.1 | 30 | 29 | 1 | 0 |
| Total | 105 | 92 | 13 | 0 |

The audit matched 201 retained captures to native logs and verified document hashes and cache eligibility. A bare API 37.1 `df` probe timed out. Its explicit help succeeded. The main runs released emulator ports for all four AVDs.

Offline replay recovered three nonempty documents from legacy `cat` and `dd` usage. API 16 concatenated the option diagnostic and the usage line. The normalizer separates that boundary and records the transformation. API 23 `dd` used a command-prefixed usage line, which remains verbatim. Replay also classified five functioning/no-help cases. Legacy `dmesg` returned timestamped kernel records for `--help`. API 23 `df` returned a filesystem table bare and treated `--help` as a missing path. The observed shell `pwd` printed an absolute path bare and rejected the switch on API 23, 30, and 37.1.

Four initially unresolved cases now have `VALID_NO_HELP` and zero-byte documents. The generator matches the observed no-help response before trying the configured runtime control. API 16 `ifconfig lo` returned loopback interface data, API 23 `sleep 0` returned remote code zero, and API 16 and 23 `gzip` preserved a test string through compression and decompression. The gzip control also tried `-h` through the same in-memory pipeline after checking that no file named `-h` was present. [Native verification](../../.raw-adb-help/archive/inventory-runtime-verification/)

Combined coverage is 1,476 cases and 813 help documents across 23 API levels, with zero unresolved cases. The number of observed binary/API pairs without a direct probe fell from 6,505 to 6,400.
