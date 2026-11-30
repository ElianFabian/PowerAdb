# Independent review of selected classifications

Review only diffs without `contextOnly: true`. Use every other diff in the history as context. Return one classification for each selected diff and an empty `subcommandsWithHelp` array. These scope instructions take precedence over the classification prompt's output instructions.

First decide whether the help should be grouped or split. Then choose the exact label. Check whether an option first appeared in the help after it already worked, whether an older invocation retained its behavior, and whether a shared reference actually applies to the command being reviewed. Treat whitespace, build-dependent literals, and shared help separately from interface changes.

Use `reviewBasis: DIFF` when the text establishes the decision and `reviewBasis: VERIFIED_SOURCE` when a supplied implementation fact resolves it. If an implementation fact is still needed, use `reviewBasis: MISSING_EVIDENCE`, `label: null`, and `needsReview: true`. In the evidence sentence, state the exact previous invocation, option, default, or behavior to check and which API needs verification. The evidence sentence must refer to the submitted data.
