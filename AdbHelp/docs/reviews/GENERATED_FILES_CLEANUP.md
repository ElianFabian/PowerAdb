# Generated files cleanup dry run

November 25, 2026. This audit measured selected generated folders under `AdbHelp/.raw-adb-help` and checked for inbound references in project documentation, scripts, and JSON records, including ignored run artifacts. Paths below are relative to that folder. Counts and sizes are a snapshot. The dry run left the generated files in place.

## First-pass archive candidates

These 14 directories contain **1,571 files totaling 20.86 MiB**. The scan found no inbound project references for these directories. A reversible archive move on the same volume would reduce directory clutter and keep the data available for recovery.

| Directory group | Exact names or unique hash prefixes | Files | Size |
| --- | --- | ---: | ---: |
| `cmd-services-2026-11-24/processed/` | `6d982c903e3c`, `df953f49a58f` | 714 | 9.46 MiB |
| `common-android-full-2026-11-24/processed/` | `01140751e476`, `0350dd09bd09`, `053fb4bf12b1`, `f1102e419947` | 752 | 7.50 MiB |
| `cmd-services-2026-11-24/` | `working-preview`, `cache-integrity-fixture` | 10 | 1.47 MiB |
| `processing-preview/` | `android-relevance-test`, `dispatcher-catalog-test`, `layout-smoke` | 14 | 1.78 MiB |
| `processing-preview/processed-pilot/` | `7901d057efe2`, `9383e230b2a3`, `a02f66b415c9` | 81 | 0.65 MiB |

The retained pilot snapshot `da86051c38be` has the same 24 output paths and document hashes as `7901d057efe2`. The two 27-page snapshots have identical output paths and document hashes and predate the completed pilot. The `layout-smoke` folder has a request with no reply.

## Retain or resolve references first

| Path or group | Size | Dependency and cleanup condition |
| --- | ---: | --- |
| `cmd-services-2026-11-24/processed/7f79e12b5f8a…` and `97183bd26158…` | 9.53 MiB | The run review links to both historical snapshots. Update those links when archiving them. |
| `cmd-services-2026-11-24/processed/91de59408998…` | 5.01 MiB | Earlier chat messages link directly to files in this snapshot. Keep it in place while those paths are useful. |
| `cmd-services-2026-11-24/processed/ba423b0e200c…` | 4.99 MiB | The offline reference comparator reads the manifest through `processing-verification.json`. Keep this first-level snapshot until the comparator and its receipt can be migrated together. |
| `cmd-services-2026-11-24/cache-check-api-24` | 0.60 MiB | `Verify-WarmCache.ps1` reads its metadata and original events. Keep the fixture for offline verification. |
| `common-android-full-2026-11-24/{layout-check,mid-preview,late-preview,near-preview}` | 2.58 MiB | These mixed folders contain 23 request/reply pairs. `Prepare-Review.ps1`, review queues, and the replay inventory reference them. Preserve the pairs and update those references before discarding derived preview files. |
| `cmd-services-2026-11-24/notification-post-pilot/processed/c90b659b07fa…` and `common-android-full-2026-11-24/svc-help-pilot/processed/09d6f84f3e18…` | 24 KiB | The pilot reviews link to these exact historical outputs. Keep the raw pilot evidence and update the links if moving the published pages. |
| `common-android-full-2026-11-24/svc-coverage/api36-existing` | 23 KiB | This contains native capture evidence from the existing emulator. The published run uses the later standard capture. Evaluate evidence retention separately from derived output cleanup. |

The scan found 25 requests with no sibling reply. Twenty are in the common Android `command-history` queue and remain useful for resuming. Three are in `late-preview`, one is in `luna-reviewed-selection`, and one is in `layout-smoke`. A queued request can be rebuilt from the saved preview and review evidence. Retain validated request/response pairs together, including pairs inside old preview directories.

## Isolated emulator copies

`common-android-full-2026-11-24/isolated-avds` contains three local AVD copies for API 36.1, 37.0, and 37.1. The 83 files total **12.10 GiB of allocated storage** on Windows. The `.ini` files point to copies within this directory, and the scan found no current project script or receipt that names it. These copies contain emulator user data. Verify that no running emulator or external AVD registration uses any copy, then decide whether to retain its device state. Keep this out of the first-pass generated-output move.

## Active files

Keep the current `cmd` snapshot `c1fa6c0e0669…`, common Android snapshot `0a3093675933…`, and `svc` snapshot `29788a1194d9…`, with their manifests and publication receipts. Keep the per-API metadata, its referenced native captures and normalized documents, the current preview indexes and diff bundles used by the pending queue, and the validated replay pairs. Active raw generation evidence and prior archives were outside the cleanup shortlist.

## First-pass archive completed

Moved the 14 shortlisted directories into `archive/generated-output-2026-11-25`, preserving their relative paths. The archive contains the expected 1,571 files and 21,872,478 bytes. The current `cmd`, common Android, and `svc` manifests still resolve, all 563 published page hashes match, and all 134 saved classifier replay pairs resolve. The isolated AVD copies remain at their original path. [Archived output](../../.raw-adb-help/archive/generated-output-2026-11-25/)

## Batch follow-up archive

November 27, 2026. Moved six reproducible diagnostic outputs into `archive/generated-output-2026-11-27` with their original relative paths. The manifest records 24 files and 998,292 bytes. These were the API-header preview, the telemetry preview, the final AOSP routing plan, the out-of-scope scan output, and two regenerated AOSP verification files. The pre-move reference scan found no inbound references to these exact paths in project files. Every archived entry was checked for file count and size after the move. [Archive manifest](../../.raw-adb-help/archive/generated-output-2026-11-27/archive-manifest.json)

The batch smoke tests reused the retained captures and provider cache. The diagnostic sample staged help for three commands and recorded two commands with no help document. The overlay sample retained its two subtype disagreements as `INDEPENDENT_REVIEW` in staging. The diagnostic run hit the staging cache on repeat. The generation-only plan selected API 19 and did not launch a device. Windows PowerShell 5.1 and PowerShell 7 both staged the diagnostic sample without provider calls. [Batch command and examples](../../README.md#stage-an-end-to-end-batch)
