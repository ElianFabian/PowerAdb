# Bulk `cmd` service help run

November 24, 2026. The collector runs `cmd -l` separately on each selected emulator and uses `cmd <service> help` for the registered names. The run uses read-only emulators and keeps its raw logs, observations, and verified help separate from the earlier top-level Android run. The full service identity is recorded in metadata, including Binder instance paths.

## Collection and processing

The run completed on all 16 installed APIs with `cmd` support, from 24 to 37.1. All image fingerprints matched the saved inventory. The 3,396 child observations cover 359 distinct service names. The current lists can vary slightly between boots.

| Child help outcome | Service/API pairs |
| --- | ---: |
| Valid help | 918 |
| Help with diagnostics | 13 |
| Missing shell implementation | 1,653 |
| Unresolved | 786 |
| Execution failed | 26 |

The 26 execution failures include 14 permission denials, nine service exceptions, and three timeouts. The cache-enabled retries on APIs 35 and 36 recovered all 92 transport failures. The API 36 retry reused 173 child results. No transport failures remained in the verified index.

The processor wrote 351 reference files covering 947 verified help observations, including 16 parent observations. It kept 243 changed comparisons separate until they receive decisions. There are 72 complete command-history requests ready for classification. A second processing pass hit the cache and verified the same manifest and output files. The parent help from API 30 through 37.1 is a single file because the text is byte-for-byte identical.

[Processed cmd parent files](../../.raw-adb-help/cmd-services-2026-11-24/processed/7f79e12b5f8a0cd6bdcdec4ead522b4f4719e659359dfd40460209b41b62053e/commands/android/shell%20cmd/) · [Processed service folders](../../.raw-adb-help/cmd-services-2026-11-24/processed/7f79e12b5f8a0cd6bdcdec4ead522b4f4719e659359dfd40460209b41b62053e/commands/android/shell%20cmd/subcommands/) · [Classifier requests](../../.raw-adb-help/cmd-services-2026-11-24/command-history/requests.json) · [Processing verification](../../.raw-adb-help/cmd-services-2026-11-24/processing-verification.json)

## Live cache verification

The warm API 24 run started from a copy of the completed cold results. Both runs enumerated the same 114 services. The warm run refreshed `cmd -l` and reused 96 child observations. All reused child records retained their generation timestamps and document hashes.

| API 24 outcome | Services |
| --- | ---: |
| Help reused | 12 |
| Missing shell implementation reused | 84 |
| Unresolved help retried | 18 |
| Terminal child results queried again | 0 |

All 18 retried probes completed with exit code zero and empty output again. They remain unresolved because this run uses explicit help only. The cache does not treat one silent invocation as proof that a service has no help. [Warm-cache verification](../../.raw-adb-help/cmd-services-2026-11-24/cache-verification.json)

Changing either the raw capture or the normalized document made the cache reject a copied API 24 result. The saved cold and warm captures were preserved.

On API 35, an ADB interruption initially produced 50 transport failures. The retry reused 159 completed child results and cleared all 50 transport errors. Two other failures remain in the audit, a service exception and a permission denial.

To rerun the cache verification offline from the repository root:

```powershell
$root = (Resolve-Path 'AdbHelp/.raw-adb-help/cmd-services-2026-11-24').Path
& (Join-Path $root 'Verify-WarmCache.ps1') -Root $root
```

## Reference commit comparison

The comparison with `2afb702439ae70a8bf77b3eeed444d74bde57bef` covers 345 versioned first-level `cmd` service pages. It expands the historical API ranges over the 16 APIs in this run and matches by service name and API. Parent help, service listings, physical-device snapshots, and deeper service actions are outside this comparison.

| Outcome | Service/API pairs |
| --- | ---: |
| Matching help text | 790 |
| Formatting-only difference | 18 |
| Other help text difference | 64 |
| Matching missing-implementation status | 4 |
| Historical help with a different current status | 102 |
| **Total pairs matched by service and API** | **978** |
| Historical pair without a current observation | 4 |
| Current help outside historical coverage | 59 |

The text comparison normalizes line endings and edge blank lines. Formatting-only differences also ignore indentation, trailing whitespace, and blank lines while preserving line order. Comparing the processed files or the normalized captures produced the same outcome counts.

