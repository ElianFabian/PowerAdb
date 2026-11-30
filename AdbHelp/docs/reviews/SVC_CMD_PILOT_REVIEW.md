# Full svc and sampled cmd review

Historical native-run report. The two silent API 24 services were subsequently reclassified offline as `REGISTERED_NO_OUTPUT`. [REGISTERED_NO_OUTPUT_REVIEW.md](REGISTERED_NO_OUTPUT_REVIEW.md) records the current category, cumulative metrics, and verification. Original pilot outcomes below remain unchanged.

November 12, 2026. The authorized follow-up covered every currently detected eligible `svc` child on APIs 19, 24, and 35, plus six previously unverified `cmd` children on each of APIs 24/35. Traversal remained one child level deep. Generation used the existing special-family rules without classifier/code changes or AI calls.

## Selected child outcomes

| Family/API | Selected children | Nonempty help | Zero-byte documents | Unresolved |
| --- | ---: | ---: | ---: | ---: |
| svc / 19 | 4 | 4 | 0 | 0 |
| svc / 24 | 5 | 5 | 0 | 0 |
| svc / 35 | 4 | 4 | 0 | 0 |
| cmd / 24 | 6 | 0 | 4 | 2 |
| cmd / 35 | 6 | 3 | 3 | 0 |
| **Total children** | **25** | **16** | **7** | **2** |

All **13/13 svc child cases have complete saved help**. Six were previously covered and reused intact cached decisions; seven are new. The exact names from each parent's current help are:

- API 19: `data`, `power`, `usb`, `wifi`.
- API 24: `data`, `nfc`, `power`, `usb`, `wifi`.
- API 35: `nfc`, `power`, `system-server`, `usb`.

`help` is the parent's help mechanism, not an extra operational child. Do not impose children from other historical builds. All current named eligible `svc` observations were matched against these selections and their saved complete help.

## Reproducible cmd sample

The [selection manifest](../../.raw-adb-help/legacy-metadata/svc-cmd-selection-2026-11-12.json) stores the seed, full eligible populations/scores, population hashes, selected names, and pre-run baseline. Eligible candidates were current, named, not rejected, independently help-eligible, and previously `UNVERIFIED`. The populations had 112 names on API 24 and 235 on API 35.

Seed: `PowerAdb-svc-cmd-2026-11-12-1`. Sort candidates by SHA-256 of `seed|api|name`, then take the first six per API. The sample was not changed after seeing outcomes. Selection and population hashes were verified.

| API | Child | Outcome |
| --- | --- | --- |
| 24 | consumer_ir | `MISSING_IMPLEMENTATION`; zero-byte document |
| 24 | media.extractor | `UNRESOLVED`; bare and `help` return no text |
| 24 | location | `MISSING_IMPLEMENTATION`; zero-byte document |
| 24 | batteryproperties | `UNRESOLVED`; bare and `help` return no text |
| 24 | power | `MISSING_IMPLEMENTATION`; zero-byte document |
| 24 | media_projection | `MISSING_IMPLEMENTATION`; zero-byte document |
| 35 | texttospeech | `MISSING_IMPLEMENTATION`; zero-byte document |
| 35 | contextual_search | Complete help from bare invocation |
| 35 | testharness | Complete help from bare invocation |
| 35 | system_config | `MISSING_IMPLEMENTATION`; zero-byte document |
| 35 | accessibility | Complete help from bare invocation |
| 35 | adservices_manager | `MISSING_IMPLEMENTATION`; zero-byte document |

The seven missing-implementation responses explicitly say `No shell command implementation.` The two silent cases completed without text, including the configured help alternative, but do not establish functioning commands without help. They retain captures without normalized documents. Do not silently replace them with confirmed empty help.

## Manual findings

