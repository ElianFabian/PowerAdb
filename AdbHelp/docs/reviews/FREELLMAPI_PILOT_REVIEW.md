# FreeLLMAPI classifier pilot

November 25, 2026. The pilot sent 14 full command histories containing 85 diffs to explicitly selected models through the user's local proxy. The local answer key holds 16 reviewed labels and the verified API 29 `cmd notification post --help` candidate. The requests include factual source context where it is necessary for the comparison. The answer labels stay in the local key.

The runner checks the reported model and upstream route before applying the normal response validator. It sends the same request to each model and keeps the transport status separate from validation and classification results. Only the reviewed subset is scored for semantic agreement. Extra child-help candidates outside the answer key require their own review.

## Results with the original timeout

| Route | Valid histories | Invalid replies | Transport failures |
| --- | ---: | ---: | --- |
| GPT-5.6 Luna via ElectronHub | 7 / 14 | 5 | Two requests timed out at 55 seconds |
| GPT-OSS 120B via Groq | 2 / 14 | 1 | Ten quota or cooldown errors and one history over the route's prompt limit |

Luna covered eight reviewed labels in its valid replies. Three matched exactly, three had a different subtype, one split equivalent help, and one requested review. Its valid replies had zero false merges in the eight scored comparisons. The verified notification child could not be scored on the initial pass because its request timed out. GPT-OSS covered two reviewed labels in valid replies, with one exact match and one subtype mismatch. The subset sizes prevent a like-for-like accuracy ranking.

Gemini 3.8 Flash and Qwen 3.8 27B each timed out on their smoke test. Gemini 3.7 Flash returned an upstream high-demand error. The GLM 5.3 route required provider consent. Those calls yielded no classification scores.

One retry of `cmd notification` with a longer client timeout returned in 49.8 seconds. Luna identified the expected `post --help` candidate on API 29. The response failed validation because a child-help citation was absent from the cited diff. The retry therefore left the number of validated histories unchanged. [First-pass Luna report](../../.raw-adb-help/model-pilot/results/gpt-5.6-luna/report.first-pass.json) · [Notification retry](../../.raw-adb-help/model-pilot/results/gpt-5.6-luna/report.json)

The main validation failure was in copied evidence. Some models inserted a space after a Git diff prefix, dropped the prefix, or returned a fragment of a changed line. The validator rejected these responses.

## Numbered evidence trial

The follow-up used the same 14 blind histories and the same classification labels. It numbered the hunk lines within each diff. The model returned `evidenceLineIds` for classifications and `evidenceLineId` for child-help candidates. The local adapter checked the response schema, resolved each ID to the original line, and passed the result to the regular classifier validator. This preserved the existing response contract for downstream processing. Numbering increased the total serialized request size from 223,959 to 230,334 bytes (+2.8%). The byte count measures the request files.

The first numbered pass used three workers and the same 55-second per-request timeout. It produced four valid histories containing 20 diffs and four reviewed labels, all exact matches. Luna previously failed to copy a citation in `egrep`. Its numbered reply passed, and the reviewed label matched. Both formats passed for `df` and `ip tunnel`, the two histories with valid answers in both first passes. The `df` label improved from a subtype mismatch to an exact match. The `ip tunnel` label matched in both. The revised `cat` reply cited an unchanged context line for a classification and failed validation. Nine numbered requests returned HTTP 429 with the provider reporting a cooldown. [Numbered first-pass report](../../.raw-adb-help/model-pilot/line-ids/results/gpt-5.6-luna/report.first-pass.json)

All nine requests still returned HTTP 429 when retried serially after the advertised cooldown. The upstream error on the first retry reported exhaustion of the free plan's monthly OpenAI token allowance. The numbered trial therefore has four scored classifications out of 16 and no observed response for the expected notification child. Those results support retaining numbered evidence as a pilot format and leave the overall acceptance and classification comparison open. [Retry transport for notification](../../.raw-adb-help/model-pilot/line-ids/results/gpt-5.6-luna/cmd-notification.transport.json) · [Final numbered report](../../.raw-adb-help/model-pilot/line-ids/results/gpt-5.6-luna/report.json)

The local pilot folder contains the requests, the answer key, each reply, and its transport report. It is outside the publication cache. [Local pilot artifacts](../../.raw-adb-help/model-pilot/) · [Cache retention recommendations](../METADATA_POLICY.md#what-to-version)
