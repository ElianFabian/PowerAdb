#Requires -Version 5.1
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../scripts/AdbHelp.DeterministicDiff.psm1')
$old = 'Toybox 0.8.6-android multicall binary: https://landley.net/toybox (see toybox --help)'
$new = 'Toybox 0.8.9-android multicall binary (see toybox --help)'
$cases = @(
    @{ name = 'banner and blank'; lines = @('-' + $old; '+' + $new; '+'); label = 'SAME-MISCELLANEOUS' },
    @{ name = 'blank only'; lines = @('-', '+   '); label = 'SAME-BLANK_SPACE' },
    @{ name = 'new switch'; lines = @('-' + $old; '+' + $new; '+  --mode <value>'); label = $null },
    @{ name = 'different URL'; lines = @('-' + $old; '+Toybox 0.8.9-android multicall binary (see https://elsewhere.example/toybox)'); label = $null },
    @{ name = 'potential help invocation'; lines = @('-' + $old; '+' + $new; ' run child --help for usage'); label = $null },
    @{ name = 'line wrapping'; lines = @('-Print only matching lines.', '+Print only', '+matching lines.'); label = $null },
    @{ name = 'unchanged context'; lines = @(' No changes.'); label = $null }
)
foreach ($case in $cases) {
    $hunks = (@('@@ -1,3 +1,3 @@') + $case.lines) -join "`n"
    $decision = Get-AdbHelpDeterministicDecision -Hunks $hunks
    if ($decision.label -cne $case.label) { throw "Unexpected decision for '$($case.name)': $($decision.label)" }
}
"$($cases.Count) deterministic diff checks passed."
