#Requires -Version 5.1
# Exercise native probe output independently of the current per-API metadata.
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../scripts/AdbHelp.Generation.psm1') -Force -WarningAction SilentlyContinue
$cases = Get-Content (Join-Path $PSScriptRoot 'fixtures/pending-format-controls.json') -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($case in $cases) {
    $key = $case.arguments[0..1] -join ' '
    $capture = [pscustomobject]@{
        output = $case.output
        exitCode = $case.exitCode
        localError = ''
        timedOut = $false
        incomplete = $false
        stopReason = 'COMPLETED'
    }
    $assessment = Get-AdbGenerationAssessment -Capture $capture -CommandKey $key -ApiMajor $case.api
    if ($assessment.hasHelp -ne $case.expectedHelp -or
        ($assessment.normalizedText.Length -gt 0) -ne $case.expectedHelp) {
        throw "Unexpected help detection on API $($case.api) for $($case.arguments -join ' ')."
    }
}
"Passed $($cases.Count) native help-format checks."

$registry = Get-Content (Join-Path $PSScriptRoot '../config/AdbGenerationRules.json') -Raw | ConvertFrom-Json
$rule = $registry.commands | Where-Object key -eq 'shell echo'
foreach ($scenario in @('literal','silent','repeated-long-flag','partial','error','real-help')) {
    $runner = {
        param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions)
        $output = if ($Arguments.Count -eq 2) { "`n" } else { $Arguments[-1] + "`n" }
        $capture = [pscustomobject]@{output=$output;exitCode=0;timedOut=$false;incomplete=$false;stopReason='COMPLETED';localError=''}
        if ($Arguments[-1] -ceq '-h') {
            switch ($scenario) {
                silent { $capture.output = '' }
                repeated-long-flag { $capture.output = "--help`n" }
                partial { $capture.incomplete = $true; $capture.stopReason = 'OUTPUT_LIMIT' }
                error { $capture.localError = 'transport failed' }
                real-help { $capture.output = "Usage: echo [OPTION] [STRING]`n" }
            }
        }
        return $capture
    }
    $result = Invoke-AdbGenerationEntry -Rule $rule -SerialNumber fixture -ApiLevel 19 -DiscoveryOptions $registry.bareDiscovery -Runner $runner -RefreshDiscovery
    $expected = switch ($scenario) { literal { 'VALID_NO_HELP' } real-help { 'VALID' } partial { 'EXECUTION_FAILED' } default { 'UNRESOLVED' } }
    if ($result.status -ne $expected -or $result.attempts.Count -ne 3) { throw "Unexpected echo decision for $scenario." }
}
"Passed six command-level short-help checks."

$rule = $registry.commands | Where-Object key -eq 'shell false'
foreach ($scenario in @('remote-false','client-exit-only','wrong-remote-status','help')) {
    $runner = {
        param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions)
        $output = ''
        if ($Arguments[1] -ceq 'sh') {
            $output = switch ($scenario) {
                remote-false { "false=1`n" }
                wrong-remote-status { "false=0`n" }
                help { throw 'A successful help probe must bypass the control.' }
                default { '' }
            }
        } elseif ($scenario -eq 'help' -and $Arguments[-1] -ceq '-h') {
            $output = "Usage: false [OPTION]`n"
        }
        [pscustomobject]@{output=$output;exitCode=0;timedOut=$false;incomplete=$false;stopReason='COMPLETED';localError=''}
    }
    $result = Invoke-AdbGenerationEntry -Rule $rule -SerialNumber fixture -ApiLevel 19 -DiscoveryOptions $registry.bareDiscovery -Runner $runner -RefreshDiscovery
    $expected = switch ($scenario) { remote-false { 'VALID_NO_HELP' } help { 'VALID' } default { 'UNRESOLVED' } }
    if ($result.status -ne $expected) { throw "Unexpected silent runtime decision for $scenario." }
}
"Passed four remote exit status checks."
