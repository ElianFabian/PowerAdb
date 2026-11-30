# Useful generation metadata

Store a field only when the implementation consumes it or a documented review/processing task needs it. A possible future use without a defined task is insufficient. Keep raw output and detailed execution events in their capture/log files; reference them from metadata rather than copying them into reports.

| Record | Keep | Actual use |
| --- | --- | --- |
| Command result | State, help invocation/acceptance, document path/hash | Classification, reuse, artifact checks, later reference processing |
| Context | API file, AVD/build, generator/rules hashes | Context-sensitive cache invalidation and reproducible observations |
| Evidence | Capture references/hashes, typed diagnostics, normalization steps, applicable policy proof | Verify source, explain classification/removals, and replay without devices |
| External probe evidence | Command, exact API scope, probe purpose, source URL | Mark source-assisted cases in generation summaries and processed manifests without rewriting native capture metadata |
| Listed/not-found proof | Immutable inventory reference/hash and directory, with API/build/native query context in the source | Classify exact observed membership, validate cache reuse, and verify native provenance; save only for dependent results |
| Probe decision | Arguments/context, sample/stop/completeness, reusability, immutable source reference | Avoid repeated bounded discovery while keeping incomplete results distinct |
| Child observation | Name, HELP/LIST origin, independent-help evidence, source location, review/help states | Safe selection, manual review, persistence across API/builds |
| Derived review queue | Pointer to full candidate and concise evidence | Review without duplicating full captures/configuration |
| Offline revalidation | Kind and time | Distinguish reclassification from a fresh device observation |
| Batch report | Selection reference, run IDs, aggregate metrics, validation counts, specific unresolved reasons | Audit scope, retention, lifecycle, failures, and next regression cases |

Do not repeat the command entry's generator hash inside `revalidation`, or add a per-entry `nativeQueriesExecuted: 0` when the replay report already records that fact. Those copies were removed from active API metadata during the fifty-command pilot. Historical reports/snapshots preserve their original contents.

The fifty-command selection references the existing baseline report instead of copying every baseline result. Its final report uses aggregate counts and concise issue identifiers; canonical command records remain in `api-*.json`. Avoid another complete copy of captures, populations, or per-command observations unless a specific reproducibility check actually consumes it.

An explicit null can be meaningful: for example `helpSwitch: null` differs from verified bare help `helpSwitch: ""`, and unknown `hasHelp` differs from false. Do not remove such distinctions just to shorten JSON. Likewise, pending review and unverified help are independent states, not redundant labels.

## What to version

Version the published command pages and the compact reviewed classifications. The pages are the user-facing reference. Reviewed labels preserve decisions already checked against the help or source code. The category lists, classifier prompt, schema, and evidence registry belong with them. A size check of one saved history per command across the current shell, common Android, `cmd`, and `svc` snapshots found 1,014 pages totaling 2.32 MiB.

Preserve compatible, validated model replies together with their requests in `cache/classifier/`, with one command per replay. The `derivedFromRequestId` field identifies decisions originally made in a multi-command request. The validator checks the request ID and response schema, and the processor matches the exact diff hunks and API pairs. Machine decisions and manually reviewed labels have distinct provenance.

Keep verified generation records by API and image in the shared cache, with their per-API metadata visible and the referenced captures and normalized documents in a companion ZIP. Publish selected device data under `device-data/`. Keep discovery caches, exploratory exports, emulator files, run logs, absolute-path preview indexes, and previous published snapshot directories in local or artifact storage. Offline reconstruction uses the verified generation records and any needed classifier replays. [Shared generation cache](../cache/README.md)

Version the published `!bin` and `!xbin` lists under `commands/` so coverage can be measured on a fresh checkout. Retain raw typed listing captures with the local inventory run. [System inventory workflow](../README.md#publish-the-system-command-lists)

## Script and investigation lifecycle

Start one-off scripts, fixtures, and reports under `.raw-adb-help/<investigation>/`. Record the question, inputs, and what will close the investigation in the review notes. When the investigation closes, record its conclusion and preserve any rules, source links, or validated replays that the workflow will use. Temporary files can then expire with the local work directory.

A shared script needs a documented command or a named caller. Promote an investigation script to `scripts/` when it has a repeatable use and a verified invocation. List it below with the workflow it supports. When that use ends, identify its exclusive dependencies and update any run commands or links before retiring it. Preserve the findings needed to explain the resulting rules.

### Current script inventory

| Status | Scripts | Purpose or retirement condition |
| --- | --- | --- |
| Workflow | `Export-RawAdbData.ps1`, `AdbHelp.Generation.psm1` | Collect and verify help, inventories, and generation metadata. |
| Workflow | `Publish-AdbSystemInventory.ps1` | Publish complete typed system inventories as command lists by API range. |
| Workflow | `Invoke-AdbHelpProcessing.ps1`, `Build-AdbHelpPreview.ps1`, `Publish-AdbHelpPilot.ps1`, `AdbHelp.DeterministicDiff.psm1` | Build diffs from verified observations and publish staged reference pages. |
| Workflow | `AdbHelp.Categories.psm1`, `Move-AdbHelpCommandCategories.ps1` | Classify and relocate published command families. |
| Workflow | `Invoke-AdbHelpBatch.ps1`, `Invoke-AdbHelpDeepSeek.ps1`, `Invoke-AdbHelpReview.ps1`, `Invoke-AdbHelpClassifier.ps1`, `Find-AdbAospOptionEvidence.py` | Prepare classification requests, review difficult diffs, and validate model replies. The Python tool supplies source evidence when review is given AOSP scopes. |
| Workflow | `AdbHelp.ClassifierLineIds.psm1`, `AdbHelp.Json.psm1`, `AdbHelp.SharedReplay.psm1`, `Test-AdbClassifierSchema.py` | Validate evidence citations and reuse compatible replies. The schema script also supports Windows PowerShell 5.1. |
| Workflow | `Save-AdbHelpCache.py`, `Confirm-AdbHelpCache.ps1`, `Save-AdbHelpClassifierReplay.ps1` | Share generation profiles, revalidate them offline, and save reusable classifier pairs. |
| Workflow | `AdbHelp.ExternalEvidence.psm1`, `Find-AdbCommandSource.ps1`, `Find-AdbCmdServiceSources.py`, `Update-AdbHelpSourceMetadata.ps1` | Look up and refresh command source references, verify Binder command routes, and extract usage candidates. |
| Workflow | `Find-AdbToyboxSources.py`, `Find-AdbNativeCommandSources.py`, `Find-AdbFrameworkServiceSources.py`, `Find-AdbNativeBinderSources.py` | Verify implementation links in bulk from pinned AOSP source archives and captured observations. |
| Workflow | `Export-AdbDeviceData.ps1`, `Export-AdbIntentSpec.ps1` | Export device data and extract the Intent specification. |
| Reusable diagnostic | `Find-AdbDocumentedChildHelp.ps1` | Finds child help invocations in saved parent help, including help that never changed across APIs. |

### Current reference inventory

| Status | Reference | Consumer and purpose |
| --- | --- | --- |
| Workflow | `AdbCommandSources.json` | Command source lookup, generation, and publication use the verified AOSP file mappings by API. |
| Workflow | `AdbDeviceConfigNamespaces.json` | Device-data export attaches AOSP's declared namespace list for APIs 29–34, where the exporter lacks a native namespace-list query. |
| Workflow | `AdbHelpExternalEvidence.json` | Generation and publication record the sources that informed actual help or functionality probes. |
| Workflow | `AdbHelpReviewEvidence.json` | Preview, classification, and publication reuse verified observations and reviewed diff decisions. |