- **API 35 NFC fallback:** bare `svc nfc` returned `Got a null NfcAdapter, is the system running?`. The configured `svc help nfc` then produced complete help. The first response remains visible as unknown native output; no broad rule discarded the valid fallback.
- **Exit codes:** the three new API 35 `cmd` help bodies exit 255; they are accepted from their complete content. Missing-implementation responses can exit 0. Exit code alone would misclassify both cases.
- **Legacy warnings:** API 19 `svc` help retains the original linker-warning captures; only recognized boundary warnings were removed from normalized text. Its Wi-Fi/data help also preserves the legacy `prefer` action.
- **Independent help:** ordinary actions described inside the new help are not automatically scheduled. Parent/global help headings alone do not create separate pages for all verbs.
- **Persistence:** selected `svc` observations now have verified help states. Their separate `PENDING` observation-review state remains unchanged. Seven known missing-implementation children leave the eligible help queue; the two silent cases remain pending.

Manual inspection covered all selected child results, accepted help bodies, unsuccessful attempts, zero-byte files, metadata, native events, and emulator logs. The artifact audit also checked every accepted nonblank help line against its selected source after recorded normalization/removal.

## Execution and cache evidence

There were 30 selected results including five parent cases: 21 help documents, seven zero-byte documents, and two unresolved results. Actual command/help/inventory attempts within those cases executed 24 probes and reused 11 probe decisions. Across boot, identity, inventories, help, and cleanup, native logs contain 60 completed queries with **zero timeouts and zero incomplete captures**.

| API | Run | Lifecycle |
| --- | --- | --- |
| 24 | [20261112T145544719Z-82a48d88](../../.raw-adb-help/runs/20261112T145544719Z-82a48d88/events.jsonl) | Verified existing `Medium_Phone_API_24` on `emulator-5554`; left running |
| 19 | [20261112T145617967Z-6355e4e4](../../.raw-adb-help/runs/20261112T145617967Z-6355e4e4/events.jsonl) | Started `Phone_API_19` on 5580; closed with ports released |
| 35 | [20261112T145630888Z-db87f6b9](../../.raw-adb-help/runs/20261112T145630888Z-db87f6b9/events.jsonl) | Started `Pixel_8_Pro_API_35` on 5580; closed with ports released |

All three logs have matched start/end query counts, saved results, and `RUN_COMPLETED`, without `RUN_FAILED`. Startup/shutdown warnings remain in the owned-emulator logs; no fatal startup error prevented the runs. Final ADB inventory showed only the preexisting API 24 instance, and independent checks confirmed ports 5580/5581 were free.

## Current cumulative collection

| API | Cases | Nonempty help | Help / selected | Zero-byte documents | Unresolved |
| --- | ---: | ---: | ---: | ---: | ---: |
| 19 | 39 | 29 | 74.36% | 8 | 2 |
| 24 | 52 | 39 | 75.00% | 10 | 3 |
| 35 | 51 | 45 | 88.24% | 6 | 0 |
| **Total** | **142** | **113** | **79.58%** | **24** | **5** |

All **103 pre-batch help documents remain**, with **10 new help documents**: seven `svc` cases and three `cmd` cases. The additional missing/silent sampled services lower the help percentage; the denominator includes unavailable and unresolved selected cases rather than assuming every service has help.

The [artifact audit](../../.raw-adb-help/legacy-metadata/svc-cmd-artifact-review-2026-11-12.json) passed for **142 results, 193 capture references, 137 documents, and 721 pending observations**. All 193 captures match saved native events. Hashes, original/normalized line correspondence, UTF-8/no BOM, LF/final-newline rules, zero-byte semantics, source roles, and candidate evidence passed. The original 98-help baseline is also retained.

The [follow-up review JSON](../../.raw-adb-help/legacy-metadata/svc-cmd-review-2026-11-12.json) records selections, result references, run metrics, retention, and manual findings. Earlier reports preserve their scopes: [initial pilot](GENERATION_PILOT_REVIEW.md), [expansion](GENERATION_EXPANDED_PILOT_REVIEW.md), and [sampled discovery](SAMPLED_DISCOVERY_REVIEW.md). Raw logs/captures remain ignored by Git. The generator's replaceable metadata summary describes its last run; use this cumulative review for collection totals.