On API 36.1, the current `cmd package` help adds `--force-verification` and documents user-type arguments for `get-max-users` and `get-remaining-user-count`. Of the 102 pairs with a different current status, 92 are unresolved, nine failed during execution, and one reported a missing shell implementation. For example, the saved `cmd account help` and `cmd print help` probes on APIs 28 and 35 returned empty output with exit code 255. Those observations leave help availability unresolved. [Per-pair results](../../.raw-adb-help/cmd-services-2026-11-24/reference-comparison.json)

### Status differences

The saved `cmd <service> help` attempt for each of the 102 pairs breaks down as follows. The source review identifies dispatch behavior for representative AOSP revisions. Bare invocation still needs verification on the exact emulator builds.

| Finding | Pairs | Evidence and conclusion |
| --- | ---: | --- |
| Help rejected by the collector | 27 | The captures for `companiondevice` (3), `feature_flags` (4), `font` (9), `location_time_zone_manager` (9), and `notification` (2) match the historical help after collapsing whitespace. The collector classified all 27 as `UNKNOWN`. These help pages can be recovered by replaying saved captures after improving help detection. |
| Empty explicit help | 62 | `accessibility` (10), `account` (12), `audio` (7), `input` (4), `print` (12), `slice` (12), and `user` (5) completed with zero bytes. Representative AOSP implementations route the no-argument form to help and can ignore the literal `help`. Preserve the observations and verify the bare form by service and API. |
| Exception before help dispatch | 9 | `sensor_privacy` APIs 31–37.1 all throw an argument error for literal `help`. AOSP sends a null command to help before attempting to parse a user ID. The exception gives no reason to retry as root. |
| Explicit help rejected | 3 | `settings` APIs 26–28 printed `Invalid command: help`. The API 28 parser calls default help for a null command and rejects the literal token. |
| Missing shell implementation | 1 | The API 28 `input` service printed the Binder fallback. The adjacent API 29 and 30 captures printed it too. Keep this status for the tested images. The historical API 24–28 page alone does not establish that the images had the same implementation. |

The return code reflects service dispatch. For example, `slice` returns zero for an unrecognized nonempty command, while the reviewed `account`, `print`, and `accessibility` implementations return a negative value. The historical `slice` page's “Status bar commands” heading is also present in AOSP. Its `get-permissions` entry belongs to `slice`. [Account](https://android.googlesource.com/platform/frameworks/base/%2B/ffd303312bb30bbbe5b8f5607bffe1895bd90ea8/services/core/java/com/android/server/accounts/AccountManagerServiceShellCommand.java) · [Print](https://android.googlesource.com/platform/prebuilts/fullsdk/sources/android-30/%2B/refs/heads/androidx-room-release/com/android/server/print/PrintShellCommand.java) · [Accessibility](https://android.googlesource.com/platform/frameworks/base/%2B/aml_sdk_331812000/services/accessibility/java/com/android/server/accessibility/AccessibilityShellCommand.java) · [Slice](https://android.googlesource.com/platform/frameworks/base/%2B/bf470778925c/services/core/java/com/android/server/slice/SliceShellCommand.java) · [Audio](https://android.googlesource.com/platform/frameworks/base/%2B/refs/heads/android15-release/services/core/java/com/android/server/audio/AudioManagerShellCommand.java) · [Input](https://android.googlesource.com/platform/frameworks/base.git/%2B/android-cts-8.1_r7/services/core/java/com/android/server/input/InputManagerService.java#1826) · [User](https://android.googlesource.com/platform/frameworks/base/%2B/android-8.1.0_r33/services/core/java/com/android/server/pm/UserManagerService.java#3346) · [Settings](https://android.googlesource.com/platform/prebuilts/fullsdk/sources/android-28/%2B/refs/heads/androidx-viewpager2-release/com/android/providers/settings/SettingsService.java#130) · [Sensor privacy](https://android.googlesource.com/platform/frameworks/base.git/%2B/d7ff0883a1344ec7527b3c0193decf284347e353/services/core/java/com/android/server/sensorprivacy/SensorPrivacyService.java) · [Binder fallback](https://android.googlesource.com/platform/frameworks/base/%2B/HEAD/core/java/android/os/Binder.java)

