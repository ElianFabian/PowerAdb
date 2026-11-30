# Shared generation cache

Browse `generation/api-<api>/` to find an API. Each emulator image has a directory named for its AVD and build number, with two files.

```text
generation/
└── api-35/
    └── Pixel_8_Pro_API_35--12592187/
        ├── api-35.json
        └── captures.zip
```

Open the JSON to inspect any command for that API and image. The `commands` map uses names such as `input`, `cmd`, and `cmd wifi`. The same format covers `toybox` and `dumpsys`. Recorded probe arguments contain the actual ADB invocation. The readers also accept earlier JSON with the `shell ` prefix. An API can have multiple image directories, including a root-capable image. The metadata keeps results scoped to their original AVD and build fingerprint.

The JSON has the same shape as the exporter’s `metadata/api-<api>.json`. `helpSwitch` is the selected argument, `selectedAttempt` indexes `captures`, and a privileged result has `requiresRoot` and `rootHelp`. The ZIP holds the capture and normalized help files referenced by the JSON. A confirmed result such as a missing service implementation can also be reused. Tests, pilot reports, execution logs, and diagnostic-only files stay in their local work directories.

Capture paths use the command name and the UTC time of the collection. For example, `captures/dumpsys netd_listener/2026-11-27T20-52-03.3700112Z/attempt-0.json`. The attempt number follows probe order. An archived listing capture without a recorded collection timestamp uses `archive` with a numeric suffix when needed. The separate `hash` field verifies the file contents.

Verified source files appear alongside the capture metadata in `implementationSources`. Each record has a `role` and a `url` with a line anchor when available. A dispatcher child can list both the native dispatcher and the service handler. A dispatcher-only entry leaves the handler unmapped. The `externalEvidence` field in a publication describes what informed an actual probe.

After updating [the source registry](../references/AdbCommandSources.json), refresh the shared JSON files offline:

```powershell
.\AdbHelp\scripts\Update-AdbHelpSourceMetadata.ps1 -Root .\AdbHelp\cache\generation -Library
```

For a run or restored profile, pass its generation root and omit `-Library`. The refresh reports direct links and unmapped entries by API and leaves the capture archives and generation hashes intact.

## Restore an image

Use Python 3.9 or later. Run from the repository root. The restore path must be new.

```powershell
$profile = '.\AdbHelp\cache\generation\api-35\Pixel_8_Pro_API_35--12592187'
$root = '.\AdbHelp\.raw-adb-help\restored-api35'
python .\AdbHelp\scripts\Save-AdbHelpCache.py restore --profile $profile --root $root
.\AdbHelp\scripts\Build-AdbHelpPreview.ps1 -SourceRoot $root -OutputDirectory "$root\preview" -DataOnly
```

Offline processing can use restored observations without an emulator. A native cache hit additionally requires the same AVD, build fingerprint, generation rules and generator version. Validated model replays are a separate input to semantic processing.

### Revalidate an older profile offline

```powershell
$results = .\AdbHelp\scripts\Confirm-AdbHelpCache.ps1 -Root $root
$results | Group-Object status | Select-Object Count, Name
$results | Where-Object status -eq 'PENDING' | Select-Object apiLevel, command, reason
```

Revalidation uses the current generator to replay the archived probes by exact argument list. It updates the cache hashes only when the status, selected invocation, normalized help and child evidence still match. Pending rows retain their original observation and include the reason that a cache refresh could not be verified offline. Generate those commands again on the same image when a required capture is missing.

An API-specific rule can use an explicit help probe when a bare call starts work, emits binary data or lacks a complete capture. A dispatcher can still have a separate list query. When an archive contains both a sampled invocation and a completed list capture with the same arguments, revalidation uses the completed capture for the list query.

For a service allowlisted under `silentServiceBareProbeApis`, bulk collection also checks the bare invocation. `REGISTERED_NO_OUTPUT` requires a verified dispatcher listing and two complete, silent, exit-zero captures. A silent help invocation alone remains unresolved.

For rules that declare a logcat help tag and pattern, revalidation replays the archived shell invocation and logcat read. The generator checks the original PID, tag and help pattern again. Some legacy ART captures already contain output filtered by the producer PID inside the archived shell invocation. These rules replay that exact invocation and compare its normalized text. Use `-CommandFilter 'shell hid'` to revalidate a single command in a restored profile.

If a dispatcher returns the same help and the current parser finds different child evidence, run revalidation with `-RefreshChildEvidence` on the restored profile. It regenerates the candidate records while preserving previous review decisions. Use `-RefreshHelpInvocation` when the restored profile includes a verified capture for the new invocation and its normalized help is unchanged. For a readiness retry, revalidation checks that the earlier responses would still trigger a retry before using the archived ready response.

## Classifier replays

`classifier/` contains full classifier requests and validated replies. Processing matches the original command, access level, exact Git hunks and API pairs against its current preview. Paid classification uses matching decisions as context and requests decisions for uncovered diffs. Reviewed labels and deterministic decisions retain precedence. Provider logs, trial results and incomplete or conflicting candidates remain local.

Each folder holds one command and is named for that command and the first and last API in the request, such as `cmd ambient_context API 33-34`. A numeric suffix distinguishes replays with the same label. The complete request ID and exact comparisons are in the JSON. The `derivedFromRequestId` field marks decisions originally made in a multi-command request.

Add a validated request and response from a local run with:

```powershell
.\AdbHelp\scripts\Save-AdbHelpClassifierReplay.ps1 -ReplayDirectory $replayDirectory
```

Shared requests are indented for reading. Use `-FormatRequests` to indent previously saved requests and `-Relabel` to update old hash-named folders in place. Replay validation computes the request ID from compact JSON after reading the file.

## Add a run

Pass the generation root after a run. Export verifies the referenced hashes, excludes skipped and inconclusive cases, and retains failures only when the record also contains verified root help. It updates the corresponding API and image directories and keeps the newest reusable observation for each command and image.

```powershell
$root = '.\AdbHelp\.raw-adb-help\my-run'
python .\AdbHelp\scripts\Save-AdbHelpCache.py export --root $root --library .\AdbHelp\cache\generation
```

For local archiving, `export --archive <file.zip>` and `restore --archive <file.zip>` still support standalone run archives.

Shared-library exports also relabel older capture paths. To update an existing library without collecting help again, run:

```powershell
python .\AdbHelp\scripts\Save-AdbHelpCache.py relabel --library .\AdbHelp\cache\generation
```

The operation verifies each profile, rewrites the paths in its JSON and ZIP together, and preserves the archived file contents and their hashes.
