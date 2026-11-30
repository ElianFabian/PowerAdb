# AVD boot and capture benchmark

On 2026-11-27, the benchmark used the existing API 19, 28, and 36.1 AVDs in read-only mode. Each pass ran the same nine help queries and measured elapsed time through the last saved capture. The test verified each emulator identity, API level, build fingerprint, and help result. It polled boot readiness every three seconds and retained the separate WMShell readiness check.

| Pass | Time to final capture | Snapshot result |
| --- | ---: | --- |
| Cold boot, serial | 107.0 s | Cold boot on all three AVDs |
| Quick Boot requested, serial | 104.0 s | All three fell back to cold boot |
| Quick Boot requested, one AVD ahead | 91.1 s | All three fell back to cold boot |
| Cold boot, one AVD ahead | 93.1 s | Cold boot on all three AVDs |

The direct cold-boot comparison saved **13.9 seconds (13%)** with one AVD ahead. Each help query returned the same normalized text and fingerprint across all four passes. Overlap started the next AVD while collecting the current one, using a distinct ADB serial and separate ports. The result represents one small workload on this host.

The existing API 19 and 36.1 snapshots were rejected because their graphics renderer differed. The API 28 snapshot could not be loaded from the cache device. The Quick Boot timings on these AVDs therefore measure fallback boots. [Android Emulator snapshot compatibility](https://developer.android.com/studio/run/emulator-snapshots)

## Fresh snapshot on an isolated API 28 AVD

The follow-up created a clean temporary AVD using the same API 28 system image and copied hardware configuration. The emulator saved a new Quick Boot snapshot after the initial session. The two timed passes then used that AVD in read-only mode with the same three help queries.

| Pass | Time to final capture |
| --- | ---: |
| Cold boot | 33.5 s |
| Confirmed Quick Boot restore | 4.9 s |

The restored snapshot saved **28.6 seconds (85%)** in this single-AVD comparison. The native log confirms that the snapshot loaded. The fingerprint and all three help hashes matched the cold pass. The result covers one freshly prepared snapshot on API 28. Snapshot preparation, including provisioning the clean AVD, took 82.5 seconds through cleanup. The temporary virtual disks were removed after verification.

The raw logs, captures, and local harness are under `AdbHelp/.raw-adb-help/boot-benchmark-2026-11-27`. To read the saved timing reports from the repository root, run `python -B './AdbHelp/.raw-adb-help/boot-benchmark-2026-11-27/Summarize.py'`.

## Exporter integration

`Export-RawAdbData.ps1 -StartNextAvd` launches one AVD ahead on an alternate port pair. Capture stays serial, and AVD identity and API checks still run before collecting help. The batch script forwards the same optional switch to the exporter during generation.

The integrated pilot collected `input` and `content` on APIs 16, 19, and 28. The serial run took 63.25 seconds through cleanup and the overlapping run took 52.69 seconds. All six captures had identical document hashes, build fingerprints, help switches, and statuses. The run log confirmed port reuse on the third AVD and at most two active emulators. With a test listener bound to the alternate port, the exporter completed the two selected AVDs in series and left the listener bound. All owned emulators released their ports.
