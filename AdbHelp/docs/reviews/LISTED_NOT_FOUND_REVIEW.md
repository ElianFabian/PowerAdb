# Listed but not found, and explicit route errors

November 12, 2026. `LISTED_NOT_FOUND` now distinguishes an observed binary name in `/system/bin` or `/system/xbin` from the shell's inability to find/invoke it. `EXECUTION_FAILED` remains the existing category for a completed error response without usable help.

## Applied changes

| API | Command | Previous state | Current state | Evidence |
| --- | --- | --- | --- | --- |
| 35 | `shell tcpdump` | `NOT_FOUND` | `LISTED_NOT_FOUND` | Exact name in the native bin inventory; shell says `inaccessible or not found` |
| 19 | `shell route` | `UNRESOLVED` | `EXECUTION_FAILED` | Bare and --help return only `Invalid argument`, despite ADB-client exit 0 |

API 24 route still has valid help. API 35 route remains ordinary `NOT_FOUND`, because its name is not in the observed inventories. No other final state or help document changed.

The new tag records the apparent discrepancy; it does not prove that a directory entry is an executable implementation. Broken links, access constraints, or dependencies can prevent invocation. Retain the actual native diagnostic instead of claiming a cause not demonstrated by the capture.

## Proof, storage, and reuse

The live exporter passes its runtime-verified inventory captures to command assessment. Only a completed native `NOT_FOUND` result for an exact listed root name is promoted to `LISTED_NOT_FOUND`. Inventory capture API/build, directory query, completeness, local errors, and parsed names are checked. A complete capture can contain a usable partial inventory with permission rows; only actually observed valid names qualify. Missing/truncated/foreign inventory evidence leaves ordinary `NOT_FOUND`.

An immutable snapshot is created only when needed for this classification. `listingEvidence` stores its directory, relative capture path, and hash. The snapshot contains the context and native fields required for membership/cache/source verification, not another parsed-name list. Cache reuse revalidates the snapshot and exact name. This follows [METADATA_POLICY.md](../METADATA_POLICY.md); no redundant `isListed` Boolean is added.

Both not-found states save zero-byte documents and count as unavailable. `listedNotFound` is an explicit **subset** counter within `unavailable`, not an additional selected case. Execution failures retain captures without a normalized document.

## Error handling

Anchored `Invalid argument` rows now produce `ARGUMENT_ERROR`. Without help they establish `EXECUTION_FAILED`, even when the ADB client exits 0. With complete help and a separable boundary error, help remains usable with diagnostics and an explicit clean alternative can be tried. Description/example text is not treated as an error row. An argument error does not establish missing implementation or confirmed no-help.

## Validation

[Test-AdbListedNotFound.ps1](../../tests/Test-AdbListedNotFound.ps1) adds 20 native/synthetic checks for exact names, absent/foreign/truncated/wrong-query inventory evidence, partial usable lists, hash tampering, actual help precedence, zero-byte persistence, metrics, and argument errors with/without help. The [native fixture](../../tests/fixtures/listed-not-found-native.json) preserves the saved evidence.

All **277 offline checks pass in PowerShell 5.1 and 7**: 128 generation, 39 discovery, 29 registered/no-output, 56 functioning/no-help, five JSON persistence, and 20 listed/not-found checks.

The [replay record](../../.raw-adb-help/legacy-metadata/listed-not-found-replay-2026-11-12.json) evaluates all 292 saved results under current code. Inventories were matched against native events and verified runtime context before reuse. Exactly the two declared transitions were allowed; all 192 help texts and unaffected invocation results matched. No native queries or emulators were run. Immutable prior captures and before-state metadata remain available locally.

The [lean review JSON](../../.raw-adb-help/legacy-metadata/listed-not-found-review-2026-11-12.json) holds changes, aggregate metrics, and artifact-validation counts. The audit checks 441 query capture references against native logs, plus the new inventory proof's native source. All 270 documents and 719 pending child observations remain valid.

Current totals: **292 cases, 192 help documents, 78 zero-byte documents, 21 unresolved cases, and one execution failure**. The 68 unavailable cases include one `LISTED_NOT_FOUND` result. Historical batch outcomes remain in [FIFTY_COMMAND_PILOT_REVIEW.md](FIFTY_COMMAND_PILOT_REVIEW.md).
