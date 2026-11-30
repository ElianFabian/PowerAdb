# DeepSeek classifier pilot

November 26, 2026. The pilot used the numbered-evidence variant of the [FreeLLMAPI benchmark](FREELLMAPI_PILOT_REVIEW.md). Each of the 14 requests contained a full command history. Together they contained 85 changed comparisons. The local answer key covered 16 reviewed labels and one verified child-help invocation. The provider received neither the answer key nor local artifacts unrelated to the submitted histories.

PowerAdb resolved numbered citations to their original hunk lines and checked the resulting reply with the existing classifier validator. All cost estimates below use the reported input and completion counts and the [published DeepSeek rates](https://api-docs.deepseek.com/quick_start/pricing/). The full provider requests and replies, transport records, and score reports are in the ignored [pilot results directory](../../.raw-adb-help/model-pilot/line-ids/results/).

## Flash baseline

Flash ran with thinking disabled and temperature set to zero. DeepSeek returned 14 replies. Eleven passed validation, covering 64 diffs. Of the 13 reviewed labels with valid replies, seven matched exactly, five had a subtype mismatch, and one incorrectly split equivalent help. No false merges were observed among those 13 labels. The validated notification reply identified `post --help` for API 29.

Two histories supplied more than four classification citations for at least one diff. A third cited an unchanged context line as classification evidence. The validator rejected all three histories. The unclassified responses remain in the pilot artifacts for inspection.

The baseline used 64,464 input tokens and 9,471 output tokens. This corresponds to 0.01535 USD at valley rates or 0.03070 USD at peak rates.

## Flash with thinking

The five histories with semantic disagreements were sent again with thinking enabled and low reasoning effort. DeepSeek ignores temperature in thinking mode. All five replies passed validation. Within these histories, exact agreement improved from one to three of seven reviewed labels. The labels for an additive change in `ip tunnel` and `tail` improved. The `cmd power` false split and three subtype disagreements remained.

This pass used 17,012 input tokens and 9,142 output tokens, including 6,714 reasoning tokens. This corresponds to 0.00804 USD at valley rates or 0.01607 USD at peak rates.

## Pro with thinking

The three histories with remaining label disagreements went to Pro with low reasoning effort. All three passed validation. Pro corrected three of the four reviewed labels in this subset. The false split in `cmd power` persisted across all three variants.

Pro used 10,932 input tokens and 14,005 output tokens, including 12,391 reasoning tokens. This corresponds to 0.03495 USD at valley rates or 0.06989 USD at peak rates. The overall pilot consumed 92,408 input tokens and 32,618 output tokens across 22 calls with token usage. The equivalent costs are 0.05833 USD at valley rates and 0.11667 USD at peak rates.

## Prompt changes

Prompt version 13 asks the model to check whether the exact command uses any shared syntax reference with changed options. For example, the false split in `cmd power` on APIs 27 to 28 came from additions to its appended Intent reference. It also emphasizes the four-citation limit and excludes unchanged lines from classification evidence.

## Prompt 13 follow-up

Flash without thinking classified the same four problem histories and three control histories selected before seeing the replies. The seven requests contained 37 diffs. Six histories passed validation. `sort` and `logcat` recovered their previously rejected responses. `egrep` still failed because one decision supplied five citations. All four reviewed transitions in the `am`, `wm`, and `cmd package` controls matched. Across all valid replies, five of eight scored labels matched exactly, one missed the subtype, and two falsely split equivalent help (`logcat` and `cmd power`). The follow-up used 76,087 input tokens and 4,408 output tokens, equivalent to 0.01406 USD at valley rates or 0.02812 USD at peak rates. These results support staging reviewed replays for comparison. Broad automatic publication remains pending.

The Windows PowerShell 5.1 smoke test separately repeated the original notification request using the environment key and the portable HTTP and schema-validation paths. The reply passed all six comparisons and returned `post --help` for API 29. Replaying the same saved response in Windows PowerShell 5.1 and PowerShell 7.6 produced the same six staged help files and the same publication cache key.

## Prompt 14 follow-up

Version 14 asks the classifier to read verified implementation evidence before deciding if a newly visible option applies to the command or already worked at the older API. It also asks for one decisive citation first. The trial reran `cmd power`, `logcat`, and `egrep`, with `wm` as a control. The `cmd power` and `logcat` requests included clearer AOSP facts about the Intent appendix and the older timezone support. The reviewed labels stayed in the local answer key.

Flash without thinking classified the previously false split in `cmd power` correctly. The other reviewed `cmd power` transition still had a subtype mismatch. The `wm` control still matched. Flash acknowledged prior timezone support in `logcat` but still returned a substantive label. The `egrep` reply stayed within four citations and failed because it cited an unchanged line as classification evidence. The thinking retry validated all five `egrep` comparisons and matched its reviewed label. The `logcat` retry exhausted its 8,192-token output budget on reasoning and returned no usable JSON. The six calls were equivalent to 0.01894 USD at valley rates or 0.03789 USD at peak rates.

A separate staging run replayed the earlier false splits against the verified publication inputs. Both source-reviewed labels took precedence. The staged pages kept API 27 and 28 together for `cmd power` and API 33 and 34 together for `logcat`. Both runs hit the cache on replay. The reference already contains those groups.

## Integrated processing smoke test

The documented [DeepSeek workflow](../../README.md#process-saved-help-with-deepseek) planned the complete `cmd notification` and `cmd role` histories in PowerShell 5.1 and 7.6 with identical request IDs. Flash accepted both live requests. Local validation accepted all ten classifications and the notification `post --help` candidate on API 29. The processor staged ten help pages and recorded zero pending comparisons. The reported usage corresponds to 0.00347 USD at peak rates.

Both engines reused the complete provider responses and the staged snapshot with zero additional sends. A budget test rejected an uncached request before sending, and an invalid saved reply left four comparisons pending. The smoke test staged its output under the ignored data directory.
