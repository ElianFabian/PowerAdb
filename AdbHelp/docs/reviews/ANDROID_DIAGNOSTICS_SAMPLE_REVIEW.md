# Android diagnostics help sample

The November 26, 2026 pilot tested 15 previously unverified Android shell command names across 12 installed emulator API levels. Each command was tested on three APIs where its name appeared in the saved inventory. The pilot covered top-level help. The API pairs below describe the tested builds and can span untested releases.

| Metric | Initial generation | After offline replay |
| --- | ---: | ---: |
| Command/API cases | 45 | 45 |
| Nonempty help documents | 33 (73.3%) | 39 (86.7%) |
| Listed name, invocation returned `not found` | 4 | 6 |
| Other `NOT_FOUND` | 2 | 0 |
| Execution failures | 3 | 0 |
| Unresolved | 3 | 0 |

| Shell command | Tested APIs | Final result on all three |
| --- | --- | --- |
| `aapt` | 19, 21, 22 | Help |
| `abx` | 31, 34, 37.1 | Help with diagnostics |
| `atrace` | 16, 27, 37.1 | Help |
| `bootstat` | 24, 31, 37.1 | `LISTED_NOT_FOUND` |
| `bugreportz` | 24, 31, 37.1 | Help |
| `dexdiag` | 26, 27, 29 | Help |
| `dexdump` | 16, 23, 29 | Help with diagnostics |
| `dexlist` | 24, 27, 29 | Help with diagnostics |
| `idmap2` | 29, 34, 37.1 | `LISTED_NOT_FOUND` |
| `lpdump` | 29, 34, 37.1 | Help |
| `lshal` | 26, 31, 37.1 | Help |
| `oatdump` | 19, 24, 29 | Help, with diagnostics on API 19 |
| `simpleperf` | 23, 31, 37.1 | Help |
| `unwind_info` | 29, 31, 34 | Help |
| `unwind_symbols` | 29, 31, 34 | Help |

## Generation findings

- Bare `dexlist` printed its synopsis after reporting a missing input file. Replay kept the existing synopsis rule and handled the tag-first Android log prefix observed on API 29. [ART implementation](https://android.googlesource.com/platform/art/+/002aca7141e7baf488b02f330b307f059c47a84d/dexlist/dexlist.cc)
- `abx --help` exited with an unsupported-conversion exception and printed usage for both converter names. Replay accepted the usage only when it found both alias synopses after that specific exception. The result records the switch as rejected and retains the usable help. [AOSP ABX implementation](https://android.googlesource.com/platform/frameworks/base/+/1ef4cb315291/cmds/abx/src/com/android/commands/abx/Abx.java)
- The typed inventory from the same build supplied exact file-name evidence for `bootstat` on API 24 and `idmap2` on API 29. The other four cases already had usable live listing evidence. All six invocations returned `not found` and have zero-byte raw documents. Their metadata remains available for later review.
- The pilot used only `bugreportz -h`, which returns before collecting a report. [AOSP bugreportz change](https://android.googlesource.com/platform/frameworks/native/+/d65a388e1b426afb1a4e4c5dd9b47c605ed26b96%5E2..d65a388e1b426afb1a4e4c5dd9b47c605ed26b96/)

Verification matched all 48 saved command probes to the 12 completed emulator logs, verified each capture and document hash, and checked both typed inventory references against the original inventory. Every selected command probe completed within its time and output limits. Both Windows PowerShell 5.1 and PowerShell 7 passed the 173 generation checks and 22 listing checks. [Emulator logs](../../.raw-adb-help/android-diagnostics-15/.raw-adb-help/runs/) · [Capture metadata](../../.raw-adb-help/android-diagnostics-15/metadata/)

## Processing review

Ten diffs were classified from the full sampled histories, yielding six additions and four updates. Each decision is keyed by the exact diff ID. The `oatdump` API 24 to 29 comparison is additive because both tool revisions derive the displayed instruction-set default from the runtime architecture. [Reviewed decisions](../../references/AdbHelpReviewEvidence.json) · [Earlier AOSP usage](https://android.googlesource.com/platform/art/+/d44f1a6/oatdump/oatdump.cc) · [AOSP shared usage](https://android.googlesource.com/platform/art/+/dbf5b49e57733788d33b83865911b73761560501/cmdline/cmdline.h)

The pilot produced 37 staged help documents across 13 commands. The staging manifest records all 45 observations and zero pending classifications. An end-to-end run exposed a Windows PowerShell 5.1 grouping issue that combined unrelated commands at the same API. After the fix, Windows PowerShell 5.1 and PowerShell 7 produced identical document bytes, observation rows, and classification decisions. Each edition reused its own manifest on a second pass. Processing used local review and stored the new documents in staging. [PowerShell 7 manifest](../../.raw-adb-help/android-diagnostics-15/staged/35453c5f95819871637ec49f089aad383339df78b77c16f4bca9f72625c3d8b0/manifest.json) · [Windows PowerShell 5.1 manifest](../../.raw-adb-help/android-diagnostics-15/staged/0017f8cc1959eb781f2cb3877959254c43aacfa674a41db85f0ca1bc72982c6b/manifest.json)

To repeat processing from the saved captures, run this from the repository root. This uses local files and requires no emulator.

```powershell
$root = Join-Path $PWD 'AdbHelp/.raw-adb-help/android-diagnostics-15'
$selection = Get-Content (Join-Path $root 'selection.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$options = @{
    SourceRoot = $root
    PreviewDirectory = Join-Path $root 'preview'
    Command = @($selection.PSObject.Properties.Name | ForEach-Object { "shell $_" })
    OutputDirectory = Join-Path $root 'staged'
}
$result = & './AdbHelp/scripts/Invoke-AdbHelpProcessing.ps1' @options
$result
Invoke-Item (Split-Path -Parent $result.manifest)
```
