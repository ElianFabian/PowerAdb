# ADB help processing design

Updated November 25, 2026. The offline processor consumes verified generation artifacts and publishes shell reference pages. This document also retains phase-two requirements from the [original guide](Export%20and%20processing%20adb%20help%20guide.md).

## Inputs and identity

Consume the current `metadata/api-<api>.json` observations and their referenced captures/documents. Verify schema, state, provenance, and hashes before processing. Raw filename scanning alone cannot distinguish confirmed no-help from unavailable commands, unobserved cases, and failed captures.

Group by full command identity and namespace: `shell content`, `shell cmd content`, emulator-console commands, inventories, and device-state queries are distinct. Preserve case and intrinsic underscores. Inventory files must not accidentally become command help. Manually imported historical text needs explicit provenance; it is not proof of native help on the same API.

Generation now implements `REGISTERED_NO_OUTPUT` for a verified registered service with complete silent exit-zero bare/prepared-help queries. Preserve that state and `noOutputEvidence` separately from functioning/no-help, missing implementation, and unresolved output. Its zero-byte document alone cannot convey the distinction; its final reference presentation needs an explicit reviewed mapping.

Also preserve `LISTED_NOT_FOUND` and its inventory proof separately from ordinary `NOT_FOUND`. Both are unavailable observations; the listed form records an exact observed directory name despite the native not-found/inaccessible response. Do not collapse it into missing implementation or functioning/no-help. Explicit argument errors without help are execution failures, not availability history or discontinuation evidence.

Order major/minor API components numerically as version components. Preserve coverage gaps for supported APIs. The last observed minor release and the next major release can share equivalent help when they are consecutive in the preview's API sequence. API 20 is outside the shell help coverage target. Equivalent help can therefore share a file across API 19 and 21. The manifest lists the APIs that were actually observed. Missing files, skipped runs, unresolved results, and missing implementations must not automatically imply discontinuation.

## Diff classification

Compare successive observed documents per command. Send all of that command's changed comparisons in one request so the classifier can use the full API history. Identical help needs no diff. Keep execution contexts and API endpoints on each comparison. If a history exceeds the configured request size, report the size and keep the history intact for a larger request.

Use these retained categories:

| Class | Meaning | Intended grouping |
| --- | --- | --- |
| `SAME-TYPO_FIX` | Typographical/cosmetic wording corrections without behavior change | May merge |
| `SAME-REORDERING` | Reordering without semantic change | May merge |
| `SAME-BLANK_SPACE` | Whitespace/layout only | May merge |
| `SAME-MISCELLANEOUS` | Other demonstrably cosmetic changes | May merge |
| `DIFFERENT-FEATURE_ADDED` | Added command/option/capability | Split |
| `DIFFERENT-FEATURE_REMOVED` | Removed command/option/capability | Split |
| `DIFFERENT-FEATURE_UPDATED` | Changed syntax, defaults, or behavior | Split |
| `DIFFERENT-MISCELLANEOUS` | Other significant changes | Split |

The earlier response examples use `SIMILAR-SAME-*`, whereas the conceptual categories are `SAME-*`. The processor migration must normalize that legacy prefix explicitly and validate allowed values. Do not silently accept arbitrary labels. A wording change is not cosmetic merely because a model calls it a typo; parameter/default changes can be semantic.

For an accepted cosmetic group, select the **latest observed API's complete help text**, retaining all source APIs and decisions. Semantic changes establish separate groups. Status transitions are structured observations, not empty-text diffs for the model to interpret. Never infer help or command availability from empty file content alone.

Validate model output against the submitted observations: all referenced APIs must exist, groups must be ordered/nonoverlapping, decisions must cover the requested comparisons, and source documents must belong to their groups. Failures or ambiguity remain reviewable; they must not silently become confirmed no-help or broad merged ranges.

The diff bundle includes `reviewObservations`. It groups usage headings that differ from the invoked top-level command and required-operand diagnostics that remain in bare help captures. Each group lists the affected command, API, build, and document hash. Diff comparisons reference the associated groups by ID. Review a recurring pattern once and record verified heading explanations in [AdbHelpReviewEvidence.json](../references/AdbHelpReviewEvidence.json) with its exact build and source. Observations provide context for semantic classification. An explanation of a heading does not determine whether options, operands, or defaults changed.

### Classifier request and response

[Invoke-AdbHelpClassifier.ps1](../scripts/Invoke-AdbHelpClassifier.ps1) prepares API-style JSON requests and validates replies. Pass `-Command 'shell input'` to select the full changed history for an exact command identity. The request contains the [versioned instructions](AdbHelpClassifierPrompt.md), the [response schema](../schemas/AdbHelpClassifierResponse.schema.json), Git hunks, and observations for the affected comparison endpoints. Its ID includes the instructions, schema, diffs, and evidence. The reply must return one decision for every unreviewed diff and cite one to four exact changed lines for each. The validator checks those lines against each submitted diff and uses the request's embedded schema when replaying saved replies. Windows PowerShell 5.1 and PowerShell 7.0–7.3 validate that schema with Python and `jsonschema`. PowerShell 7.4 or later uses `Test-Json`.

