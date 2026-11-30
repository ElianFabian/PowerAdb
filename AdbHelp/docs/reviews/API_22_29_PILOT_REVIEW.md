# API 22 and 29 generation pilot

November 23, 2026. The pilot used the standard generation rules and two installed AVDs, `Phone_API_22` and `Phone_API_29`. Results and logs are stored under [the local pilot root](../../.raw-adb-help/archive/api22-29-pilot-20261123/). The verified API 19/24/35 collection remains the production baseline. The pilot also preserves the existing experimental API 22 metadata in the project root.

| API | Cases | Nonempty help | Functioning without help | Unavailable | Execution failure | Unresolved | Zero-byte documents |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 22 | 18 | 3 | 14 | 0 | 1 | 0 | 14 |
| 29 | 20 | 15 | 4 | 1 | 0 | 0 | 5 |
| Total | 38 | 18 | 18 | 1 | 1 | 0 | 19 |

The selection was `cmd`, `toybox`, `svc`, `input`, `content`, `dumpsys`, `ls`, `ps`, `realpath`, `getenforce`, `uptime`, `getprop`, `lsof`, `netstat`, `echo`, `true`, `false`, `test`, `lsmod`, and `route`. The registry excluded `cmd` and `toybox` on API 22.

The review matched all 94 saved command captures to native log events and verified the 37 document hashes and cache entries. On API 22, `input`, `content`, and `svc` provided help. `ps --help` only printed column headers, and `dumpsys --help` treated the switch as a service name. On API 29, both commands provided full help. The normalizer removed the recognized `content` diagnostic on both APIs and retained it in the capture. `route` returned `Invalid argument` on API 22. On API 29 the shell reported it as unavailable.

The first run, `20261123T180840867Z-e6ed28b2`, stopped after a concurrent audit reader locked the Windows event log. The resumed run, `20261123T181235540Z-e4bd06dd`, reused 34 results, retried the API 22 `route` failure, and filled the three missing API 29 results. Both runs logged emulator cleanup with the ports released. No ADB probe timed out.

## Candidate sample

The pilot produced 362 pending observations. API 22 contributed four from `svc`. API 29 contributed seven from `svc`, 156 from `cmd`, and 195 from `toybox`. I also checked six API 35 observations from the existing queue against their source lines.

| Observations | Review |
| --- | --- |
| `svc power`, `cmd package` | Individual help already captured on API 35. |
| `toybox uname`, `toybox readlink`, `cmd activity` | Three unverified names with a configured child-help invocation. Suitable for a targeted follow-up. |
| `cmd notification post` | Inline syntax mentions `--help`. The current one-level child resolver does not cover this invocation. |

## Offline diff sample

Compared the normalized, verified API 22 and API 29 documents using zero-context Git diffs. The hunk payloads totaled 2,415 characters, including line separators. Each contains a documented feature addition that calls for separate help groups.

| Command | Diff characters | Feature addition in the API 29 help |
| --- | ---: | --- |
| `input` | 856 | Display selection via `-d DISPLAY_ID` |
| `content` | 907 | Null bindings and the `write` and `gettype` subcommands |
| `svc` | 652 | `nfc`, `bluetooth`, and `system-server` |
