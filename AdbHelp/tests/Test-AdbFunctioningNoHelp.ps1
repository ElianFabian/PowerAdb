#Requires -Version 5.1
# Offline native replay and negative cases for runtime evidence with exhausted help probes.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../scripts/AdbHelp.Generation.psm1') -Force -WarningAction SilentlyContinue
$checks = 0
function Assert-Functioning {
    param([bool]$Condition,[string]$Message)
    if (-not $Condition) { throw $Message }
    $script:checks++
}
$fixtures = Get-Content (Join-Path $PSScriptRoot 'fixtures/functioning-no-help-native.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$rules = Get-Content (Join-Path $PSScriptRoot '../config/AdbGenerationRules.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$temp = Join-Path $PSScriptRoot ('PowerAdb-functioning-test-'+[guid]::NewGuid().ToString('N'))
try {
    foreach ($case in $fixtures.cases) {
        $rule = $rules.commands | Where-Object key -eq $case.command
        $script:mode = 'NATIVE'
        $runner = {
            param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions)
            $original = @($case.attempts | Where-Object { ($_.arguments -join "`0") -ceq ($Arguments -join "`0") }) | Select-Object -First 1
            if ($null -eq $original) { throw 'An uncaptured invocation was requested.' }
            $capture = $original.capture | ConvertTo-Json -Depth 30 | ConvertFrom-Json
            $bare = ($Arguments -join ' ') -ceq $case.command
            if ($bare) {
                switch ($script:mode) {
                    EMPTY_BARE { $capture.output='';$capture.incomplete=$false;$capture.stopReason='COMPLETED';$capture.exitCode=0 }
                    NO_EVIDENCE { $capture.output='opaque runtime text';$capture.incomplete=$false;$capture.stopReason='COMPLETED';$capture.exitCode=0 }
                    HEADER_ONLY_BARE { $capture.output=($capture.output -split '\r+\n')[0]+"`n";$capture.incomplete=$false;$capture.stopReason='COMPLETED';$capture.exitCode=0 }
                    BARE_ERROR { $capture.output += "`nError: unexpected runtime failure`n" }
                    BARE_TIMEOUT { $capture.incomplete=$true;$capture.timedOut=$true;$capture.stopReason='TIMEOUT' }
                    OUTPUT_LIMIT { $capture.incomplete=$true;$capture.stopReason='OUTPUT_LIMIT' }
                    UNKNOWN_SAMPLE { $capture.incomplete=$true;$capture.stopReason='SAMPLE_UNKNOWN' }
                }
            } else {
                switch ($script:mode) {
                    HELP_TIMEOUT { $capture.incomplete=$true;$capture.timedOut=$true;$capture.stopReason='TIMEOUT' }
                    HELP_PARTIAL { $capture.incomplete=$true;$capture.stopReason='SAMPLE_UNKNOWN' }
                    HELP_UNKNOWN { $capture.output='an unknown response' }
                    HELP_EXTRA_ERROR { $capture.output += "`nError: unexpected failure`n" }
                    HELP_EMPTY_NONZERO { $capture.output='';$capture.localError='';$capture.exitCode=1 }
                    REAL_HELP { $capture.output="Usage: tool [OPTIONS]`n";$capture.localError='';$capture.exitCode=0 }
                }
            }
            return $capture
        }
        $parameters = @{SerialNumber='saved-native';ApiLevel=$case.apiLevel;Rule=$rule;Runner=$runner;DiscoveryOptions=$rules.bareDiscovery;RefreshDiscovery=$true}
        $result = Invoke-AdbGenerationEntry @parameters
        Assert-Functioning ($result.status -eq 'VALID_NO_HELP' -and $result.hasHelp -eq $false -and $result.normalizedText.Length -eq 0) "Runtime output and completed non-help queries must classify $($case.apiLevel) $($case.command)."
        Assert-Functioning ($result.noHelpEvidence.functioningEvidence -eq $rule.functionalityEvidence -and $result.noHelpEvidence.checkedSwitches.Count -eq 1 -and $result.noHelpEvidence.functioningAttempt -eq 0 -and $result.noHelpEvidence.probeOutcomes.Count -eq 1) 'Functioning evidence and the exact checked help mechanism must be recorded.'
        Assert-Functioning ($result.noHelpEvidence.sampleMayBePartial -eq ($case.command -eq 'shell ps')) 'Intentional process sampling must be distinguished from complete directory output.'
        $expectedOutcome = if ($case.apiLevel -eq '19' -and $case.command -eq 'shell ps') { 'HEADER_WITHOUT_RECORDS' } else { 'ARGUMENT_REJECTED' }
        Assert-Functioning ($result.noHelpEvidence.probeOutcomes[0].evidence -eq $expectedOutcome) 'A header-only help response is a negative help observation, not functioning proof.'
        $caseRoot = Join-Path $temp ($case.apiLevel+'-'+($case.command -replace ' ','-'))
        $saved = Save-AdbGenerationResult -Root $caseRoot -ApiLevel $case.apiLevel -AvdName fixture -BuildFingerprint fixture -RulesHash fixture -Result $result
        Assert-Functioning ((Get-Item -LiteralPath (Join-Path $caseRoot ('.raw-adb-help/'+$case.apiLevel+'/'+$saved.document))).Length -eq 0 -and $saved.noHelpEvidence.policy -eq 'FUNCTIONING_COMMAND_HELP_EXHAUSTED') 'No-help documents must contain zero bytes and retain their policy evidence.'
        foreach ($mode in @('EMPTY_BARE','NO_EVIDENCE','HEADER_ONLY_BARE','BARE_ERROR','BARE_TIMEOUT','OUTPUT_LIMIT','UNKNOWN_SAMPLE','HELP_TIMEOUT','HELP_PARTIAL','HELP_UNKNOWN','HELP_EXTRA_ERROR','HELP_EMPTY_NONZERO','REAL_HELP')) {
            $script:mode = $mode
            $negative = Invoke-AdbGenerationEntry @parameters
            if ($mode -eq 'REAL_HELP') {
                Assert-Functioning ($negative.status -eq 'VALID' -and $negative.hasHelp) 'Actual help must override the no-help policy.'
            } else {
                Assert-Functioning ($negative.status -ne 'VALID_NO_HELP') "No-help falsely accepted $mode for $($case.apiLevel) $($case.command)."
            }
        }
    }
    $directory = Get-AdbGenerationAssessment -CommandKey 'shell ls' -Capture ([pscustomobject]@{output="acct`ncache`nsystem`n";localError='';exitCode=0;incomplete=$false;timedOut=$false})
    Assert-Functioning ($directory.contentKind -eq 'DATA' -and -not $directory.hasHelp) 'A coherent ls file listing is runtime data.'
    $generic = Get-AdbGenerationAssessment -CommandKey 'shell unknown' -Capture ([pscustomobject]@{output="acct`ncache`nsystem`n";localError='';exitCode=0;incomplete=$false;timedOut=$false})
    Assert-Functioning ($generic.contentKind -eq 'UNKNOWN') 'The file-list signature must not classify arbitrary word lists from unrelated commands.'

    $sleepRule = $rules.commands | Where-Object key -eq 'shell sleep'
    $lastControlApi = [int]$sleepRule.executionControl.maxApi
    foreach ($scenario in 'confirmed','unexpected-help-response','control-failed','outside-api') {
        $script:controlCalls = 0
        $runner = {
            param($SerialNumber, $Arguments, $TimeoutSec, $CaptureOptions)
            $output = ''
            $exitCode = 0
            if ($Arguments[-1] -eq '--help') {
                $output = if ($scenario -eq 'unexpected-help-response') { 'Unrecognized response' }
                    else { "/system/bin/sh: sleep: syntax error: Invalid argument '--help'" }
            } elseif ($Arguments[1] -eq 'sh') {
                $script:controlCalls++
                $output = 'sleep_exit=0'
                if ($scenario -eq 'control-failed') { $exitCode = 1 }
            }
            [pscustomobject]@{ output=$output; localError=''; exitCode=$exitCode; timedOut=$false; incomplete=$false; stopReason='COMPLETED' }
        }
        $api = if ($scenario -eq 'outside-api') { [string]($lastControlApi + 1) } else { [string]$lastControlApi }
        $probe = Invoke-AdbGenerationEntry -SerialNumber fixture -ApiLevel $api -Rule $sleepRule -Runner $runner -DiscoveryOptions $rules.bareDiscovery
        $didRun = $scenario -in 'confirmed','control-failed'
        Assert-Functioning (($script:controlCalls -eq [int]$didRun) -and
            (($probe.status -eq 'VALID_NO_HELP') -eq ($scenario -eq 'confirmed'))) "Unexpected runtime-control decision for $scenario."
    }
} finally {
    $resolved = [IO.Path]::GetFullPath($temp)
    $workspace = [IO.Path]::GetFullPath($PSScriptRoot)+[IO.Path]::DirectorySeparatorChar
    if ($resolved.StartsWith($workspace,[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $resolved -Leaf) -like 'PowerAdb-functioning-test-*' -and (Test-Path -LiteralPath $resolved)) { Remove-Item -LiteralPath $resolved -Recurse -Force }
}
"$checks functioning-no-help checks passed. No adb or emulator was invoked."
