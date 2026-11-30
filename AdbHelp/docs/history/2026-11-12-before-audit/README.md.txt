# adb Help Reference for PowerAdb

For the current generation design, heuristics and manual pilot review, read [GENERATION_SPEC.md](GENERATION_SPEC.md). The prepared exporter now defaults to planning only; it invokes device tools only with `-Execute`. Its functions live in `AdbHelp.Generation.psm1`, separately from the historical processing helpers. The generation sections below describe earlier iterations and are superseded by that specification.

The [reduced live pilot review](GENERATION_PILOT_REVIEW.md) records the 28 cases executed on APIs 19, 24 and 35, the resulting help documents, corrections and remaining discovery review.

The current [sampled discovery review](SAMPLED_DISCOVERY_REVIEW.md) includes automatic bare discovery, JSON decision caching, per-API coverage tables, the 123-case validation, and a warm rerun with zero new help queries. The specification distinguishes incomplete sampled decisions from complete help and confirmed empty documents.

This folder contains collected adb help output from different Android and adb versions across API levels 16 through 37.1. It serves as an authoritative reference when adding new PowerAdb commands, updating existing ones, or checking how adb behavior changed across API levels.

## What this folder contains

- Help text for adb commands and subcommands (`shell/am`, `shell/pm`, `shell/cmd`, `shell/svc`, `shell/toybox`, and more)
- Intent Specification reference files extracted from `shell/am` (`specs/intent/`)
- Dynamic list of all discovered shell binaries (`shell/!shell binaries <range>.txt`)
- Special running services inventory dumps for dumpsys (`shell/dumpsys/!dumpsys <range>.txt`)
- Structured key-value dumps for `getprop` (`shell/getprop/props/`) and `settings` (`shell/settings/settings/<namespace>/`)
- Version-specific reference files grouped by command family inside `AdbHelp/commands/shell/` and `AdbHelp/commands/emu/`
- Automated metadata JSON (`.raw-adb-help/AdbHelpMetadata.json`) tracking status, switches, subcommands, and subcommands supporting `--help` flags (`SubcommandsWithHelp`)

## Note on `exec-out`

`exec-out` is an adb transport mode for raw binary stdout from shell commands (available since API 21+). Because `exec-out` commands run the same underlying shell binaries as `adb shell` without stdout terminal transformations, PowerAdb references focus on `shell/` and `emu/` commands, and `exec-out` is not generated as a separate folder.

## Why it exists

adb help output is not always consistent across Android versions. Some changes are cosmetic, but others affect syntax, available option flags, subcommands, or default parameter types. This collection helps avoid guessing and makes it easier to keep PowerAdb aligned with real adb behavior across all Android releases.

## Directory Structure and Naming Conventions

Reference documentation files follow the naming convention:
`<prefix> <min-api>[-<max-api>][symbol].txt`

```
AdbHelp/
└── commands/
    ├── emu/
    │   ├── kill/
    │   └── ...
    ├── shell/
    │   ├── !shell binaries 16-37.1.txt
    │   ├── am/
    │   ├── pm/
    │   ├── cmd/
    │   │   ├── notification 30-34.txt
    │   │   └── ...
    │   ├── svc/
    │   │   ├── svc 16-23.txt
    │   │   └── subcommands/
    │   │       ├── bluetooth 27-29.txt
    │   │       └── ...
    │   ├── toybox/
    │   │   ├── toybox 16-22.txt
    │   │   └── subcommands/
    │   │       ├── ls 23-37.1.txt
    │   │       └── ...
    │   ├── dumpsys/
    │   │   ├── !dumpsys 16-23.txt
    │   │   ├── dumpsys 16-23!.txt
    │   │   └── dumpsys 24-37.1.txt
    │   ├── getprop/
    │   │   ├── getprop 16-22.txt
    │   │   └── props/
    │   │       └── props getprop 16-37.1.txt
    │   └── settings/
    │       ├── settings 16-37.1!.txt
    │       └── settings/
    │           ├── global/
    │           ├── secure/
    │           └── system/
    └── specs/
        └── intent/
            └── intent 29-32.txt
```

### Status Symbols Legend

- **`!` (No Built-in Help Switch)**: The command works and executes successfully, but lacks a built-in `--help` flag or usage summary banner (e.g. legacy `dumpsys` on API 16–23 dumps raw running services). Prepends a `# Command works, but lacks a built-in help switch...` header notice.
- **`~` (Missing Implementation / Error)**: The service exists or command is registered, but it throws an execution error, exception, command binary not found (`/system/bin/sh: <cmd>: not found`), or returns `"No shell command implementation."`
- **`$` (Discontinued)**: The command was supported on earlier Android versions, but has been discontinued or removed in higher API releases.

## AI Automation & Document Processing

Reference documentation is generated automatically using local AI LLM automation (`qwen2.5:14b` via Ollama):

1. **Native Git Diff Evaluation**:
   - Computes native `git diff` deltas between consecutive API levels for every command.
2. **Batched AI Classification**:
   - The raw Git diff is evaluated by the local AI model per command batch into exact categories:
     - **Non-Significant Changes (`SAME-*`)**: Line reordering (`SAME-REORDERING`), typo fixes / cosmetic rephrasing / symlink path simplifications (`SAME-TYPO_FIX`), and blank space / indentation changes (`SAME-BLANK_SPACE`). These are automatically merged into single API ranges, **always selecting the text from the latest API level (`max_api`)**.
     - **Significant Changes (`DIFFERENT-*`)**: New features added (`DIFFERENT-FEATURE_ADDED`), features removed (`DIFFERENT-FEATURE_REMOVED`), features/default parameter values updated (`DIFFERENT-FEATURE_UPDATED`), or multiple non-contiguous changes (`DIFFERENT-MISCELLANEOUS`). These are separated into distinct version ranges.
3. **AI Subcommand Help Switch Detection**:
   - Automatically detects subcommands supporting `--help` switches (e.g., `cmd notification post [--help | flags]`) and records them in `"SubcommandsWithHelp"`.
4. **Git-Tracked Persistent Caching**:
   - AI classifications, command execution statuses, and subcommand metadata are cached in **`AdbHelp/AdbHelpAiCache.json`** (tracked in Git) for 100% deterministic, reproducible, and instant subsequent processing runs.

## How to use it

1. Find the command family you need inside `commands/shell/` or `commands/emu/`.
2. Open the matching reference file for the relevant API level or version range.
3. Compare version ranges when implementing a new PowerAdb function or verifying whether an existing command should be updated.