Of the four historical pairs without a current observation, `ota` on API 24 is a naming discrepancy. The reference's own API 24 inventory lists `otadexopt`, and the current help captured under that name matches the historical `ota` text. AOSP uses the same old heading. The other three are inventory gaps for these images: `cloudsearch` API 33, `selection_toolbar` API 36, and `uwb` API 35. Nearby APIs captured `uwb` help and the `selection_toolbar` fallback. The single-image gaps do not establish availability across devices. [AOSP OTA dexopt help](https://android.googlesource.com/platform/frameworks/base/%2B/96855c49a6b2ed5dda08522190f4fd65c7b0a0c9/services/core/java/com/android/server/pm/OtaDexoptShellCommand.java)

### Ambiguous text differences

| Service and APIs | Conclusion |
| --- | --- |
| `contextual_search` 35 | The reference describes Content Suggestions. The current text belongs to Contextual Search and has its own command grammar in AOSP. Treat the reference entry as a likely wrong-service baseline. [AOSP Contextual Search](https://android.googlesource.com/platform/frameworks/base/%2B/6cdb49052fd9da66bb7fdc7ad870997915a8f534/services/contextualsearch/java/com/android/server/contextualsearch/ContextualSearchManagerShellCommand.java) |
| `media_session` 30–37.1 | The reference combines two help blocks. Deduplication, example spelling, and layout explain much of the diff. One real documentation discrepancy remains. The reference also advertises `expire-temp-engaged-sessions` on APIs 30–34, while the current captures omit it. AOSP added the action in a later change. Current captures advertise it from API 35 onward. [AOSP action addition](https://android.googlesource.com/platform/frameworks/base.git/%2B/2813aebec67fb2c7c45eef54ea7f0de31c88f264%5E2..2813aebec67fb2c7c45eef54ea7f0de31c88f264/) |
| `recovery` 35–37.1 | API 35–37.0 native help omits the package operand for `clear-lskf`. The reference adds the operand and a note. AOSP confirms that the implementation requires it even in a revision whose help omits it. On API 37.1 the capture already shows the operand. This is a help correction across the compared range. [AOSP implementation and help](https://android.googlesource.com/platform/frameworks/base/%2B/master/services/core/java/com/android/server/recoverysystem/RecoverySystemShellCommand.java) |
| `input_method` 29–30 | The reference appends the deeper `ime` help. The native parent points readers to `ime help`. AOSP has a separate handler for that page. Compare the deeper help under its own command identity. [AOSP input method help](https://android.googlesource.com/platform/frameworks/base/%2B/53a24c73191a209e0ef2f54297618ac3a260d3d5/services/core/java/com/android/server/inputmethod/InputMethodManagerService.java) |
| `window` 28–33 and 36–37.1 | The current API 28–33 images are `userdebug`. AOSP gates tracing and logging help on build type, which explains those lines as a likely image difference. API 33 also has actual letterbox option differences. The API 36–37.1 diffs are whitespace and mojibake in a nonbreaking space. [AOSP window help](https://android.googlesource.com/platform/frameworks/base/%2B/d8a78dcb51f7281bd89f222f8e84bb0e7d394b40/services/core/java/com/android/server/wm/WindowManagerShellCommand.java) |
| `file_integrity` 34 | The current capture adds an “Unknown action” diagnostic before identical help. Preserve the diagnostic as probe evidence. |
| `network_stack` 37.1, `network_time_update_service` 33, `statusbar` 36 | The reference headings omit their first character. The rest of each diff is unchanged. |
| `vibrator` 27–28, `notification` 35 | The vibrator difference removes a manual TODO. Notification separates two existing commands onto their own lines. |
| `time_zone_detector` 34–36 and `role` 31–32 | The former removes an explanatory note. The latter documents `-h` alongside `help`. The text does not establish a runtime change. |
| `stats` 33–36.1 and `phone` 29 | The reference advertises `logging-control` for `stats` and lists a bare `phone` entry in the `phone` page. The current pages omit those entries. Keep the source and runtime causes open. |

The remaining visible changes include advertised commands, options, or output changes such as Safety Center's documented boolean output, the overlay user selector, and package manager options. Those differences can be carried forward as changes to the captured help with the build fingerprints attached. Runtime availability needs independent evidence.

The outcomes support two collection changes. First, recognize structured command lists and service help paragraphs, then re-evaluate the 27 saved false negatives. Second, let the `cmd` service configuration select a bounded bare probe where the dispatcher or prior evidence supports it. The 74 affected attempts (62 empty, nine exceptions, and three explicit rejections) are a focused test set. Keep root retries tied to explicit access evidence. This review used existing captures and did not run emulators. [Saved status attempts](../../.raw-adb-help/cmd-services-2026-11-24/reference-status-captures.json)

## Offline recovery

The detector now recognizes service-specific help headings, described command sections, and compact command lists. A replay validated the 27 recovered pages against the saved observations and preserved the original status of the other 75 reviewed cases. Each updated observation points to a replay capture with a reference to the original. A second replay reused all 27 cached results. Older observations retain their original generator hash, so live collection can reassess them under the updated detector.

Reprocessing initially produced 360 reference files covering 974 help observations and prepared 74 command histories with 249 comparisons. The commit comparison above describes the original run. [Offline recovery snapshot](../../.raw-adb-help/cmd-services-2026-11-24/processed/97183bd261583627e6ad9541b6c1e3cc9119f8da11a32ce4cad4b7c60f7161a3/commands/android/shell%20cmd/subcommands/)

## No-argument follow-up

All 74 source-backed retries across the 16 APIs returned complete help with `cmd <service>` and no service arguments. The original attempts remain available next to the new captures in the observation metadata. The separate API 28 `cmd input` observation retains its missing-implementation status. The refreshed index contains 1,048 help observations, including 16 for the parent command.

| Service | Recovered API observations |
| --- | ---: |
| `accessibility` | 10 |
| `account` | 12 |
| `audio` | 7 |
| `input` | 4 |
| `print` | 12 |
| `sensor_privacy` | 9 |
| `settings` | 3 |
| `slice` | 12 |
| `user` | 5 |

The bulk exporter now uses these exact 74 pairs from `bareChildHelpApis`. All 74 saved captures replayed through the bare-first probe order and reproduced their normalized help. A standard API 28 bulk smoke test selected 12 services. The native capture used no argument for `account` and `accessibility`, and the warm run reused both results. [Bulk verification output](../../.raw-adb-help/cmd-services-2026-11-24/bulk-bare-verification/)

All selected probes completed in 86–917 ms. Eleven reached the 1,000-character sample threshold and passed help detection before collection continued. The exit codes were 255 for 68 cases, zero for four, and one for two. The evaluator accepted all of them on the strength of the help text. The shared ADB daemon failed during the API 34 boot. A temporary loopback daemon completed the remaining captures. APIs 36.1 and 37.0 used already-running emulators after verifying their AVD names, runtime APIs, build fingerprints, and standard shell UID. Both existing emulators were left running. [Per-pair results](../../.raw-adb-help/cmd-services-2026-11-24/bare-help-followup.json)

### Classifier follow-up

The refreshed input covers 78 requests with one complete history per command. Seventy-one request IDs matched their validated replies. The seven remaining requests were regenerated from the new help histories. One reviewed decision is supplied as context. It records that the API 27 to 28 `cmd power` change is in a shared Intent appendix. The AOSP command handler only parses an integer for `set-mode`. The older AOSP `wakeup` handler also confirms that omitting the delay used to wake immediately, which explains the change to optional-operand notation in the later help. [Android 9 power help](https://android.googlesource.com/platform/frameworks/base/%2B/refs/heads/pie-release/services/core/java/com/android/server/power/PowerManagerShellCommand.java) · [AOSP wakeup handler](https://android.googlesource.com/platform/frameworks/base/%2B/118f2bb9ad0c86467a26040746681945cdf090a9/services/core/java/com/android/server/power/PowerManagerShellCommand.java#239) · [Classifier requests](../../.raw-adb-help/cmd-services-2026-11-24/command-history/requests.json)

Luna returned 260 schema-validated decisions and flagged `cmd power` from API 36.1 to 37.0. The newer `wakeup` section repeats the `sleep` paragraph's default sentence verbatim. The surrounding text still describes waking the device, and both actions document new optional `--group-id` and `--display-id` selectors. The reviewed label is `DIFFERENT-FEATURE_ADDED`. The exact runtime default group scope remains unverified. [Power request](../../.raw-adb-help/cmd-services-2026-11-24/command-history/cmd%20power/request.json) · [Original Luna response](../../.raw-adb-help/cmd-services-2026-11-24/command-history/cmd%20power/response.json) · [Reviewed classification](../../references/AdbHelpReviewEvidence.json)

The final processor wrote 368 reference files covering all 1,048 verified help observations. A second pass reused the same manifest and verified the output files. In the comparison with commit `2afb702`, 98 of the 101 recovered observations match the original help text after newline normalization. The API 28 and 29 `account` captures omit the reference's inline description of the default user. The API 33 `sensor_privacy` capture omits the reference's `reset` entry. API 28 `input` remains the only status difference among the 978 matched service/API pairs. [Final service folders](../../.raw-adb-help/cmd-services-2026-11-24/processed/ba423b0e200c37bc4bed8b7fb89e5c3dcc6dc17f489befa6a511e9d3ac6acc88/commands/android/shell%20cmd/subcommands/) · [Processing receipt](../../.raw-adb-help/cmd-services-2026-11-24/processing-verification.json) · [Updated reference comparison](../../.raw-adb-help/cmd-services-2026-11-24/reference-comparison-after-followup.json)

## Notification post child-help pilot

Luna's v8 response for the complete `cmd notification` history produced six classifications and one `subcommandsWithHelp` candidate. The candidate cites the API 29 synopsis and gives the ordered arguments `["post", "--help"]`. AOSP also documents this invocation. [Parent classifier response](../../.raw-adb-help/cmd-services-2026-11-24/notification-post-pilot/parent-review/response.json) · [AOSP help change](https://android.googlesource.com/platform/frameworks/base/%2B/7647f1d1b8189a6d7ab321ce67f60d115cb3598b)

The exporter ran the explicit help invocation on read-only API 29 and 37.1 emulators. Both probes exited zero, completed within 700 ms, and matched their respective help pages from `2afb702` after newline normalization. Both captures passed the generation-cache check, and the exporter released both emulator ports.

Luna classified the addition of `-u|--user <user_id>` as `DIFFERENT-FEATURE_ADDED`, with no review flag. The isolated pilot publishes two pages under `notification/subcommands/post`, one per verified API. The historical files place the boundary at API 36.1. The current two samples establish the endpoint texts, and verifying that boundary requires intermediate captures. A second publish pass verified a cache hit. [Child classifier response](../../.raw-adb-help/cmd-services-2026-11-24/notification-post-pilot/child-review/response.json) · [Pilot pages](../../.raw-adb-help/cmd-services-2026-11-24/notification-post-pilot/processed/c90b659b07fad56ed9d23217ccbdd8254419a20c8702e67384208fc9cbb843de/commands/android/shell%20cmd/subcommands/notification/subcommands/post/)

### Full notification post coverage

All 11 API observations from 29 through 37.1 matched their corresponding reference pages. API 36.0 omits the user option, and API 36.1 includes it. Both images and the remaining APIs returned complete help with exit code zero from `cmd notification post --help`. APIs 36.1 and 37.0 used verified existing emulators because their AVDs were already running. The probes confirmed the AVD name, runtime API, fingerprint, and standard shell identity before reading help. [Per-API verification](../../.raw-adb-help/cmd-services-2026-11-24/notification-post-pilot/api-verification.json)

The normal exporter now has an explicit help rule for this child. Two API 29 runs using the repository rules verified native capture and then a cache hit. The full history produced one diff at 36.0 to 36.1. Luna confirmed the added user option, and the integrated `cmd` output includes both verified ranges. The manifest covers 1,059 help observations in 370 files. After the `cmd power` review, it contains zero pending classifications. A second publication reused the manifest. [Processed post pages](../../.raw-adb-help/cmd-services-2026-11-24/processed/c1fa6c0e0669a834f530a940d6cab218c90f2f7e8a639c63e705dacd2c739a9b/commands/android/shell%20cmd/subcommands/notification/subcommands/post/) · [Publication receipt](../../.raw-adb-help/cmd-services-2026-11-24/notification-post-pilot/publication.json)
