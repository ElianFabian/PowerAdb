# DeepSeek blind diff benchmark

November 26, 2026. Four configurations classified the same 20 saved Android shell help histories with prompt version 14. Each request contained all the diffs available in the selected history. The requests withheld saved classifications and their diff-level explanations. Existing capture observations remained available to every configuration. All responses went through the regular numbered-citation and JSON validators.

| Setting | Without thinking | With thinking |
| --- | --- | --- |
| Models | Flash, V4 Pro | Flash, V4 Pro |
| Sampling or reasoning | Temperature 0 | Low reasoning effort |
| Output token limit per request | 4,096 | 12,000 including reasoning |

The primary score uses 40 earlier reviews selected before sending requests. Of these, 8 call for keeping the same help and 32 call for separating the help. A secondary review assessed 18 additional comparisons from the same requests before seeing the models' decisions for those comparisons. The secondary set includes 13 banner-only diffs. Seven ambiguous or source-dependent comparisons remain unscored. All 65 diffs count toward reply validation, token use, and cost.

| Saved corpus | Command histories |
| --- | --- |
| Android diagnostics sample | `aapt`, `atrace`, `bugreportz`, `lpdump`, `lshal`, `oatdump`, `simpleperf` |
| Dumpsys service coverage | `dumpsys activity`, `dumpsys appops`, `dumpsys batterystats`, `dumpsys jobscheduler`, `dumpsys meminfo` |
| Other Android and shell tooling | `ip xfrm monitor`, `ip xfrm state`, `id`, `cut`, `cat`, `df`, `fgrep`, `sha512sum` |

An exact match requires the full saved label. A correct publication action requires agreement on the `SAME` or `DIFFERENT` prefix. A false split assigns `DIFFERENT` to equivalent help. A false merge assigns `SAME` to a substantive change. An invalid history leaves all its diffs pending.

## Results

| Configuration | Valid histories / 20 | Exact labels / 40 | Correct action / 40 | False splits | False merges | Pending labels | Estimated peak cost | Median response |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Flash without thinking | 17 | 31 | 33 | 2 | 1 | 4 | $0.0301 | 1.9 s |
| Flash with low thinking | 19 | 35 | 36 | 2 | 1 | 1 | $0.0684 | 5.9 s |
| Pro without thinking | 20 | 33 | 36 | 3 | 1 | 0 | $0.1252 | 5.9 s |
| Pro with low thinking | 18 | 30 | 33 | 2 | 1 | 4 | $0.2824 reported | 58.5 s |