Prompt v8 also requires the `subcommandsWithHelp` array, which can be empty. Each entry specifies a child name and the literal arguments to append to the parent, in order. The entry cites its diff, API endpoint, and exact hunk line. The validator checks the cited line and its API side and derives the parent command and access context from the request. The publisher retains validated candidates in the manifest for later review and bounded probes. An entry records documented help evidence. The generation phase still verifies that the invocation returns independent help before publishing a child page. This scan covers submitted hunks, including reviewed comparisons. Unchanged help pages still rely on the existing generation-time discovery. Saved replies continue to use the schema from their original request.

### Saved-corpus workload estimate

On November 25, 2026, an offline audit selected the freshest saved history for each command and access context from the bulk `cmd` preview, common Android preview, `svc` pilot, and older broad processing preview, in that order. It validated 134 archived replies. A replay counted toward coverage when its command, access, hunk text, and comparison endpoints matched the selected history and it carried a final label. Reviewed decisions also counted.

| Metric | Count |
| --- | ---: |
| Saved command/access histories | 535 |
| Histories with diffs | 197 |
| Unique diffs | 753 |
| Histories with unclassified diffs | 89 |
| Unclassified diffs | 302 |
| Characters in unclassified hunks | 165,261 |
| Full-history request estimate, including the prompt and schema | 917,221 bytes |

The request estimate corresponds to roughly 230,000–306,000 input tokens at three to four bytes per token. Per-diff observation details, replies, provider reasoning, and commands whose help has yet to be collected add to that estimate. The largest estimated individual request is about 20 KB. [Offline workload data](../.raw-adb-help/processing-preview/classifier-workload.json)

### November 25 coverage expansion

The read-only API 32 and 33 run added 18 command/API cases across nine command identities. All 18 produced nonempty help. Verification matched 37 saved probes to execution events and checked every published-input document hash. The API 33 retry reused the verified `id` capture and recovered seven commands after an ADB daemon interruption. The final `printf` capture used the guarded Toybox probe after the direct invocation printed the switch as a literal. The completion receipt and the verified raw data support reprocessing from disk. [Native logs and metadata](../.raw-adb-help/coverage-expansion/)

The refreshed broad preview verified 1,518 standard-shell observations and one root help document. It produced 414 changed-help comparisons across 23 API levels. [Verified preview inputs](../.raw-adb-help/coverage-expansion/preview/)

### Saved backlog publication

The consolidated run processed all 89 histories from the saved workload. It used the refreshed histories for the nine commands in the coverage expansion. The 89 saved Luna replies contain 341 decisions, including some transitions with earlier saved classifications. The publisher applied the reviewed overrides and produced 375 pages, including 21 empty no-help files, with zero pending classifications. Reversing the replies reused the same snapshot and verified every page hash.

The manifest also records 90 API-specific child-help candidates for `shell ip` based on the documented `ip <object> help` invocation. The follow-up below verifies them against the corresponding emulator builds. [Published commands and manifest](../.raw-adb-help/coverage-expansion/processed/)

### Rebuild from the shared cache

On 2026-11-30, an isolated copy of the Git index restored 25 emulator profiles and built a verified preview from 13,305 capture references. An offline rebuild of `input`, `cmd` and `toybox` reproduced the same 4,323 per-API pages, including command lists and empty pages. Twelve reviewed decisions resolved the range differences and preserved the split for `cmd locale` at API 36.1, where the help adds three device-locale commands. A repeat run reused the publication cache. The 463 remaining changed comparisons in the sample had no matching decision and stayed split.