The primary denominator is always 40. The action-correct column includes mistakes limited to the subtype. Estimated cost uses reported token consumption and the published peak rates. Median response time measures each request until the full provider response was saved. [DeepSeek pricing](https://api-docs.deepseek.com/quick_start/pricing/) · [Thinking mode](https://api-docs.deepseek.com/guides/thinking_mode/)

On the secondary sample, the four configurations got 12, 14, 17, and 18 of 18 actions correct, respectively. Flash with thinking left four secondary labels pending when one `cut` citation pointed to unchanged context. Both Pro modes produced valid JSON for that history. Pro with thinking got all five scored `cut` labels correct across the two samples. Pro without thinking made two false splits.

The 78 replies with reported usage account for $0.5061 at peak rates or $0.2531 at off-peak rates. Two Pro thinking requests, `lshal` and `ip xfrm state`, hit the client's 120-second timeout and returned no usage. Their combined conservative peak allowance in the request plan was $0.1409. Planning the same four runs afterward yielded zero new sends.

## Source-dependent diffs

On API 35, `dumpsys jobscheduler` already accepted `--proto`. The older `dumpsys meminfo` implementation already accepted both `--logstats` and `--unreachable`. The newer help lists these existing options, so both comparisons have `SAME-MISCELLANEOUS` reference labels. The help diff alone does not establish when the options started working. [JobScheduler dump parser](https://android.googlesource.com/platform/frameworks/base/+/9e6c6ca843de25a488a57f62a1d945b2179576dc/apex/jobscheduler/service/java/com/android/server/job/JobSchedulerService.java) · [Android 15 meminfo parser](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/android15-release/services/core/java/com/android/server/am/ActivityManagerService.java#12527)

All four configurations made both false splits and falsely merged the change to `id -G` from API 29 to 30. Each reply passed validation and gave a label without asking for review. [Recorded review of the group output change](../PROCESSING_DESIGN.md)

## Model choice

Use Flash with low thinking as the first pass in reviewed batches. In the primary sample it achieved the most exact matches and tied for the most correct actions. Keep Pro with low thinking for selected histories that Flash cannot validate. Substituting the saved Pro thinking result for the rejected Flash history would have yielded 36 exact labels and 37 correct actions out of 40 at a reported peak equivalent of $0.0945. This fallback estimate uses the existing replies and required no additional requests.

Use implementation evidence for unresolved questions about older behavior, especially when a switch appears for the first time in help or a description may conceal a change in output. Every model made confident errors on such diffs. The benchmark supports reviewed staging. Production defaults and publication rules were left in place.

## Reproduce locally

Run these from the repository root with the saved benchmark artifacts. The runner plans by default. The scorer reads the four saved run reports and compares their validated replies against both local answer keys. The run directory also holds the full requests, provider responses, scoring details, and the selection of source bundles.

```powershell
$benchmark = Join-Path $PWD 'AdbHelp/.raw-adb-help/deepseek-blind-benchmark'
& (Join-Path $benchmark 'Invoke-Benchmark.ps1')
python (Join-Path $benchmark 'Score-Benchmark.py')
```

## Prompt 15 validation

Version 15 asks for review when the available help leaves the earlier behavior unclear and the answer could change the decision to merge or split the help. The numbered input marks added, deleted, unchanged, and header lines as `A`, `D`, `C`, and `H`. Only `A` and `D` can support classifications. A line marked `C` can still support child-help discovery. The validator retains its original requirements, and saved numeric citations from the prior format still resolve.

Flash with low thinking classified seven regression histories and ten histories outside the 20-command benchmark. Both versions received the same diffs and observations within each sample. Labels and diff-level explanations stayed in the local answer key. The regression baseline reuses the earlier Flash run.

| Sample | Prompt | Valid histories | Exact labels | Correct merge or split | Wrong merge or split | Flagged labels | Labels lost to rejected histories |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Regression, 19 scored | 14 | 6/7 | 10 | 11 | 3 | 0 | 5 |
| Regression, 19 scored | 15 | 7/7 | 14 | 15 | 2 | 2 | 0 |
| New histories, 34 scored | 14 | 9/10 | 21 | 24 | 1 | 0 | 9 |
| New histories, 34 scored | 15 | 10/10 | 29 | 33 | 1 | 0 | 0 |

The older prompt lost the `cut` and `input` histories to unchanged-line citations. Both histories validated with version 15. The change to `id -G` now goes to review. The model also flagged a previously undocumented `cut -n` behavior. The two `dumpsys` cases still split, and `screencap` API 28 to 29 still merged. All three depend on what the older implementation actually did.

The numbered citation tests passed on Windows PowerShell 5.1 and PowerShell 7. Both editions serialized the same numbered request hash. [Citation regression test](../../tests/Test-AdbClassifierLineIds.ps1) · [Paired scores](../../.raw-adb-help/deepseek-prompt-v15/scores.json)

A targeted pass added verified source facts, with AOSP links, to those three incorrect decisions and the two flagged decisions. The model received the same full histories and the factual observations. The expected classifications stayed in the local answer keys. All five histories passed validation, and Flash matched all five target labels. The source pass resolves the selected errors. The blind comparison separately measures errors that can still pass validation before source review. [Source-backed requests and scored results](../../.raw-adb-help/deepseek-prompt-v15/)

The three new blind runs and the source pass made 32 calls. Their reported token usage is equivalent to $0.1406 at peak rates. The saved version 14 regression replies required no sends. Replanning each version 15 group showed zero uncached calls.

To inspect the numbered citation behavior and rescore the saved evaluations, run these commands from the repository root.

```powershell
& './AdbHelp/tests/Test-AdbClassifierLineIds.ps1'
python './AdbHelp/.raw-adb-help/deepseek-prompt-v15/Score-PromptValidation.py'
```

## Exact-label follow-up

The same 53 reference diffs were scored again after checking the remaining discrepancies against release source. The original label for `appops` API 24 to 35 was corrected from `DIFFERENT-FEATURE_ADDED` to `DIFFERENT-FEATURE_UPDATED`. The API 24 implementation of package-based `get` reports package modes. API 35 reports UID modes as well and prints the default mode for a named operation when there are no records. The earlier invocation therefore has different output. For `dumpsys package` API 33 to 35, the `DIFFERENT-FEATURE_ADDED` label remains. The older parser already handles the protobuf option, the shared-user and snapshot modifiers, and the changes, frozen, and volumes reports. The new `--include-apex` option sets a separate flag. [Android 7 AppOps](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-7.0.0_r1/services/core/java/com/android/server/AppOpsService.java#L1845-L1854) · [Android 15 AppOps](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-15.0.0_r1/services/core/java/com/android/server/appop/AppOpsService.java#L5509-L5540) · [Android 13 package parser](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-13.0.0_r1/services/core/java/com/android/server/pm/DumpHelper.java) · [Android 15 package parser](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-15.0.0_r1/services/core/java/com/android/server/pm/DumpHelper.java)

| Flash with low thinking | Exact labels | Correct merge or split | Wrong merge or split | Flagged |
| --- | ---: | ---: | ---: | ---: |
| Prompt 15, blind, rescored against the corrected reference | 44/53 | 48/53 | 3 | 2 |
| Prompt 16 candidate, blind | 42/53 | 48/53 | 4 | 1 |
| Prompt 15, with a targeted AOSP fact pass on ten reviewed comparisons | 53/53 | 53/53 | 0 | 0 |

The prompt 16 candidate added a test for whether old syntax retained its meaning and a warning about non-exhaustive help. It performed worse on exact labels, so production retains prompt 15. The 100% figure reuses the prompt 15 blind results outside the ten selected comparisons. It scores the source-backed model decisions on those ten comparisons. The benchmark selected those histories from known disagreements and review flags, so it measures the reviewed workflow on this sample. Selecting all the affected histories automatically remains unverified.

Both prompts matched every target label after receiving verified source facts without the answer key. Prompt 15's AppOps explanation emphasized the syntax changes. The saved manual evidence records the implementation change that justifies the label and takes precedence in processing. The 32 new calls used reported tokens equivalent to $0.1483 at peak rates. [Saved scores and run data](../../.raw-adb-help/deepseek-prompt-v16/)

To rescore the saved comparison from the repository root, run:

```powershell
python './AdbHelp/.raw-adb-help/deepseek-prompt-v16/Score-PromptValidation.py'
```

## Optional arguments and existing behavior

Prompt 17 explicitly compares the earlier invocation with the new argument omitted. A new note about the timing, default, operand interpretation, or ordering of that existing invocation can change the classification even when the new argument is optional. If the old help is silent and the supplied evidence cannot settle the change, the model requests review. A description of the new argument alone does not trigger this rule.

The paired test sent 26 diffs in seven full command histories to Flash with low thinking. All seven histories validated with each prompt. Among 24 scored transitions, prompt 15 returned 21 exact labels and three correct actions with a different subtype. Prompt 17 returned 22 exact labels, one correct action with a different subtype, and one review request. The review request was `input keycombination` from API 32 to 33. Prompt 15 called it an addition. Prompt 17 identified the new order constraint, kept it open, and left the other 23 grouping decisions correct. [Saved paired scores](../../.raw-adb-help/deepseek-prompt-v17/scores.json)

The source-backed replay used the exact same full `input` history and attached the behavior of the two implementations, without the reference label. Flash returned the correct target label but omitted the API 34 to 35 comparison, so the validator rejected the history. A repeat returned no final JSON. Both attempts remain in the benchmark artifacts. [Android 12L implementation](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-12.1.0_r1/services/core/java/com/android/server/input/InputShellCommand.java#L493-L518) · [Android 13 implementation](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-13.0.0_r1/services/core/java/com/android/server/input/InputShellCommand.java#L503-L556)

The Pro thinking fallback hit the 120-second timeout. Prompt 17 is active for first-pass classification because it flags the target diff and preserves the grouping decisions on the other 23 scored comparisons. The reviewed `DIFFERENT-FEATURE_UPDATED` decision for `input` already takes precedence during processing. The earlier prompt 15 source-backed reply provides a validated full-history example. The live prompt 17 tests did not establish a reliable source-backed reply for this history. [Reviewed decision](../../references/AdbHelpReviewEvidence.json) · [Prompt 17 test artifacts](../../.raw-adb-help/deepseek-prompt-v17/)

## Independent reviewer audit

Flash with low thinking and the independent Pro reviewer evaluated eight histories excluded from prompt 17 tuning. The history set included `cmd power`, `egrep`, `ime`, `ip tunnel`, `log`, `sha224sum`, `sort`, and `tail`. Both received the same 45 diffs. Pro received neither Flash's labels nor the saved answers. The score uses 28 labels fixed before any replies arrived, including banner-only controls and transitions reviewed against source.

| Measure | Flash first pass | Pro review |
| --- | ---: | ---: |
| Histories validated / 8 | 8 | 8 |
| Exact labels / 28 | 25 | 23 |
| Correct merge or split / 28 | 27 | 25 |
| Incorrect merge or split | 0 | 1 |
| Flagged for evidence | 1 | 2 |
| Reported cost at peak rates | $0.0511 | $0.2149 |

The review agreed with Flash on 38 of the 45 diffs. It produced one grouping disagreement, three subtype disagreements, two evidence requests, and one proposed label for a first-pass pending diff. Two of the subtype disagreements or proposals concern unscored transitions. There were no silent Flash grouping errors in the scored sample, so this audit does not measure how often the reviewer catches them.

- Pro corrected the subtype for `ip tunnel` from API 23 to 24. It recognized additive tunnel mode and TOS syntax. Pro also proposed an incorrect split for `cmd power` from API 27 to 28. The changed options are in an appended Intent reference. The Android 9 command handler implements `set-mode`, which parses an integer. [Power handler](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/pie-release/services/core/java/com/android/server/power/PowerManagerShellCommand.java)
- Pro requested verification of `ime` from API 28 to 29. The Android 9 operations act on the service's current IME settings. Android 10 explicitly resolves an omitted `--user` to the current user. The source supports the additive interpretation of the new user selector. [Android 9 handlers](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-9.0.0_r1/services/core/java/com/android/server/InputMethodManagerService.java#L4622-L4729) · [Android 10 selector](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-10.0.0_r1/services/core/java/com/android/server/inputmethod/InputMethodManagerService.java#L4578-L4624)
- The first `cmd power` review resolved two distinct cited line IDs to the same text. The normalized schema requires unique strings. The adapter now keeps the first occurrence of each exact line after validating the ID and its hunk side. The original provider response remains available with both IDs. The repaired adapter validated the cached history with zero new sends.

The audit supports retaining independent review for selected and unresolved cases. The reviewer report is a queue for checking evidence and proposing prompt changes. The initial prompt and catalog were left in place. A follow-up intended to measure silent-error detection needs a source-verified set with actual first-pass grouping errors as well as controls.

Reproduce the scores from the saved plans and replies:

```powershell
python './AdbHelp/.raw-adb-help/deepseek-independent-audit/Score-Audit.py'
```

## Deterministic resolution before classification

Processing now resolves a diff locally when all its changed lines consist of a recognized Toybox version banner, blank lines, or both. Banner changes receive `SAME-MISCELLANEOUS`, and blank-only changes receive `SAME-BLANK_SPACE`. The rule leaves substantive text, unfamiliar banners, line wrapping, and possible child-help invocation context for normal processing. A saved reviewed decision takes precedence.

Mixed histories keep the resolved diffs as context and request model decisions for the remaining diffs. Fully resolved histories skip the provider call. Publication applies the same rule, records `source: deterministic` in the comparison, and ignores conflicting model proposals for that comparison. Blind benchmark requests continue to ask the model for every selected diff.

| Offline verification | Result |
| --- | --- |
| Independent audit sample | 14 of 45 diffs resolved locally, with all 12 available reference labels matching |
| Normal classification plan for that sample | 37 model decisions reduced to 23 across the same seven histories |
| Saved previews | 200 of 935 distinct diffs met the rule across 29 local bundles |
| Fully resolved histories | 12 in the broad processing preview. The provider plan for those commands dropped from 12 calls to zero |
| Staging smoke test | Five automatic `log` comparisons, four substantive comparisons pending, and a cache hit on repeat |

The larger corpus result measures coverage. The exact-label score uses the audited sample. PowerShell 5.1 and 7 passed the rule and reviewer tests. These checks made no provider calls.

```powershell
& './AdbHelp/tests/Test-AdbHelpDeterministicDiff.ps1'
```

## Scoped AOSP option evidence pilot

The pilot reused 29 reviewed diffs for nine `dumpsys` services. The three controls were `jobscheduler`, `meminfo`, and `package`. The added histories were `activity`, `appops`, `batterystats`, `dropbox`, `procstats`, and `window`. Flash with low thinking received the full histories with the answer key withheld. The second pass added facts extracted from the configured AOSP parser ranges.

| Pass | Exact labels | Correct grouping with a different subtype | Incorrect grouping | Pending or rejected |
| --- | ---: | ---: | ---: | ---: |
| Blind | 26 | 1 | 2 | 0 |
| With source observations | 21 | 0 | 0 | 8 |
| With source observations and selected-diff recovery | 27 | 0 | 0 | 2 |

The scanner inspected 45 option/API comparisons. It found nine positive older-parser checks and 19 newer-parser checks. The counts overlap. Twenty comparisons had no match on either side. Source observations reached 13 diffs. The scoped API 35 parser checks for `jobscheduler --proto`, `meminfo --logstats`, and `meminfo --unreachable` accounted for the two corrected grouping errors. The Android 13 package parser also already compared `--proto`. [Jobscheduler source](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-15.0.0_r1/apex/jobscheduler/service/java/com/android/server/job/JobSchedulerService.java#L5211) · [Meminfo source](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-15.0.0_r1/services/core/java/com/android/server/am/ActivityManagerService.java#L12518-L12534) · [Package source](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-13.0.0_r1/services/core/java/com/android/server/pm/DumpHelper.java#L112)

The first enriched reply for each of `appops` and `dropbox` included the parent help as a child-help candidate. The regular validator rejected those histories. A selected-diff pass returned classifications only and kept the full histories as context. The remaining review flags ask whether the date and tag forms in `dropbox` still work from API 25 to 29, and what `-p` did in `meminfo` before API 35.

The scanner emits positive checks plus their source links and snapshot hashes. It leaves missing scopes and delegated parsing unresolved and skips visibly nested help options, such as the `batterystats --usage` suboptions. The pilot manually scopes release sources and leaves the unavailable API 36.1 files outside the source map. Matching release source is evidence for the argument branch. Build-specific behavior can need stronger evidence. The 21 calls used reported tokens equivalent to about $0.0730 at peak rates. The pilot did not publish help. [Saved requests, scopes, and results](../../.raw-adb-help/aosp-option-pilot/)

### Automatic routing follow-up

The review command now runs the source scanner and adds any diff with a positive parser match to its normal pending queue. Unmatched options in configured scopes are retained in the report. The run started from the saved 29 blind decisions. It selected 13 diffs across seven histories, including both quiet grouping errors. Pro saw the complete histories and supplied evidence, then returned decisions only for the selected diffs.

Combining the independent proposals for those 13 targets with the other 16 unchanged first-pass decisions gives 28 exact labels and 29 correct grouping decisions. This offline comparison does not apply those proposals. Pro corrected `jobscheduler` and `meminfo` on API 35 to 36.1 and corrected the subtype for `dropbox` API 25 to 29. The verified evidence for the earlier date and tag filter and the API 33 `meminfo -p` fallback is saved by diff ID. Pro introduced a subtype disagreement for `appops` API 35 to 36.1. The original label remains in the reviewed catalog. The seven requests used reported tokens equivalent to $0.1287 at peak rates.

An offline control with eight other histories verified that the existing `dumpsys` scope map generated no additional source routes outside its configured command families. The positive routing pilot still covers the original nine services. [Run reports](../../.raw-adb-help/aosp-option-pilot/auto/) · [Review usage](../../README.md#add-scoped-aosp-option-evidence)

### Three additional service handlers

The follow-up used saved `cmd battery`, `cmd accessibility`, and `cmd notification` histories, with 17 diffs and 14 scored labels fixed before sending the requests. These service handlers were outside the previous `dumpsys` parser map. The source scanner used separately configured release files and parser ranges.

| Measure | Result |
| --- | ---: |
| First-pass exact labels | 13/14 |
| Selected by AOSP evidence | 2/17 |
| Exact labels after review and fallback | 14/14 |
| Incorrect grouping in the scored sample | 0 |

The router selected `battery` API 25 to 26 even though Flash had already supplied a label. The Android 8 parser compares `-f` and sets the force-update option. Pro agreed that the change was additive. For `accessibility` API 31 to 32, the scanner found `-t` in the new trace parser and Flash had already requested review. Pro hit the 120-second timeout. A targeted Flash fallback received a manually verified fact about default tracing in both versions and correctly returned an additive change. [Battery parser](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-8.0.0_r1/services/core/java/com/android/server/BatteryService.java#L696-L705) · [API 31 trace handler](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-12.0.0_r1/services/accessibility/java/com/android/server/accessibility/AccessibilityTraceManager.java#L79-L92) · [API 32 trace handler](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-12.1.0_r1/services/accessibility/java/com/android/server/accessibility/AccessibilityTraceManager.java#L179-L209)

`notification` generated no automatic route. The help shows `snooze --for` inline, and the dispatcher strips the dashes before matching `for`. The scanner currently handles standalone option descriptions and literal option comparisons. This leaves a concrete coverage gap. The sample had no silent first-pass grouping errors, so it verifies that the routing works with new parsers and does not estimate how many silent errors it would catch. [Notification parser](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-11.0.0_r1/services/core/java/com/android/server/notification/NotificationShellCmd.java#L386-L411)

Recorded usage from five of the six calls was equivalent to $0.0301 at peak rates. The Pro timeout returned no usage. The trial used saved emulator help, made no new device captures, and did not publish pages. [Saved scopes, requests, and scores](../../.raw-adb-help/aosp-new-services/)

```powershell
python './AdbHelp/.raw-adb-help/aosp-new-services/Score-NewServices.py'
```

## Transport timing pilot

The pilot sent one Flash classification and one Pro review for each of three saved command histories. It enabled timeout fallback and used scoped AOSP evidence to select six of the 12 diffs for review. Pro kept all the diffs from each selected command as context. All six requests returned HTTP 200 and passed validation. All were fresh requests and none triggered fallback.

| Command | History diffs | Flash requested | Flash bytes | Flash seconds | Pro requested | Pro bytes | Pro seconds |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `cmd game` | 3 | 3 | 17,004 | 15.4 | 3 | 20,868 | 32.6 |
| `cmd locale` | 2 | 2 | 17,591 | 11.0 | 1 | 20,840 | 14.5 |
| `cmd overlay` | 7 | 7 | 21,435 | 20.4 | 2 | 24,039 | 35.0 |

The historical `accessibility` timeout involved a request reconstructed at roughly 18.5 KB. All three larger Pro requests in this pilot completed. These observations do not isolate a cause for the earlier timeout. They give a baseline for comparing future requests with a similar model and evidence scope.

Replanning the three reviews reused the recorded durations with zero new sends. Total reported usage was equivalent to $0.0741 at peak rates. The pilot used saved help and did not publish changes. [Timing rows, source scopes, and replies](../../.raw-adb-help/deepseek-transport-pilot/)