Processing the full preview identified 25 nonempty help cases that already had verified captures and lacked a published page. Those pages were added, including `dumpsys dropbox` at APIs 26–28 and the root-only `preopt2cachename` page at API 33. Use the [shared cache restore procedure](../cache/README.md#restore-an-image) and pass all restored roots to the preview builder to repeat this check.

The same audit found 479 published nonempty cases missing from the rebuild. All 479 were recovered into the shared cache after verifying archive references and image profiles. The first 334 match their published text. Of the remaining 145, 125 differ only in the Toybox banner and one differs only in the banner and whitespace. The review covered the other 19 cases and neighboring API transitions in the same 27 families. Both the older and newer Toybox `netstat` implementations enable TCP, UDP, raw, and Unix sockets for a bare invocation. [Older netstat options](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-6.0.1_r1/toys/pending/netstat.c#584) · [Newer netstat options](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-8.0.0_r1/toys/net/netstat.c#337)

The rebuild added 54 reviewed diff identities covering 56 API transitions and recovered 38 previously published empty observations from the original captures. Publication produced 67 files in place of 198 with the same 493 command/API slots and the same help or empty status at every slot. No comparison in this batch remains pending. The 463 pending comparisons from the earlier `input`, `cmd` and `toybox` sample all cross existing published range boundaries.

### IP child help and additional shell coverage

The native follow-up verified every advertised API-specific invocation using explicit help probes. It matched the saved captures to execution events and verified the privileged capture and its denied standard-shell attempt.

| API | Probes | Standard help | Root-only help | Failed to obtain help |
| --- | ---: | ---: | ---: | ---: |
| 16 | 14 | 14 | 0 | 0 |
| 19 | 16 | 15 | 0 | 1 |
| 23 | 16 | 15 | 0 | 1 |
| 24 | 20 | 17 | 0 | 3 |
| 30 | 24 | 23 | 1 | 0 |
| Total | 90 | 84 | 1 | 5 |

On APIs 19 and 23, `ip l2tp help` failed in netlink before emitting help. On API 24, `ip link help`, `ip l2tp help`, and `ip fou help` were denied and the production emulator image rejected ADB root. API 30 `ip link help` succeeded after root was verified. The exporter restored the normal shell after the retry. [IP captures and metadata](../.raw-adb-help/ip-child-coverage/)

The shell follow-up filled 18 previously unobserved command/API pairs on APIs 26–28 for `basename`, `dirname`, `head`, `tail`, `cut`, and `wc`. All 18 returned help. [Shell follow-up logs and requests](../.raw-adb-help/coverage-followup/)

The updated snapshot contains 466 help or confirmed-no-help pages for 116 command identities, including 82 `ip` child pages. Replaying the same replies in reverse order reused the snapshot and validated its page hashes. The manifest reports zero pending diff classifications. [Updated published commands](../.raw-adb-help/ip-child-coverage/processed/21876a7718544c93693d9281344a78a6dec12b64418f0642eefa51f3064d5ec9/commands/)

The external-evidence registry records 75 known source-assisted command/API cases. The updated broad snapshot matches one, `route` on API 22. The bulk `cmd` snapshot matches 74 source-assisted help captures. This metric reflects registered probe evidence. Semantic review of the diffs below does not set the probe flag. [Evidence and command examples](../README.md#look-up-aosp-examples-during-debugging)

| Diff | Reviewed outcome |
| --- | --- |
| `ip tunnel` 23 to 24 | Both revisions use the same numeric TOS parser. The later revision adds the inheritance suffix form and the help adds VTI mode. `DIFFERENT-FEATURE_ADDED`. [Android 6 tunnel parser](https://android.googlesource.com/platform/external/iproute2/+/refs/heads/marshmallow-release/ip/iptunnel.c), [Android 7 tunnel parser](https://android.googlesource.com/platform/external/iproute2/+/refs/heads/nougat-release/ip/iptunnel.c) |
| `cut` 33 to 35 | Both AOSP implementations align byte selection to UTF-8 boundaries with `-n`. `SAME-MISCELLANEOUS`. [Android 13 source](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-13.0.0_r28/toys/posix/cut.c), [Android 15 source](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-15.0.0_r1/toys/posix/cut.c) |
| `tail` 23 to 24 and 32 to 33 | The older `-f` TODO becomes implemented. The later transition adds `-F` and `-s` for following by name and retry timing. Both transitions are `DIFFERENT-FEATURE_ADDED`. [Android 6 source](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-6.0.1_r1/toys/posix/tail.c), [Android 7 source](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-7.0.0_r1/toys/posix/tail.c), [Toybox release notes](https://android.googlesource.com/platform/external/toybox/+/a617454a04a95c12bf78e682d33cab2195f9fc23/www/news.html) |

When review confirms a reusable rule, update the prompt and bump its version before preparing another batch. Place evidence specific to an individual command or comparison in the evidence registry so it travels with that input. The prompt names special dispatchers only to explain how their command inventories affect classification. Keep review decisions separate from recommendations returned by the model.

### Shell coverage on APIs 25, 29, and 34

The read-only run filled gaps for `basename`, `dirname`, `head`, `tail`, `cut`, `wc`, `sort`, `uniq`, and `id` on all three APIs. `tty` and `xxd` were selected from the binary inventory and captured for the first time on APIs 29 and 34. The audit matched all 62 saved invocations to native log events and verified all 31 generation cache entries.

| API | New help captures | Inventoried names with a saved shell observation before | After |
| --- | ---: | ---: | ---: |
| 25 | 9 | 26 / 328 | 35 / 328 |
| 29 | 11 | 18 / 404 | 29 / 404 |
| 34 | 11 | 49 / 431 | 60 / 431 |

The API 29 to 30 `id -G` diff changes which group IDs are printed when the returned group list omits the selected primary group. The Android 11 implementation prints that group explicitly before traversing the list. The reviewed label is `DIFFERENT-FEATURE_UPDATED`. [Android 10 source](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-10.0.0_r1/toys/posix/id.c), [Android 11 source](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-11.0.0_r1/toys/posix/id.c)

The `xxd` comparison adds little-endian output and documents changes to plain and C include output. Android 14 honors an explicit `-c 0` in plain mode. [Android 10 source](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-10.0.0_r1/toys/other/xxd.c), [Android 14 source](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-14.0.0_r1/toys/other/xxd.c)

The new snapshot has 459 pages for 118 command identities, spanning 961 observed command/API pairs. Filling gaps let equivalent pages merge into longer verified ranges, reducing the page count by seven. All diffs are classified, and reversing the reply order reused the verified snapshot. [Published commands](../.raw-adb-help/coverage-api25-29-34/processed/e9ee78923a0dd4895b285fac58f62a3f360e1967dd5b444372d85c9d278be2dd/commands/)

### Consolidated reference

On November 25, 2026, the verified snapshots were consolidated into the repository's [command reference](../commands/). The consolidated shell tree contains 1,039 files for 290 command identities, covering 2,531 command/API/access combinations with a page. Standard shell and root help retain separate paths.

| Source | Nonempty help | Empty no-help pages | Total |
| --- | ---: | ---: | ---: |
| [Android commands](reviews/COMMON_ANDROID_FULL_REVIEW.md) | 159 | 2 | 161 |
| [`cmd` and its services](reviews/CMD_SERVICE_RUN_REVIEW.md) | 370 | 0 | 370 |
| [`svc` and its children](reviews/COMMON_ANDROID_FULL_REVIEW.md) | 24 | 0 | 24 |
| [Broader shell coverage](#shell-coverage-on-apis-25-29-and-34) | 438 | 21 | 459 |
| [`dumpsys` services on API 35](reviews/DUMPSYS_SERVICE_HELP_REVIEW.md) | 13 | 12 | 25 |
| **Total** | **1,004** | **35** | **1,039** |

The dedicated `cmd` and `svc` snapshots supply their parent pages. The common Android snapshot supplies the multi-API `dumpsys` parent. The service pilot adds its API 35 children. All three overlapping parent histories agreed on the document hashes for their shared observations, and the selection preserved every command/API/access combination with a page from those five inputs.

Before copying, the consolidation verified each snapshot receipt and every page hash. It checked every destination hash after copying and verified the 34 existing files under `emu/`, `specs/`, and `adb.txt`. The five source manifests contain zero pending diff decisions. Coverage gaps remain in the broader shell inventory and in `dumpsys` service help beyond API 35. The 254 inconclusive and two failed API 35 service queries are recorded in the pilot metadata.

### Child help documented by the parent

[Find-AdbDocumentedChildHelp.ps1](../scripts/Find-AdbDocumentedChildHelp.ps1) scans the original help referenced by verified publication manifests, including documents shared across API levels. It reports a named child only when it can extract the help invocation from the parent. It recognizes an inline `--help` option, the configured `svc help CHILD` convention, quoted help invocations for the same parent, and a usage synopsis that combines a defined list of child names with a documented trailing `help` action.

The initial scan found 273 child/API/access cases. The 63 cases without captures at that point comprised 48 `ip` object queries across APIs 35 and 37.1, 12 `ip xfrm` queries across APIs 16, 19, 23, and 24, and three `wm shell` queries across APIs 36, 37.0, and 37.1. [Current review queue](../.raw-adb-help/documented-child-help-review.json)

A native pilot verified `ip xfrm state help`, `ip xfrm policy help`, and `ip xfrm monitor help` on API 30. All three pages were added under the `ip xfrm` child directory and the verified API 30 probes are in the generation rules. [API 30 pages](../commands/other/ip/subcommands/xfrm/subcommands/) · [Processed API 30 pilot manifest](../.raw-adb-help/documented-child-help-pilot/processed/412441054706f375f46cf97cb9e77bc051c33de1cab150fb29a3ad20c1f8600e/manifest.json)

The manual API 36.1 check returned WMShell help after opening the emulator. On a subsequent cold boot, the same capture invocation returned silence during four attempts and produced WMShell help 18 seconds after boot completion. Another cold run returned the unrelated `cmd statusbar` help before WMShell was ready. The API 36.1 rule now requires the opening WMShell heading and retries complete exit-zero responses without that help up to eight times at three-second intervals. Each attempt is retained for audit. [Readiness captures](../.raw-adb-help/documented-child-help-pilot/wm-readiness.json)

The final cold-boot verification recorded four silent replies, one `cmd statusbar` reply, and one WMShell reply. The exporter selected the sixth reply and published its verified page. The scan after the WMShell pilot covered 1,102 distinct command and document-hash pairs. At that point, 204 of the 273 child/API/access cases had valid captured help, six had a failed capture, and 63 lacked a capture in the supplied manifests. [Published WMShell help](../commands/android/common/wm/subcommands/shell/wm%20shell%2036.1.txt) · [Final native log](../.raw-adb-help/documented-child-help-pilot/.raw-adb-help/runs/20261125T135933811Z-2cbbe7fa/events.jsonl)

### IP object help on APIs 35 and 37.1

The native run tested all 24 documented `ip OBJECT help` invocations on each API. In both builds, 23 returned valid help and `ip link help` returned a permission diagnostic from the standard shell. The audit matched all 48 saved probes to native events and checked each nonempty help document against its capture and stored hash. [Initial run summary](../.raw-adb-help/ip-child-api35-37_1/.raw-adb-help/runs/20261125T140331972Z-c06c79f7/summary.json) · [Capture audit](../.raw-adb-help/ip-child-api35-37_1/capture-review.json)

Both images rejected the targeted `adb root` retry as production builds. The normal-shell failure remains in the metadata for each API, and the exporter verified shell UID 2000 before closing the emulators. [Root retry log](../.raw-adb-help/ip-child-api35-37_1/.raw-adb-help/runs/20261125T140524925Z-dc813388/events.jsonl)

Processing the combined `ip` child history reused all 15 compatible saved classifier replies and left zero pending classifications. It required no new model requests. The 46 verified pages were added under `commands/other/ip/subcommands/`, keeping separate files for the two observed APIs. The shell reference now contains 1,089 pages. [Combined history manifest](../.raw-adb-help/ip-child-api35-37_1/history-processed/ee753a1ccba312bc208fa0c809e3f3fca6c64ff3d9a809d59cea1ab824548f7e/manifest.json)

The new `ip xfrm` pages advertise `state`, `policy`, and `monitor` help on both APIs, adding six candidates to the queue. The updated queue has 250 cases with valid captured help, eight failed captures, and 21 unobserved cases. Those 21 comprise 18 `ip xfrm` queries and three `wm shell` queries. [Updated review queue](../.raw-adb-help/documented-child-help-review.json)

### Completion of the documented child-help queue

All 21 follow-up queries produced valid help. `ip xfrm state`, `policy`, and `monitor` returned help on APIs 16, 19, 23, 24, 35, and 37.1. `wm shell help` returned the required WMShell heading on APIs 36, 37.0, and 37.1. The initial API 36 invocation timed out during startup. An attached run succeeded after 25 seconds of settling time following boot completion, with a 15-second capture timeout. The initial failure and successful retry remain in their respective logs. [Capture audit](../.raw-adb-help/documented-child-followup-modern/capture-review.json) · [API 36 retry](../.raw-adb-help/documented-child-followup-modern/.raw-adb-help/runs/20261125T141501597Z-fa4734e1/events.jsonl)

The publisher added 21 pages after verifying their captured text and destination hashes, bringing the shell reference to 1,110 pages. The full histories contained 11 changed comparisons across four command identities. A request was prepared for each identity with all of its changed comparisons. [Published batch manifest](../.raw-adb-help/documented-child-followup-modern/processed/24733d5b69e723bfd00d198dad4c542c81a31314131c608127807db43bb996a7/manifest.json) · [Classifier requests](../.raw-adb-help/documented-child-followup-modern/command-history/)

Offline review classified seven comparisons as `DIFFERENT-FEATURE_ADDED`, three as `DIFFERENT-FEATURE_UPDATED`, and one as `SAME-TYPO_FIX`. For `ip xfrm policy`, the older source prints the short count synopsis while its accompanying manual documents the full policy-count invocation. The newer help fixes that synopsis and adds the threshold-setting operation. [Older usage source](https://android.googlesource.com/platform/external/iproute2/+/5430991c1e5b6e39efef8d050fe6d206904f63a0/ip/xfrm_policy.c) · [Older manual](https://android.googlesource.com/platform/external/iproute2/+/5430991c1e5b6e39efef8d050fe6d206904f63a0/man/man8/ip-xfrm.8)

The reviewed decisions close all 11 comparisons. The sole equivalent transition, the `ip xfrm monitor` placeholder wording from API 16 to 19, still spans an observation gap. The publisher kept the existing API coverage and verified all 25 pages in the four full histories against the reference library. A second run reused the same snapshot. [Reviewed classifications](../references/AdbHelpReviewEvidence.json) · [Reviewed history manifest](../.raw-adb-help/documented-child-followup-modern/history-processed/cff3e2c138f3a5b32fedd008ac181a48a00f7e590dd9e8462dc922c9a9f61cb5/manifest.json)

The refreshed scan found 279 documented child/API/access cases across 1,113 distinct command and document-hash pairs. It recorded 271 valid help results and the eight earlier failed captures. Every case in this queue now has a capture. [Current review queue](../.raw-adb-help/documented-child-help-review.json)

Record accepted decisions under `reviewedClassifications` in [AdbHelpReviewEvidence.json](../references/AdbHelpReviewEvidence.json) using the exact diff ID. Full-history requests keep reviewed diffs as context and the validator expects classifications only for unreviewed diffs. A request can still scan reviewed hunks for child-help evidence. The diff ID scopes reviewed decisions to the same command, access context, and pair of help document hashes. The legacy `-DiffId` mode remains available for targeted replays.

To replay the 30-case trial from the repository root, prepare the request, send the resulting JSON to the model, and save its JSON reply as `response.json` beside the request.

```powershell
$preview = 'AdbHelp/.raw-adb-help/processing-preview'
$trial = "$preview/luna-replay"
$ids = (Get-Content -LiteralPath "$preview/luna-expanded-trial/input.json" -Raw | ConvertFrom-Json).diffId
& ./AdbHelp/scripts/Invoke-AdbHelpClassifier.ps1 -DiffBundle "$preview/diffs.json" -DiffId $ids -RequestPath "$trial/request.json"
# After saving the model reply
& ./AdbHelp/scripts/Invoke-AdbHelpClassifier.ps1 -RequestPath "$trial/request.json" -ResponsePath "$trial/response.json"
```

## Persistent processing cache

Retain a separate Git-tracked `metadata/processing-cache.json`; do not mutate generation observations to store model opinions. Check the cache **before** building diffs or making model requests. Store classifications, covered observations, selected source, and resulting groups for resumption and repeatable output.

The original `lastProcessedRawHash` example is insufficient for the current state contract. A reusable entry also needs the full command identity, observed APIs/states, input hashes, relevant processing/normalization versions, provider/model, and prompt/schema version. Changes to those inputs invalidate affected decisions. Persist accepted decisions; temperature zero is not a substitute for caching. Support explicit refresh and bounded retries/timeouts without hiding failures.

The exact migrated schema is still to be implemented and fixture-tested. The prototype's cache shape and old examples are not a compatibility promise.

## Output conventions to preserve and finalize

The reference destination remains `commands/`, grouped by shell command family and observed API coverage. The preview writes `commands/android/index.md` and `commands/other/index.md` below its output directory. Each contains links to verified help and labels for observations without help. [AndroidCommands.json](../config/AndroidCommands.json) lists top-level names such as `cmd`. The first command name after `shell` determines the category for the entire family. All `cmd` and `svc` children go in `android`, and all `toybox` applets go in `other`. Activity Manager operations such as `start-activity` stay under their parent command. ADB transports such as `exec-out` are outside the shell catalogs.

The `emu` namespace has its own `commands/emulator/index.md` catalog for emulator console commands. The current preview inputs contain shell captures, so the emulator catalog records that no verified console help has been collected in this preview.

Published Android families in [CommonAndroidCommands.json](../config/CommonAndroidCommands.json) go in `commands/android/common/`. The remaining families in [AndroidCommands.json](../config/AndroidCommands.json) go in `commands/android/specialized/`. The common list must be a subset of the Android list. Every child inherits the placement of its top-level shell command. The preview lists common families first and exports `commands/android/SpecializedAndroidCommands.json`, including specialized families for which the preview has no captures.

Processed help files live in the directory for their command. The catalog uses names without the shared `shell` prefix. A parent has a `subcommands/` directory with one folder named for each child. For example, `shell cmd package` is stored under `commands/android/common/cmd/subcommands/package/`, in files named `cmd package <api-range>.txt`. Deeper levels use the same layout. Privileged help is stored in `root/` inside the command's own directory. Binder instance paths use `~2F~` for slashes in filenames and directory names. Manifest identities, command filters, and raw capture references use their original form. Archived publication snapshots retain the layout of their run.

The `cmd` folder includes `!cmd <api-range>.txt` files containing the service inventory from `adb shell cmd -l`. Processing verifies the capture hash and preserves the reported order, normalizing only line endings. It combines adjacent observed APIs when their complete listings match. If verified captures disagree within an API, the publisher reports the conflict and omits that API from the list files. The manifest records the inventories under `commandLists`, separate from help pages and semantic comparisons.

The root command catalog contains `!bin <api-range>.txt` and `!xbin <api-range>.txt`. The system inventory publisher reads the typed captures from an inventory run and writes complete command lists in capture order. It excludes directories and groups identical adjacent listings. These files provide the versioned input for coverage audits. [System inventory workflow](../README.md#publish-the-system-command-lists)

The common list includes all 17 Android shell families with help in commit `2afb702439ae70a8bf77b3eeed444d74bde57bef`. Historical `exec-out` and `logcat` entries are represented by their corresponding shell families. General utilities such as `sleep`, `ip`, and `pidof` go in `other`, and emulator console commands stay in their own catalog. Preserve spaces between command words and versions and retain actual underscores. Final nesting and filenames must be reconciled with existing consumers before publishing regenerated references.

The saved preview contains native shell captures for 17 of the 25 common families. The remaining eight are `bugreport`, `device_config`, `getevent`, `log`, `monkey`, `run-as`, `setprop`, and `uiautomator`. The host-side `adb reboot` entry point is outside shell help collection. The separately discovered `/system/bin/reboot` stays in the specialized inventory and outside the common capture plan. [ADB manual](https://android.googlesource.com/platform/packages/modules/adb/+/ef5ecc5ae3b084748ee82fa322a23239e864cba8/docs/user/adb.1.md)

The [inventory review](reviews/ANDROID_COMMAND_INVENTORY_REVIEW.md) records the classifications and directory coverage from the live `/system/bin` and `/system/xbin` captures.

Use `Export-RawAdbData.ps1 -InventoryOnly -ApiLevels @() -Execute` to refresh both system inventories across the configured API range. Inventory mode starts AVDs read-only and saves each typed listing with the AVD name, API level, build fingerprint, and directory state. It checks paths for directory entries and collects the other names for classification. Use a separate `-Root` to retain a batch independently of the help collection. Add confirmed Android families to [AndroidCommands.json](../config/AndroidCommands.json). The other observed families are the difference between the inventory and that list.

The original conventions are retained as presentation requirements for that migration:

| Convention | Intended meaning | Restriction |
| --- | --- | --- |
| No suffix | Valid help | Include diagnostic/provenance state in structured output |
| `!` suffix | Functioning command with confirmed no built-in help | Never derive from empty text, rejection alone, or failure |
| `~` suffix | Missing implementation | Keep distinct from `NOT_FOUND` and `EXECUTION_FAILED`; the older conflation is obsolete |
| `$` suffix | Discontinued command | Requires reviewed availability history, not an unobserved API gap |
| `!` prefix | Subcommand/service inventory | Independent of the no-help suffix; not itself a help page |

The earlier design proposed a human-readable no-help header in final references. If retained, add it only during presentation; generation's confirmed empty documents must remain zero bytes. A final convention for `NOT_FOUND`, failures, and gaps is still needed. Do not manufacture a `$`/`~` result to fill that missing design decision.

The standalone Intent exporter extracts the delimited spec from verified `shell am` help and groups identical sections across observed API ranges. Raw device data has a separate exporter and stays outside help processing. The checked-in `emu` catalog and `adb.txt` are static reference files. [Export commands](../README.md#export-the-intent-specification)

## Prototype gaps and acceptance work

[Invoke-AdbHelpProcessing.ps1](../scripts/Invoke-AdbHelpProcessing.ps1) is the offline processing entry point. It can rebuild the preview from generation roots or reuse an existing preview, then apply validated replay files and write a snapshot. Generation runs separately through [Export-RawAdbData.ps1](../scripts/Export-RawAdbData.ps1).

With the same verified input and validated replies, publication uses the same cache key regardless of replay order. A reviewed classification takes precedence. If replies disagree on a diff, the manifest records `REPLAY_CONFLICT` with the competing decisions and keeps the help pages separate until review. This reproducibility applies to saved replies. Independent model calls can still disagree.

After editing the Android command list, run [Move-AdbHelpCommandCategories.ps1](../scripts/Move-AdbHelpCommandCategories.ps1) against a published `commands` directory. It previews changes by default. With `-Execute`, it moves each affected family with its nested help and updates the manifest and receipt. The processor verifies the category layout separately from the content cache key, so the moved snapshot can still be a cache hit. See the [copy-paste workflow](../README.md#move-processed-command-families).

[Publish-AdbHelpPilot.ps1](../scripts/Publish-AdbHelpPilot.ps1) replays validated Luna decisions against a verified local preview. It writes reference files and a manifest into a content-addressed pilot directory. The pilot verified grouping, coverage gaps, empty files, access isolation, and cache recovery for four command identities. The final replay produced 24 files with zero pending decisions after an AOSP-backed review of one changed default. The full processor migration and publication are still pending. [Pilot review and reproduction commands](reviews/PROCESSING_PILOT_REVIEW.md)

[Build-AdbHelpPreview.ps1](../scripts/Build-AdbHelpPreview.ps1) builds a review preview from explicit generation roots. It validates referenced files and hashes, retains source metadata paths, and combines matching duplicate observations. It keeps UID 0 help in its own execution context. Its outputs are an observation index, Git diff hunks, and a Markdown preview of `input`, `realpath`, and `cmd wifi`. Diff measurements exclude Git file headers. Identical neighboring help hashes need no comparison payload, and transitions involving absent help remain represented in the index.

The November 24 preview used the baseline, seven API pilots, the inventory-directed sample, the child-help pilot, and the root-help pilot. It verified 1,500 standard-shell cases, 835 standard-shell help documents, and one privileged help document across 23 API levels. The 396 diff payloads contain 442,930 characters. [Generated preview](../.raw-adb-help/processing-preview/preview.md)

The expanded Luna trial sampled 30 commands across 16 observed API levels. The response passed schema and coverage validation. Luna recognized the missing-operand diagnostics for `cmp` and `comm` as capture context. It requested no reviews, but manual spot checks found category disagreements, including a possible false split for `sha512sum` where the shared checksum help was rewritten. Keep the observation queue and manual spot checks in the review workflow independently of model review flags. [Trial review](../.raw-adb-help/processing-preview/luna-expanded-trial/review.md)

The API-style replay with prompt version 1 validated all 30 decisions. It classified the checksum help change as cosmetic with the reviewed comparison evidence. It still requested review for an unchanged usage heading and classified one mix of wording and layout changes as a wording correction. Those cases prompted version 2. The revised request includes the verified same-build heading evidence when available. [Version 1 request and response](../.raw-adb-help/processing-preview/luna-contract-trial/)

The version 2 regression reran six reviewed comparisons. The validator rejected the initial reply because it contained a truncated diff ID. The retry copied the IDs from the request and passed validation. The six labels matched the review, including cosmetic labels for the unchanged heading and mixed layout edits. The regression used a targeted sample and does not measure corpus-wide accuracy. [Version 2 request and responses](../.raw-adb-help/processing-preview/luna-contract-regression/)

The common Android trial added 44 comparisons across 22 command identities and 19 observed API levels. All seven completed replies passed schema validation. Four of 18 manual spot checks differed on the subtype of an additive change. Version 3 clarifies optional extensions and requires verifiable hunk citations. The targeted replay matched all nine evidence cases and three of the four earlier disagreements. Review accepted `DIFFERENT-FEATURE_ADDED` for the API 24 to 35 AppOps diff because the previous package-based forms remain documented alongside the new capabilities. The report also captures the gap in the current input corpus: 17 of the 26 common top-level families have shell captures. [Common Android trial review](../.raw-adb-help/processing-preview/luna-common-android-trial/review.md)

The final eight held-out comparisons passed validation and matched the manually reviewed labels. One explanation mistook rewritten `compile` usage for removal. Version 4 now requires checking the full diff for a replacement before claiming removal. Both targeted replays passed validation, and the package replay cited the old and new forms. Across the trials, all 65 existing common Android diffs have been exercised. [Held-out trial review](../.raw-adb-help/processing-preview/luna-common-held-out/review.md)

### Source review of the trial observations

Review saved captures and public source before requesting a device test. Put the evidence and the disposition in the review document. When device evidence is needed, provide the full PowerShell sequence to launch the required AVD, select its serial, verify the API, run the probes, and stop the emulator. Specify the output needed to resolve the observation.

| Observation | Evidence and disposition |
| --- | --- |
| `cmp` and `comm` on APIs 23 and 25 | All four captures came from bare invocations. Dropping the final missing-operand line and trailing whitespace for comparison gives exactly the API 26 explicit-help text for each command. Toybox's argument parser emits this diagnostic when the invocation supplies fewer operands than required. Treat the trailer as capture context. [AOSP argument parser](https://android.googlesource.com/platform/external/toybox/+/40d21c59f76a9388b0ebb5c4c706732c2d034a67/lib/args.c) |
| `sha?sum` and `???sum` | All 26 `sha?sum` observations match the same-build `sha1sum` document byte for byte. All 22 `???sum` observations match the same-build `md5sum` document. The capturable Toybox versions for APIs 32 and 34 identify themselves as 0.8.4-android and 0.8.9-android. The matching upstream releases show the help moving from a SHA-only entry to a shared MD5/SHA entry in `md5sum.c`. AOSP also records both alias designs. Both releases select SHA-512 when invoked as `sha512sum`. Classify the API 32 to 34 **help diff** as `SAME-MISCELLANEOUS`. The options and advertised output width stay the same. [Older AOSP source](https://android.googlesource.com/platform/external/toybox/+/40d21c59f76a9388b0ebb5c4c706732c2d034a67/toys/lsb/md5sum.c), [newer AOSP command table](https://android.googlesource.com/platform/external/toybox/+/d2b38680e8b41146a081a7c46668791698202a4c/android/mac/generated/newtoys.h), [Toybox 0.8.4](https://raw.githubusercontent.com/landley/toybox/0.8.4/toys/lsb/md5sum.c), [Toybox 0.8.9](https://raw.githubusercontent.com/landley/toybox/0.8.9/toys/lsb/md5sum.c) |
| `egrep` and `fgrep` with the `grep` heading | AOSP registers both names under `grep`. The two API 34 captures contain identical help. Of the ten flagged captures, two have a same-build `grep` reference and both match. The other eight lack a canonical comparison in this corpus. Shared help explains the heading. The implementation still selects extended expressions for `egrep` and fixed strings for `fgrep`. [AOSP command table](https://android.googlesource.com/platform/external/toybox/+/refs/tags/android-13.0.0_r28/android/device/generated/newtoys.h), [grep implementation](https://android.xilinx.googlesource.com/platform/external/toybox/+/7de604ceb81db362d459951cca31dad914853089/toys/posix/grep.c) |
| `egrep` and `fgrep`, API 28 to 30 | The API 30 captures match the same-build `grep` help byte for byte. The new help documents `-M` and `-S` filename filters and drops the older `-P` form. The reviewed label for both diffs is `DIFFERENT-FEATURE_UPDATED`. [Android 9 utilities](https://android.googlesource.com/platform/system/core/%2Bshow/android-9.0.0_r42/shell_and_utilities/README.md), [AOSP transition to Toybox grep](https://android.googlesource.com/platform/system/core/+/63b07755c764f3b09de3cbe034249beb7321f253) |
| Six checksum commands, API 32 to 34 | A new replay treated the shared heading as a substantive change. The captured options, operands, and digest width are the same for each invoked command. The six reviewed labels are `SAME-MISCELLANEOUS`. Prompt v10 makes shared placeholders explicit. [Toybox 0.8.4](https://raw.githubusercontent.com/landley/toybox/0.8.4/toys/lsb/md5sum.c), [Toybox 0.8.9](https://raw.githubusercontent.com/landley/toybox/0.8.9/toys/lsb/md5sum.c) |
| `cat` API 23 to 30 and `df` API 30 to 35 | Exact replay comparisons disagreed. The `cat` diff adjusts equivalent wording, punctuation, and capitalization and is `SAME-TYPO_FIX`. The older `df` help already documents `-a` in the option list and the 512-byte block size for `-P` in the prose. The combined wording and layout changes are `SAME-MISCELLANEOUS`. |
| `whoami` with the `logname` heading | On both APIs 24 and 35, the captured `whoami` help matches the same-build `logname` help byte for byte. The Android 7 command table and Toybox source register `whoami` under `logname`. Treat this as shared help. [Android 7 command table diff](https://android.googlesource.com/platform/external/toybox/+/android-7.0.0_r17%5E2..android-7.0.0_r17/), [AOSP implementation](https://android.googlesource.com/platform/external/toybox/+/dc973f12b2fe4086165b8df1552f7dcb3929e8d1/toys/posix/id.c) |
| `nc` with the `netcat` heading on API 35 | The captured `nc --help` prints the `netcat` heading and AOSP registers `nc` under `netcat`. The corpus has no same-build `netcat` help capture for this comparison. Treat the heading as explained by the alias declaration. [AOSP implementation](https://android.googlesource.com/platform/external/toybox/+/40d21c59f76a9388b0ebb5c4c706732c2d034a67/toys/net/netcat.c) |

This review classifies the observed help changes. It does not certify runtime equivalence or map the emulator fingerprints to exact public source commits. The preview's build-specific evidence registry remains independent of this source review.

Run [Invoke-AdbHelpProcessing.ps1](../scripts/Invoke-AdbHelpProcessing.ps1) with verified captures or an existing preview. When validating a processing change, exercise identical text, each relevant change class, empty and unavailable states, minor API levels, inventory separation, and names shared across command families. Compare staged ranges and source observations before publication.

No provider or model is mandatory. The optional [DeepSeek workflow](../README.md#process-saved-help-with-deepseek) adapts the same full-history request to numbered citations and resolves them locally before replay validation. The snapshot writer retains the existing priority for reviewed decisions and reports replay conflicts.
