#Requires -Version 5.1
# Offline regression checks: no adb or emulator is invoked.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../scripts/AdbHelp.Generation.psm1') -Force -WarningAction SilentlyContinue
$script:checks = 0
function Assert-Generation {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw $Message }
    $script:checks++
}
function New-Capture {
    param([string]$Output = '', [string]$LocalError = '', [int]$ExitCode = 0, [bool]$TimedOut = $false)
    [pscustomobject]@{ output = $Output; localError = $LocalError; exitCode = $ExitCode; timedOut = $TimedOut; incomplete = $false; durationMs = 0 }
}
$builtin = "/system/bin/sh: ulimit: --: unknown option`n/system/bin/sh: ulimit: usage: ulimit [-acdefHilmnpqrSstv] [value]`n"
$builtinHelp = Get-AdbGenerationAssessment -Capture (New-Capture $builtin -ExitCode 1) -CommandKey 'shell ulimit'
Assert-Generation ($builtinHelp.status -ceq 'VALID_WITH_DIAGNOSTICS' -and $builtinHelp.switchAccepted -eq $false -and
    $builtinHelp.normalizedText -ceq "usage: ulimit [-acdefHilmnpqrSstv] [value]`n" -and
    $builtinHelp.diagnostics[0].text -ceq '/system/bin/sh: ulimit: --: unknown option') 'Accept a shell-prefixed usage message alongside its matching rejected option.'
$wrongBuiltin = Get-AdbGenerationAssessment -Capture (New-Capture $builtin -ExitCode 1) -CommandKey 'shell uname'
Assert-Generation (!$wrongBuiltin.hasHelp) 'Do not use a shell built-in synopsis for a different command.'
$serviceOptions = "dumpsys binder_calls_stats options:`n  -a: Verbose`n  --work-source-uid <UID>: Dump binder calls from the UID`n"
$serviceHelp = Get-AdbGenerationAssessment -Capture (New-Capture $serviceOptions) -CommandKey 'shell dumpsys binder_calls_stats'
$wrongService = Get-AdbGenerationAssessment -Capture (New-Capture $serviceOptions) -CommandKey 'shell dumpsys activity'
$mixedService = Get-AdbGenerationAssessment -Capture (New-Capture ($serviceOptions + 'Sampling interval period: 1000')) -CommandKey 'shell dumpsys binder_calls_stats'
Assert-Generation ($serviceHelp.hasHelp -and !$wrongService.hasHelp -and !$mixedService.hasHelp) 'Recognize a complete options block only for the named dumpsys service.'
$dumpsysRules = (Get-Content -LiteralPath (Join-Path $PSScriptRoot '../config/AdbGenerationRules.json') -Raw -Encoding UTF8 | ConvertFrom-Json).commands |
    Where-Object key -ceq 'shell dumpsys'
$stateRule = [pscustomobject]@{
    key = 'shell dumpsys uimode'; minApi = '35'; extractor = 'Generic'; serviceOutputRule = $dumpsysRules.serviceOutputRules.'35'.uimode
    helpProbes = @($dumpsysRules.serviceHelpSwitches | ForEach-Object {
        [pscustomobject]@{ arguments = @('shell', 'dumpsys', 'uimode', $_); helpSwitch = $_ }
    })
}
$stateText = "Current UI Mode Service state:`n  mDockState=0`n"
$stateResult = Invoke-AdbGenerationEntry -Rule $stateRule -ApiLevel 35 -ExplicitHelpOnly -Runner {
    param($SerialNumber,$Arguments,$TimeoutSec)
    New-Capture $stateText
}
Assert-Generation ($stateResult.status -ceq 'VALID_NO_HELP' -and $stateResult.noHelpEvidence.policy -ceq 'VERIFIED_SERVICE_STATE' -and
    $stateResult.attempts.Count -eq 2) 'Both reviewed switches can establish known service state without help.'
$stateMismatch = Invoke-AdbGenerationEntry -Rule $stateRule -ApiLevel 35 -ExplicitHelpOnly -Runner {
    param($SerialNumber,$Arguments,$TimeoutSec)
    if ($Arguments[-1] -ceq '--help') { New-Capture 'Unrecognized output'; return }
    New-Capture $stateText
}
Assert-Generation ($stateMismatch.status -ceq 'UNRESOLVED') 'One verified state response cannot settle both switches.'
$stateRule.serviceOutputRule = $null
$unreviewedState = Invoke-AdbGenerationEntry -Rule $stateRule -ApiLevel 35 -ExplicitHelpOnly -Runner {
    param($SerialNumber,$Arguments,$TimeoutSec)
    New-Capture $stateText
}
Assert-Generation ($unreviewedState.status -ceq 'UNRESOLVED') 'Identical responses alone do not establish verified state.'
$adbRule = [pscustomobject]@{
    key = 'shell dumpsys adb'; minApi = '35'; extractor = 'Generic'; serviceOutputRule = $dumpsysRules.serviceOutputRules.'35'.adb
    helpProbes = @(foreach ($option in '-h', '--help', '') {
        $arguments = @('shell', 'dumpsys', 'adb')
        if ($option) { $arguments += $option }
        [pscustomobject]@{arguments=$arguments; helpSwitch=$option}
    })
}
$adbDumpRunner = {
    param($SerialNumber,$Arguments,$TimeoutSec)
    if ($Arguments.Count -eq 3) { New-Capture "ADB MANAGER STATE (dumpsys adb):`n"; return }
    New-Capture "Dump current ADB state`n  No commands available`n"
}
$verifiedAdb = Invoke-AdbGenerationEntry -Rule $adbRule -ApiLevel 35 -ExplicitHelpOnly -Runner $adbDumpRunner
Assert-Generation ($verifiedAdb.status -ceq 'VALID_NO_HELP' -and $verifiedAdb.noHelpEvidence.bareStateVerified) 'An unsupported help response requires a separate successful state probe.'
$adbRule.helpProbes = @($adbRule.helpProbes[0..1])
$rejectedAdb = Invoke-AdbGenerationEntry -Rule $adbRule -ApiLevel 35 -ExplicitHelpOnly -Runner $adbDumpRunner
Assert-Generation ($rejectedAdb.status -ceq 'UNRESOLVED') 'Two rejected help switches cannot establish runtime state.'
$halService = 'android.hardware.light.ILights/default'
$failedHalCapture = New-Capture "Error with service '$halService' while dumping: FAILED_TRANSACTION`n"
$failedHal = Get-AdbGenerationAssessment -Capture $failedHalCapture -CommandKey "shell dumpsys $halService"
$otherHal = Get-AdbGenerationAssessment -Capture $failedHalCapture -CommandKey 'shell dumpsys android.hardware.power.IPower/default'
Assert-Generation ($failedHal.status -ceq 'EXECUTION_FAILED' -and 'TRANSPORT_ERROR' -cin $failedHal.diagnostics.kind -and
    $otherHal.status -ceq 'UNRESOLVED') 'Binder errors are execution failures only for the named dumpsys service.'
$dockRule = [pscustomobject]@{
    key = 'shell dumpsys DockObserver'; minApi = '35'; extractor = 'Generic'; serviceOutputRule = $dumpsysRules.serviceOutputRules.'35'.DockObserver
    helpProbes = @([pscustomobject]@{ arguments = @('shell', 'dumpsys', 'DockObserver', '-h'); helpSwitch = '-h' })
}
$dockHelp = Invoke-AdbGenerationEntry -Rule $dockRule -ApiLevel 35 -ExplicitHelpOnly -Runner {
    param($SerialNumber,$Arguments,$TimeoutSec)
    New-Capture "Dump current dock state, or:`n  set state <value>`n  reset`n"
}
Assert-Generation ($dockHelp.status -ceq 'VALID' -and $dockHelp.hasHelp -and $dockHelp.switchAccepted -eq $false) 'Known dispatcher fallback can provide help without accepting the switch.'
$legacyBu = " backup [-user USER_ID] [-f FILE]`n     write an archive of the device's data to FILE`n restore [-user USER_ID] FILE       restore device contents from FILE`n"
$newBu = "WARNING: bu is deprecated and may be removed in a future release`n`nUsage: bu <command> [options]`n"
$legacyBuHelp = Get-AdbGenerationAssessment -Capture (New-Capture -LocalError $legacyBu) -CommandKey 'shell bu'
$newBuHelp = Get-AdbGenerationAssessment -Capture (New-Capture -LocalError $newBu) -CommandKey 'shell bu'
$truncatedBu = Get-AdbGenerationAssessment -Capture (New-Capture -LocalError ($legacyBu.Split("`n")[0])) -CommandKey 'shell bu'
Assert-Generation ($legacyBuHelp.status -ceq 'VALID' -and $newBuHelp.status -ceq 'VALID_WITH_DIAGNOSTICS' -and
    $newBuHelp.diagnostics[0].removed -and !$truncatedBu.hasHelp) 'Backup help supports both the legacy synopsis and a known deprecation notice.'
$incidentUsage = "usage: incident_helper -s SECTION`n"
$incidentHelp = Get-AdbGenerationAssessment -Capture (New-Capture $incidentUsage -LocalError 'Start incident_helper...') -CommandKey 'shell incident_helper'
Assert-Generation ($incidentHelp.status -ceq 'VALID_WITH_DIAGNOSTICS' -and
    $incidentHelp.normalizedText -ceq $incidentUsage -and $incidentHelp.diagnostics[0].removed) 'Keep the incident helper startup notice in diagnostics.'
$incidentCapture = Invoke-AdbGenerationCommand -CommandKey 'shell incident_helper' -ApiMajor 36 -SplitShellStreams -Probes @(
    [pscustomobject]@{arguments=@('shell','incident_helper','-h');helpSwitch='-h'}
) -Runner {
    param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions)
    $capture = New-Capture $incidentUsage -LocalError 'Start incident_helper...'
    $capture | Add-Member -NotePropertyName splitShellStreams -NotePropertyValue $CaptureOptions.SplitShellStreams -PassThru
}
Assert-Generation ($incidentCapture.attempts[0].helpChannel -ceq 'STDOUT') 'Keep stdout as the help channel when stderr contains only a removed notice.'
$logcatProbe = [pscustomobject]@{
    arguments = @('shell','preopt2cachename')
    helpSwitch = ''
    logcatHelpPattern = '^usage: preopt2cachename preopt-location$'
}
$logcatHelp = Invoke-AdbGenerationCommand -SerialNumber simulated -CommandKey 'shell preopt2cachename' -Probes @($logcatProbe) -ApiMajor 33 -Runner {
    param($SerialNumber,$Arguments,$TimeoutSec)
    if (($Arguments -join ' ') -ceq 'shell sh -c echo POWERADB_HELP_PID=$$; exec /system/bin/preopt2cachename') {
        return New-Capture "POWERADB_HELP_PID=2057`r`n" -ExitCode 2
    }
    if (($Arguments -join ' ') -ceq 'logcat -d -b main --pid=2057 -v raw -s preopt2cachename:E') {
        return New-Capture "--------- beginning of main`r`nusage: preopt2cachename preopt-location`r`n"
    }
    throw "Unexpected probe: $Arguments"
}
Assert-Generation ($logcatHelp.status -ceq 'VALID' -and $logcatHelp.normalizedText -ceq "usage: preopt2cachename preopt-location`n" -and
    $logcatHelp.attempts[0].helpChannel -ceq 'LOGCAT' -and
    $logcatHelp.attempts[0].capture.shellCapture.exitCode -eq 2 -and $logcatHelp.attempts[0].capture.logcatCapture.exitCode -eq 0) 'Only the matching logcat usage must be accepted, with both raw captures retained.'

$logcatDenied = Invoke-AdbGenerationCommand -SerialNumber simulated -CommandKey 'shell preopt2cachename' -Probes @($logcatProbe) -ApiMajor 33 -Runner {
    param($SerialNumber,$Arguments,$TimeoutSec)
    if ($Arguments[1] -ceq 'sh') { return New-Capture "POWERADB_HELP_PID=1657`nsh: preopt2cachename: inaccessible or not found`n" -ExitCode 127 }
    if ($Arguments[1] -ceq 'ls') { return New-Capture "ls: /system/bin/preopt2cachename: Permission denied`n" -ExitCode 1 }
    throw "Unexpected probe: $Arguments"
}
Assert-Generation ($logcatDenied.status -ceq 'EXECUTION_FAILED' -and
    $logcatDenied.attempts[0].assessment.diagnostics.kind -ccontains 'PERMISSION_DENIED') 'An independent path denial must remain distinct from a missing binary.'

$logcatIncomplete = Invoke-AdbGenerationCommand -SerialNumber simulated -CommandKey 'shell preopt2cachename' -Probes @($logcatProbe) -ApiMajor 33 -Runner {
    param($SerialNumber,$Arguments,$TimeoutSec)
    if ($Arguments[0] -ceq 'shell') { return New-Capture "POWERADB_HELP_PID=2057`n" -ExitCode 2 }
    return New-Capture "usage: preopt2cachename preopt-location`n" -TimedOut $true
}
Assert-Generation ($logcatIncomplete.status -ceq 'UNRESOLVED' -and !$logcatIncomplete.normalizedText) 'A timed-out log read must never provide help.'

$commandRules = (Get-Content (Join-Path $PSScriptRoot '../config/AdbGenerationRules.json') -Raw | ConvertFrom-Json).commands
$hidRule = $commandRules | Where-Object { $_.key -ceq 'shell hid' -and $_.minApi -ceq '27' }
$hidHelp = Invoke-AdbGenerationEntry -SerialNumber simulated -ApiLevel 33 -Rule $hidRule -Runner {
    param($SerialNumber,$Arguments,$TimeoutSec)
    if ($Arguments[0] -ceq 'shell') { return New-Capture "POWERADB_HELP_PID=1769`r`n" -ExitCode 1 }
    if (($Arguments -join ' ') -ceq 'logcat -d -b main --pid=1769 -v raw -s HID:E') {
        return New-Capture "Unrelated diagnostic`nUsage: hid [FILE]`n"
    }
    throw "Unexpected probe: $Arguments"
}
Assert-Generation ($hidHelp.status -ceq 'VALID' -and $hidHelp.normalizedText -ceq "Usage: hid [FILE]`n" -and
    $hidHelp.attempts[0].helpChannel -ceq 'LOGCAT') 'Use the configured case-sensitive log tag and retain the HID usage line.'

$simpleperfRule = $commandRules | Where-Object { $_.key -ceq 'shell simpleperf_app_runner' -and $_.minApi -ceq '29' }
$simpleperfHelp = Invoke-AdbGenerationEntry -SerialNumber simulated -ApiLevel 33 -Rule $simpleperfRule -ExplicitHelpOnly -Runner {
    param($SerialNumber,$Arguments,$TimeoutSec)
    if (($Arguments -join ' ') -cne 'shell -tt simpleperf_app_runner') { throw "Unexpected probe: $Arguments" }
    return New-Capture "Usage: simpleperf_app_runner package_name`r`r`nOptions:`r`r`n--user uid`r`r`n" -ExitCode 1
}
Assert-Generation ($simpleperfHelp.status -ceq 'VALID' -and $simpleperfHelp.normalizedText -ceq "Usage: simpleperf_app_runner package_name`nOptions:`n--user uid`n" -and
    $simpleperfHelp.attempts[0].capture.exitCode -eq 1) 'Keep the simpleperf terminal invocation and normalize its transport line endings.'

$aflagsDenied = Get-AdbGenerationAssessment -Capture (New-Capture 'Error: must be root') -CommandKey 'shell aflags'
Assert-Generation ($aflagsDenied.status -ceq 'EXECUTION_FAILED' -and $aflagsDenied.diagnostics.kind -ccontains 'PERMISSION_DENIED') 'Recognize the aflags root requirement even with exit code zero.'
foreach ($message in 'Error getting bootctrl v1.0 module.','Failed to get bootctl module.') {
    $bootctlUnavailable = Get-AdbGenerationAssessment -Capture (New-Capture $message -ExitCode 70) -CommandKey 'shell bootctl'
    Assert-Generation ($bootctlUnavailable.status -ceq 'EXECUTION_FAILED' -and !$bootctlUnavailable.hasHelp -and
        $bootctlUnavailable.diagnostics.kind -ccontains 'DEPENDENCY_UNAVAILABLE') 'Recognize a missing boot-control HAL as an execution failure.'
}
$clean = "usage: input [source] <command>`n`n  text <string>`n"
$pinUsage = "Expected usage: pintool <mode> <required> [option]`nwhere:`n./pintool <MODE>`n"
Assert-Generation ((Get-AdbGenerationAssessment -Capture (New-Capture $pinUsage) -CommandKey 'shell pintool').status -ceq 'VALID') 'Pintool help must accept its source-defined usage heading.'
Assert-Generation ((Get-AdbGenerationAssessment -Capture (New-Capture 'Expected usage: pintool <mode> <required> [option]') -CommandKey 'shell pintool').status -ceq 'UNRESOLVED') 'A lone expected-usage diagnostic must not become pintool help.'
$gsiWait = "ServiceManager W 11-27 15:47:10  2099  2099 Waited one second for gsiservice (is service started? are binder threads started and available?)`n"
$gsiUsage = "gsi_tool - command-line tool for installing GSI images.`n`nUsage:`n  gsi_tool <disable|install|wipe|status> [options]`n"
$gsiHelp = Get-AdbGenerationAssessment -Capture (New-Capture ($gsiWait + "Unrecognized command: --help`n" + $gsiUsage) -ExitCode 64) -CommandKey 'shell gsi_tool'
Assert-Generation ($gsiHelp.status -ceq 'VALID_WITH_DIAGNOSTICS' -and $gsiHelp.normalizedText -ceq $gsiUsage -and $gsiHelp.switchAccepted -eq $false) 'The exact GSI readiness log must be separated from complete usage.'
$channelRule = [pscustomobject]@{ key = 'shell input'; minApi = '16'; trackHelpChannel = $true; extractor = 'Generic';
    helpProbes = @([pscustomobject]@{ arguments = @('shell','input'); helpSwitch = '' }) }
$channelRunner = {
    param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions = @{})
    if ($CaptureOptions.SplitShellStreams) {
        return New-Capture -LocalError $clean | Add-Member -NotePropertyName splitShellStreams -NotePropertyValue $true -PassThru
    }
    return New-Capture $clean
}
$stderrHelp = Invoke-AdbGenerationEntry -SerialNumber simulated -ApiLevel 33 -Rule $channelRule -Runner $channelRunner
$mergedHelp = Invoke-AdbGenerationEntry -SerialNumber simulated -ApiLevel 19 -Rule $channelRule -Runner $channelRunner
Assert-Generation ($stderrHelp.attempts[0].helpChannel -ceq 'STDERR' -and $stderrHelp.normalizedText -ceq $clean) 'A supported shell must retain and attribute stderr help.'
Assert-Generation (!$mergedHelp.attempts[0].PSObject.Properties['helpChannel'] -and $mergedHelp.normalizedText -ceq $clean) 'Legacy merged output must retain help without guessing its channel.'
$dexSynopsis = "dexlist: [-m p.c.m] [-o outfile] dexfile...`n"
$dexLog = "dexlist E 11-26 14:53:18  3343  3343 dexlist.cc:249] No file specified`n" +
    "dexlist E 11-26 14:53:18  3343  3343 dexlist.cc:202] $dexSynopsis"
$dexAssessment = Get-AdbGenerationAssessment -Capture (New-Capture $dexLog -ExitCode 2) -CommandKey 'shell dexlist' -ApiMajor 29 `
    -HelpPatterns '(?m)^dexlist: \[-m p\.c\.m\] \[-o outfile\] dexfile\.\.\.$'
Assert-Generation ($dexAssessment.status -ceq 'VALID_WITH_DIAGNOSTICS' -and $dexAssessment.normalizedText -ceq $dexSynopsis) 'Tag-first Android logging must not hide the dexlist synopsis.'
$abxFailure = "java.lang.IllegalArgumentException: Unsupported conversion`n`n"
$abxUsage = "usage: abx2xml [-i] input [output]`nusage: xml2abx [-i] input [output]`n"
$abxAssessment = Get-AdbGenerationAssessment -Capture (New-Capture ($abxFailure + $abxUsage) -ExitCode 1) -CommandKey 'shell abx'
Assert-Generation ($abxAssessment.status -ceq 'VALID_WITH_DIAGNOSTICS' -and !$abxAssessment.switchAccepted -and $abxAssessment.normalizedText -ceq $abxUsage) 'A rejected ABX conversion followed by the complete alias synopsis must preserve the help.'
Assert-Generation ((Get-AdbGenerationAssessment -Capture (New-Capture $abxFailure -ExitCode 1) -CommandKey 'shell abx').status -ceq 'EXECUTION_FAILED') 'A bare ABX exception must remain a failure without the alias synopsis.'
$abxMissing = "java.lang.IllegalArgumentException: Missing arguments`n`n"
$abxConverter = Get-AdbGenerationAssessment -Capture (New-Capture ($abxMissing + $abxUsage) -ExitCode 1) -CommandKey 'shell abx2xml'
Assert-Generation ($abxConverter.status -ceq 'VALID_WITH_DIAGNOSTICS' -and $null -eq $abxConverter.switchAccepted -and
    $abxConverter.normalizedText -ceq $abxUsage) 'The ABX converter can print complete help when operands are missing.'
Assert-Generation ((Get-AdbGenerationAssessment -Capture (New-Capture $abxMissing -ExitCode 1) -CommandKey 'shell abx2xml').status -ceq 'EXECUTION_FAILED') 'The missing arguments exception alone is not ABX converter help.'
$dalvikUsage = "dalvikvm: [options] class [argument ...]`n`n  -classpath classpath`n  -cp classpath`n  -help`n"
$dalvikAssessment = Get-AdbGenerationAssessment -Capture (New-Capture ("Unknown argument: --help`n" + $dalvikUsage) -ExitCode 1) -CommandKey 'shell dalvikvm32'
Assert-Generation ($dalvikAssessment.status -ceq 'VALID_WITH_DIAGNOSTICS' -and $dalvikAssessment.switchAccepted -eq $false -and
    $dalvikAssessment.normalizedText -ceq $dalvikUsage) 'The rejected Dalvik double-hyphen switch must be kept out of normalized usage.'
$dalvikLegacy = "Unrecognized option '--help'`n`n" + $dalvikUsage + "Dalvik VM init failed (check log file)`n"
$dalvikAssessment = Get-AdbGenerationAssessment -Capture (New-Capture $dalvikLegacy) -CommandKey 'shell dalvikvm' -ApiMajor 18
Assert-Generation ($dalvikAssessment.status -ceq 'VALID_WITH_DIAGNOSTICS' -and $dalvikAssessment.normalizedText -ceq $dalvikUsage) 'The legacy Dalvik help exit notice is retained only as capture evidence.'
$oatUsage = "Usage: oatdump [options] ...`n"
$oatAssessment = Get-AdbGenerationAssessment -Capture (New-Capture ("Unknown argument --help`n" + $oatUsage)) -CommandKey 'shell oatdump'
Assert-Generation ($oatAssessment.status -ceq 'VALID_WITH_DIAGNOSTICS' -and $oatAssessment.switchAccepted -eq $false -and
    $oatAssessment.normalizedText -ceq $oatUsage) 'Oatdump help remains usable after its rejected switch diagnostic.'
$required = Get-AdbGenerationAssessment -Capture (New-Capture ($clean + "basename: Needs 1 argument`n") -ExitCode 1)
Assert-Generation ($required.status -eq 'VALID_WITH_DIAGNOSTICS' -and $required.normalizedText -ceq $clean -and $null -eq $required.switchAccepted) 'A required-operand trailer must be removed without inventing switch rejection.'
$operandHelp = Invoke-AdbGenerationCommand -SerialNumber simulated -CommandKey 'shell basename' -Probes @([pscustomobject]@{arguments=@('shell','basename');helpSwitch=''},[pscustomobject]@{arguments=@('shell','basename','--help');helpSwitch='--help'}) -Runner {
    param($SerialNumber,$Arguments,$TimeoutSec)
    if ($Arguments[-1] -eq '--help') { New-Capture $clean } else { New-Capture ($clean+"basename: Needs 1 argument`n") -ExitCode 1 }
}
Assert-Generation ($operandHelp.status -eq 'VALID' -and $operandHelp.helpSwitch -eq '--help' -and $operandHelp.attempts.Count -eq 2) 'Required operands should allow trying the explicit clean help query.'
$generationRules = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../config/AdbGenerationRules.json') -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($child in @('list', 'debug', 'wait')) {
    $rules = @($generationRules.commands | Where-Object key -ceq "shell lshal $child")
    Assert-Generation ($rules.Count -gt 0) "The lshal $child probe must be configured."
    foreach ($rule in $rules) {
        $childHelp = "${child}:`n    lshal $child [OPTIONS...]`n"
        if ($child -ceq 'list' -and $rule.helpProbes[0].helpSwitch -ceq '--help') {
            $summaryOnly = $childHelp
            $childHelp += "        -i, --interface: print the interface name column`n"
            $summaryAssessment = Get-AdbGenerationAssessment -CommandKey $rule.key -HelpPatterns $rule.helpPatterns -RequiredHelpPattern $rule.requiredHelpPattern -Capture (New-Capture $summaryOnly)
            Assert-Generation (!$summaryAssessment.hasHelp) 'A summary-only lshal list response must not replace the option reference.'
        }
        $options = @{ CommandKey = $rule.key; HelpPatterns = $rule.helpPatterns; RequiredHelpPattern = $rule.requiredHelpPattern }
        $childAssessment = Get-AdbGenerationAssessment @options -Capture (New-Capture $childHelp)
        $parentAssessment = Get-AdbGenerationAssessment @options -Capture (New-Capture ("Usage: lshal SUBCOMMAND`n" + $childHelp))
        Assert-Generation ($childAssessment.status -ceq 'VALID' -and $childAssessment.normalizedText -ceq $childHelp -and
            -not $parentAssessment.hasHelp) "The lshal $child probe must require its own leading help heading."
    }
}
$printfRule = $generationRules.commands | Where-Object key -ceq 'shell printf'
$printfHelp = "usage: printf FORMAT [ARGUMENT...]`n"
$printfFallback = Invoke-AdbGenerationCommand -SerialNumber simulated -CommandKey $printfRule.key -Probes $printfRule.helpProbes -ApiMajor 33 -Runner {
    param($SerialNumber,$Arguments,$TimeoutSec)
    if ($Arguments[1] -ceq 'printf') { New-Capture '--help' } else { New-Capture $printfHelp }
}
Assert-Generation ($printfFallback.status -ceq 'VALID' -and $printfFallback.helpSwitch -ceq 'toybox --help printf' -and
    $printfFallback.normalizedText -ceq $printfHelp -and $printfFallback.attempts.Count -eq 2) 'Literal --help output should allow the guarded Toybox help probe.'
$printfDirect = Invoke-AdbGenerationCommand -SerialNumber simulated -CommandKey $printfRule.key -Probes $printfRule.helpProbes -ApiMajor 32 -Runner {
    param($SerialNumber,$Arguments,$TimeoutSec)
    if ($Arguments[1] -cne 'printf') { throw 'The fallback should be skipped after direct help succeeds.' }
    New-Capture $printfHelp
}
Assert-Generation ($printfDirect.status -ceq 'VALID' -and $printfDirect.helpSwitch -ceq '--help') 'Direct printf help should retain its help switch.'
$netlinkDenied = Get-AdbGenerationAssessment -CommandKey 'shell ip link' -Capture (New-Capture "request send failed: Permission denied`n" -ExitCode 1)
Assert-Generation ($netlinkDenied.status -ceq 'EXECUTION_FAILED' -and $netlinkDenied.diagnostics[0].kind -ceq 'PERMISSION_DENIED') 'An ip netlink permission failure should be eligible for an explicit root retry.'
$netlinkMissing = Get-AdbGenerationAssessment -CommandKey 'shell ip l2tp' -Capture (New-Capture "RTNETLINK answers: No such file or directory`nError talking to the kernel`n")
Assert-Generation ($netlinkMissing.status -ceq 'EXECUTION_FAILED') 'An ip netlink error should remain an execution failure when the ADB client exits zero.'
$optionHelp = "usage: sample`n  -a  Print 'basename: Needs 1 argument' as an example`n"
Assert-Generation ((Get-AdbGenerationAssessment -Capture (New-Capture $optionHelp)).normalizedText -ceq $optionHelp) 'Operand-error words inside descriptions must remain unchanged.'
$legacyNewlines = $clean.Replace("`n", "`r`r`n")
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture $legacyNewlines) -ApiMajor 19
Assert-Generation ($assessment.normalizedText -ceq $clean) 'CR CR LF must normalize as a single newline, preserving paragraph spacing.'
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture -LocalError $clean)
Assert-Generation ($assessment.status -eq 'VALID') 'Help on stderr must be accepted.'
$serviceHelp = @(
    "Font service (font) commands`nhelp`n    Print this help text.`n`ndump [family name]`n",
    "Location Time Zone Manager commands for tests:`n  help`n    Print this help text.`n",
    "Feature flag overrides.`n`nCommands:`n  list [namespace]`n    List overrides.`n`n  get <namespace> <name>`n    Read an override.`n",
    "help`nlist USER_ID`nassociate USER_ID PACKAGE MAC_ADDRESS`n"
)
foreach ($helpText in $serviceHelp) {
    $assessment = Get-AdbGenerationAssessment -Capture (New-Capture $helpText -ExitCode 255) -CommandKey 'shell cmd example'
    Assert-Generation ($assessment.status -eq 'VALID' -and $assessment.normalizedText -ceq $helpText -and $null -eq $assessment.switchAccepted) 'Structured service help should survive a nonzero exit without assuming switch acceptance.'
}
$serviceControls = @(
    "help`n",
    "help`nstate running`nversion ready`n",
    "Commands:`n  job queued`n",
    "Invalid command: help`n",
    "No shell command implementation.`n"
)
foreach ($output in $serviceControls) {
    $assessment = Get-AdbGenerationAssessment -Capture (New-Capture $output) -CommandKey 'shell cmd example'
    Assert-Generation (-not $assessment.hasHelp) 'An echoed token, runtime table, or diagnostic must not become service help.'
}
$rejected = "content: unknown command --help`n$clean"
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture -Output $rejected -ExitCode 1)
Assert-Generation ($assessment.status -eq 'VALID_WITH_DIAGNOSTICS' -and $assessment.switchAccepted -eq $false) 'Help and a rejected switch must coexist.'
Assert-Generation ($assessment.normalizedText -eq $clean) 'Only the rejected-switch banner should be stripped.'
$tail = $clean + "Error: Unsupported command: --help`n"
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture -Output $tail -ExitCode 1)
Assert-Generation ($assessment.normalizedText -eq $clean) 'Recognized trailing diagnostics should be removed.'
$warning = "WARNING: linker: libdvm.so has text relocations. Please fix.`n$clean"
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture -Output $warning) -ApiMajor 19
Assert-Generation ($assessment.status -eq 'VALID_WITH_DIAGNOSTICS' -and $assessment.normalizedText -eq $clean) 'Known Android warnings should preserve help.'
$again = Get-AdbGenerationAssessment -Capture (New-Capture $assessment.normalizedText) -ApiMajor 19
Assert-Generation ($again.normalizedText -eq $assessment.normalizedText) 'Normalization must be idempotent.'
$internal = "usage: tool`nunknown command inside the document`n  -x  option`n"
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture $internal)
Assert-Generation ($assessment.status -eq 'UNRESOLVED' -and $assessment.normalizedText.Contains('unknown command')) 'Interior diagnostics require review and must not be deleted.'
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture 'invalid option --help' -ExitCode 1)
Assert-Generation (-not $assessment.hasHelp -and $assessment.status -eq 'UNRESOLVED') 'A rejected switch is not evidence of no help.'
$joinedToolboxHelp = "unknown option -- -usage: cat [-beflnstv] [-] [file ...]`r`r`n"
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture $joinedToolboxHelp) -CommandKey 'shell cat' -ApiMajor 16
Assert-Generation ($assessment.status -eq 'VALID_WITH_DIAGNOSTICS' -and $assessment.switchAccepted -eq $false -and
    $assessment.normalizedText -ceq "usage: cat [-beflnstv] [-] [file ...]`n") 'Joined Toolbox diagnostics must retain the usage text.'
$joinedDuHelp = "unknown option -- -usage: du [-H | -L | -P] [-a | -d depth | -s] [-cgkmrx] [file ...]`r`r`n"
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture $joinedDuHelp) -CommandKey 'shell du' -ApiMajor 17
Assert-Generation ($assessment.status -eq 'VALID_WITH_DIAGNOSTICS' -and $assessment.switchAccepted -eq $false -and
    $assessment.normalizedText -ceq "usage: du [-H | -L | -P] [-a | -d depth | -s] [-cgkmrx] [file ...]`n") 'Legacy du must retain usage attached to a rejected option.'
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture "dd: invalid option -- -`r`r`ndd: usage: dd [operand ...]`r`r`n") -CommandKey 'shell dd' -ApiMajor 23
Assert-Generation ($assessment.status -eq 'VALID_WITH_DIAGNOSTICS' -and
    $assessment.normalizedText -ceq "dd: usage: dd [operand ...]`n") 'The command-prefixed dd synopsis must be recognized verbatim.'
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture '')
Assert-Generation ($assessment.status -eq 'UNRESOLVED') 'Empty output must not imply a functioning command.'
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture '[ro.build.version.sdk]: [19]')
Assert-Generation ($assessment.status -eq 'VALID_NO_HELP') 'Recognizable successful data should be retained as functioning evidence.'
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture 'No shell command implementation.' -ExitCode 1)
Assert-Generation ($assessment.status -eq 'MISSING_IMPLEMENTATION') 'Missing implementation must be distinguished.'
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture '/system/bin/sh: absent: not found' -ExitCode 127)
Assert-Generation ($assessment.status -eq 'NOT_FOUND') 'Missing binaries must be distinguished.'
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture $clean -TimedOut $true)
Assert-Generation ($assessment.status -eq 'EXECUTION_FAILED') 'Partial help on timeout must not be accepted.'
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture ($clean + "[ERROR] Unsupported operation: --help`n")) -CommandKey 'shell content'
Assert-Generation ($assessment.status -eq 'VALID_WITH_DIAGNOSTICS' -and $assessment.normalizedText -eq $clean -and $assessment.switchAccepted -eq $false) 'The content-specific trailer must be separated without losing help.'
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture ($clean + "[ERROR] a new unrecognized failure`n"))
Assert-Generation ($assessment.status -eq 'UNRESOLVED' -and $assessment.normalizedText.Contains('[ERROR]')) 'Unknown errors must not be silently stripped.'
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture ($clean + "[ERROR] Unsupported operation: null`n")) -CommandKey 'shell content'
Assert-Generation ($assessment.status -eq 'VALID_WITH_DIAGNOSTICS' -and $null -eq $assessment.switchAccepted) 'A missing content operation must not imply an accepted invocation.'
$widgetHelp = "usage: adb shell appwidget [subcommand] [options]`n"
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture ($widgetHelp + "[ERROR] Unsupported operation: null`n")) -CommandKey 'shell appwidget'
Assert-Generation ($assessment.status -eq 'VALID_WITH_DIAGNOSTICS' -and $null -eq $assessment.switchAccepted -and
    $assessment.normalizedText -eq $widgetHelp) 'AppWidget usage survives its bare-invocation diagnostic.'
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture ($widgetHelp + "[ERROR] Unsupported operation: --help`n")) -CommandKey 'shell appwidget'
Assert-Generation ($assessment.status -eq 'VALID_WITH_DIAGNOSTICS' -and $assessment.switchAccepted -eq $false) 'AppWidget does not record a rejected help switch as accepted.'
$storageHelp = "usage: sm list-disks [adoptable]`n       sm mount VOLUME`n"
$storageUsageError = $storageHelp + "`nError: java.lang.IllegalArgumentException`n"
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture $storageUsageError) -CommandKey 'shell sm' -ApiMajor 23
Assert-Generation ($assessment.status -eq 'VALID_WITH_DIAGNOSTICS' -and $null -eq $assessment.switchAccepted -and
    $assessment.normalizedText -eq $storageHelp) 'API 23 storage manager usage survives the trailing argument error.'
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture $storageUsageError) -CommandKey 'shell sm' -ApiMajor 24
Assert-Generation ($assessment.status -eq 'EXECUTION_FAILED') 'The legacy storage manager exception rule must stay API-scoped.'
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture "Error: java.lang.IllegalArgumentException`n") -CommandKey 'shell sm' -ApiMajor 23
Assert-Generation ($assessment.status -eq 'EXECUTION_FAILED') 'A storage manager exception on its own must stay a failure.'
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture "Can't find service: --help`r`r`n") -CommandKey 'shell dumpsys'
Assert-Generation ($assessment.switchAccepted -eq $false -and $assessment.status -eq 'UNRESOLVED') 'Legacy dumpsys treats --help as a service, not a missing binary.'
$serviceGuide = "Window manager dump options:`n [-a] [-h] [cmd] ...`n cmd may be one of:`n  windows: list windows"
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture $serviceGuide) -CommandKey 'shell dumpsys window'
Assert-Generation ($assessment.hasHelp -and $assessment.status -ceq 'VALID') 'A service dump options heading with a body establishes independent help.'
$briefGuide = 'Usage: dumpsys content_capture [--no-history]'
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture $briefGuide) -CommandKey 'shell dumpsys content_capture'
Assert-Generation ($assessment.status -ceq 'VALID') 'A one-line usage synopsis must qualify when it identifies the specific service and its arguments.'
foreach ($otherOutput in "Usage: dumpsys`n dumpsys --help", $briefGuide, "Window state`n$serviceGuide", "DUMP OF SERVICE window:`n$serviceGuide") {
    $assessment = Get-AdbGenerationAssessment -Capture (New-Capture $otherOutput) -CommandKey 'shell dumpsys window'
    Assert-Generation (!$assessment.hasHelp) 'Parent help and runtime dumps must not become service help.'
}
$dropboxFooter = "Usage: dumpsys dropbox [--print|--file] [YYYY-mm-dd] [HH:MM:SS] [tag]`n"
$bareDropbox = New-Capture ("Drop box contents: 1 entries`n`n2026-01-01 00:00:00 SYSTEM_BOOT (text, 31 bytes)`n`n" + $dropboxFooter)
$bareDropbox | Add-Member -NotePropertyName arguments -NotePropertyValue @('shell', 'dumpsys', 'dropbox')
$assessment = Get-AdbGenerationAssessment -Capture $bareDropbox -CommandKey 'shell dumpsys dropbox' -ApiMajor 24
Assert-Generation ($assessment.status -ceq 'VALID' -and $assessment.normalizedText -ceq $dropboxFooter) 'Legacy bare dropbox must retain only its trailing synopsis.'
$assessment = Get-AdbGenerationAssessment -Capture $bareDropbox -CommandKey 'shell dumpsys dropbox' -ApiMajor 25
Assert-Generation ($assessment.status -ceq 'VALID' -and $assessment.normalizedText -ceq $dropboxFooter) 'API 25 bare dropbox must retain only its trailing synopsis.'
$bareDropbox.incomplete = $true
$assessment = Get-AdbGenerationAssessment -Capture $bareDropbox -CommandKey 'shell dumpsys dropbox' -ApiMajor 24
Assert-Generation ($assessment.status -ceq 'EXECUTION_FAILED' -and !$assessment.hasHelp) 'An incomplete dropbox dump cannot supply a help document.'
$bareDropbox.incomplete = $false
$bareDropbox.arguments += '-h'
$assessment = Get-AdbGenerationAssessment -Capture $bareDropbox -CommandKey 'shell dumpsys dropbox' -ApiMajor 24
Assert-Generation (!$assessment.hasHelp) 'A switch-based dropbox dump must not qualify through the bare synopsis rule.'
$permissionDump = '# com.android.permissioncontroller.PermissionControllerProto$PermissionControllerDumpProto@20162060' + "`nauto_revoke {`n}`n"
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture $permissionDump) -CommandKey 'shell dumpsys permissionmgr' -ApiMajor 30
Assert-Generation ($assessment.status -ceq 'VALID_NO_HELP' -and !$assessment.hasHelp) 'A permission-controller dump is runtime output, even when returned by a help probe.'
foreach ($runtime in @('[ 1.25] Linux version 3.4', '01-01 12:00:00.000 123 D TAG: sample', 'PID USER TIME NAME', 'Tasks: 123', 'Mem: 100K', 'DUMP OF SERVICE battery:', 'Service battery status:', 'Filesystem 1K-blocks Used Available', 'Wed Nov 11 12:00:00 UTC 2026', '12:00:00 up 1 day, 2 users')) {
    $assessment = Get-AdbGenerationAssessment -Capture (New-Capture $runtime)
    Assert-Generation ($assessment.contentKind -eq 'DATA' -and -not $assessment.hasHelp) "Legacy runtime signature was lost: $runtime"
}
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture "Options:`n  -a  all`n  -b  brief")
Assert-Generation ($assessment.status -eq 'VALID') 'Coherent option-only help from the legacy heuristic should remain supported.'
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture ("[ro.sdk]: [19]`n" + $clean))
Assert-Generation ($assessment.status -eq 'UNRESOLVED' -and $assessment.hasHelp) 'Mixed runtime data and help should remain available for review.'
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture -Output $clean -LocalError '* daemon started successfully')
Assert-Generation ($assessment.status -eq 'VALID_WITH_DIAGNOSTICS' -and $assessment.normalizedText -eq $clean) 'Known ADB startup notices should be recorded separately from help.'
$svc = "Available commands:`n    help     Show information about subcommands`n    power    Control power`n    system-server    Server commands`n"
$candidates = @(Find-AdbGenerationSubcommands -Text $svc -Parent 'shell svc' -ApiLevel 19 -Extractor Svc)
Assert-Generation (($candidates.name -join ',') -eq 'power,system-server') 'svc should extract names without help or descriptions.'
$historicalFixtures = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'fixtures/svc-help.json') -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($fixture in $historicalFixtures) {
    $found = @(Find-AdbGenerationSubcommands -Text $fixture.text -Parent 'shell svc' -ApiLevel 'fixture' -Extractor Svc)
    Assert-Generation (($found.name -join ',') -ceq ($fixture.expectedNames -join ',')) "Historical svc extraction changed: $($fixture.name)"
}
$currentSvc = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'fixtures/api35-svc-live.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$currentSvcNames = @(Find-AdbGenerationSubcommands -Text $currentSvc.capture.output -Parent 'shell svc' -ApiLevel 35 -Extractor Svc)
Assert-Generation (($currentSvcNames.name -join ',') -ceq ($currentSvc.expectedNames -join ',')) 'The API 35 live image must retain its actual svc inventory instead of copying the historical reference.'
$list = @(Find-AdbGenerationSubcommands -Text "Currently running services:`n  activity`n  package" -Parent 'shell cmd' -ApiLevel 24 -Source LIST -Extractor Cmd -HasChildHelpMechanism)
Assert-Generation (($list.name -join ',') -eq 'activity,package' -and $list[0].source -eq 'LIST') 'Inventory discovery needs its own source.'
$legacyList = @(Find-AdbGenerationSubcommands -Text "Currently running services:`r`r`n  SurfaceFlinger`r`r`n  activity`r`r`n" -Parent 'shell dumpsys' -ApiLevel 19 -Source LIST -Extractor Dumpsys -InventoryOnly)
Assert-Generation (($legacyList.name -join ',') -ceq 'SurfaceFlinger,activity') 'Legacy list transport must preserve complete case-sensitive service names.'
$toys = @(Find-AdbGenerationSubcommands -Text "cat ls`nreboot help toybox" -Parent 'shell toybox' -ApiLevel 24 -Source LIST -Extractor Toybox -HasChildHelpMechanism)
Assert-Generation (($toys.name -join ',') -eq 'cat,ls,reboot') 'Toybox tokens must be recorded without executing applets.'
$toolboxRules = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../config/AdbGenerationRules.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$toolboxRule = $toolboxRules.commands | Where-Object key -ceq 'shell toolbox'
$toolbox = Invoke-AdbGenerationEntry -SerialNumber simulated -ApiLevel 35 -Rule $toolboxRule -ExplicitHelpOnly:$toolboxRule.explicitHelpOnly -DiscoveryOptions $toolboxRules.bareDiscovery -Runner {
    param($SerialNumber, $Arguments, $TimeoutSec)
    if (($Arguments -join ' ') -cne 'shell toolbox') { throw "Unexpected toolbox probe: $Arguments" }
    New-Capture "getprop modprobe setprop start stop toolbox`r`n"
}
Assert-Generation ($toolbox.status -ceq 'VALID_NO_HELP' -and $toolbox.attempts.Count -eq 1 -and
    $toolbox.discovery.listedNameCount -eq 5 -and $toolbox.discovery.unparsedCount -eq 0 -and
    $toolbox.candidates.Count -eq 0 -and !$toolbox.hasHelp) 'Toolbox must collect its applet list without running applets or queuing independent help candidates.'
$badToolbox = Invoke-AdbGenerationEntry -SerialNumber simulated -ApiLevel 35 -Rule $toolboxRule -ExplicitHelpOnly:$toolboxRule.explicitHelpOnly -DiscoveryOptions $toolboxRules.bareDiscovery -Runner {
    param($SerialNumber, $Arguments, $TimeoutSec)
    New-Capture "getprop toolbox`n[unexpected output]`n"
}
Assert-Generation ($badToolbox.status -ceq 'UNRESOLVED' -and
    $badToolbox.discovery.unparsedCount -gt 0) 'A partial or malformed toolbox listing must remain unresolved.'
$unknown = @(Find-AdbGenerationSubcommands -Text "Available commands:`n    this is an unexpected row" -Parent 'shell svc' -ApiLevel 19 -Extractor Svc -HasChildHelpMechanism)
Assert-Generation (@($unknown | Where-Object kind -eq 'UNPARSED_SECTION').Count -gt 0) 'Unexpected rows must be queued for review.'
$hint = @(Find-AdbGenerationSubcommands -Text "  -l  list all services" -Parent 'shell example' -ApiLevel 19 -HasChildHelpMechanism)
Assert-Generation ($hint[0].kind -eq 'LIST_QUERY_HINT' -and $hint[0].suggestedArguments[0] -eq '-l') 'Documented list switches must remain suggestions.'
$colonHint = @(Find-AdbGenerationSubcommands -Text '         -l: only list services, do not dump them' -Parent 'shell dumpsys' -ApiLevel 24 -HasChildHelpMechanism)
Assert-Generation ($colonHint[0].kind -eq 'LIST_QUERY_HINT' -and $colonHint[0].suggestedArguments[0] -eq '-l') 'The live dumpsys colon-delimited list option must be detected.'
$inline = @(Find-AdbGenerationSubcommands -Text "Notification commands:`n  post [--help | flags]" -Parent 'shell cmd notification' -ApiLevel 35)
Assert-Generation ($inline[0].name -eq 'post' -and $inline[0].helpStatus -eq 'UNVERIFIED') 'An inline help flag is discovery evidence, not proof of an executed child help.'
Assert-Generation ($inline[0].helpEvidence -eq 'INLINE_HELP' -and $inline[0].helpEligible) 'Each help candidate must explain its independent help mechanism.'
$bareSyntax = @(Find-AdbGenerationSubcommands -Text 'Usage: input [<source>] <command> [<arg>...]' -Parent 'shell input' -ApiLevel 19)
Assert-Generation ($bareSyntax.Count -eq 0) 'A positional command placeholder must never create a subcommand review entry.'
$bareListHint = @(Find-AdbGenerationSubcommands -Text '  -l  list all services' -Parent 'shell example' -ApiLevel 19)
Assert-Generation ($bareListHint.Count -eq 0) 'A list option alone does not prove child help.'
$bareInventory = @(Find-AdbGenerationSubcommands -Text '  package' -Parent 'shell dumpsys' -Source LIST -Extractor Dumpsys)
Assert-Generation ($bareInventory.Count -eq 0) 'An inventory without a child-help mechanism is not a help-candidate list.'
$sectioned = @(Find-AdbGenerationSubcommands -Text "Available commands:`n    power    Power commands`n  Options:`n    verbose    Not a command" -Parent 'shell svc' -ApiLevel 19 -Extractor Svc -HasChildHelpMechanism)
Assert-Generation (($sectioned.name -join ',') -eq 'power') 'An indented options heading must end the subcommand section.'
$module = Get-Module AdbHelp.Generation
$encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes("[Console]::Out.Write('stdout marker'); [Console]::Error.Write(('e' * 70000))"))
$capture = & $module { param($Code) Invoke-GenerationProcess -FilePath 'powershell.exe' -Arguments @('-NoProfile','-NonInteractive','-EncodedCommand',$Code) -TimeoutSec 10 } $encoded
Assert-Generation ($capture.output -eq 'stdout marker' -and $capture.localError.Length -eq 70000 -and -not $capture.timedOut) 'Both local process streams must be drained concurrently.'
$sleepCode = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes('Start-Sleep -Seconds 30'))
$timeoutWatch = [Diagnostics.Stopwatch]::StartNew()
$blocked = & $module { param($Code) Invoke-GenerationProcess -FilePath 'powershell.exe' -Arguments @('-NoProfile','-NonInteractive','-EncodedCommand',$Code) -TimeoutSec 1 } $sleepCode
$timeoutWatch.Stop()
Assert-Generation ($blocked.timedOut -and $timeoutWatch.Elapsed.TotalSeconds -lt 10) 'A blocked local process must return after its timeout and bounded cleanup.'
Assert-Generation ((Get-AdbGenerationAssessment -Capture $blocked).status -eq 'EXECUTION_FAILED') 'An actual process timeout must remain a failure, never a no-help result.'
$quoted = & $module {
    function Invoke-GenerationProcess { param($FilePath,$Arguments,$TimeoutSec) [pscustomobject]@{output=$Arguments[3];localError='';exitCode=0;timedOut=$false;incomplete=$false;durationMs=0} }
    Invoke-AdbGenerationProbe -SerialNumber simulated -Arguments @('shell','input',"a'b")
}
$escapedApostrophe = "'a'" + '"' + "'" + '"' + "'b'"
Assert-Generation ($quoted.output.Contains($escapedApostrophe) -and $quoted.output.EndsWith(' 2>&1 </dev/null')) 'Remote shell arguments must be quoted, stderr merged, and stdin redirected inside Android.'
$ruleSet = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../config/AdbGenerationRules.json') -Raw | ConvertFrom-Json
$runAsRule = $ruleSet.commands | Where-Object key -eq 'shell run-as'
$runAsUsage = 'run-as <package-name> [--user <uid>] <command> [<args>]'
foreach ($header in "run-as: Usage:`r`r`n    ", 'run-as: usage: ') {
    $assessment = Get-AdbGenerationAssessment -Capture (New-Capture ($header + $runAsUsage) -ExitCode 1) -CommandKey $runAsRule.key -HelpPatterns $runAsRule.helpPatterns
    Assert-Generation ($assessment.status -eq 'VALID') 'Recognize both captured run-as usage layouts.'
}
$assessment = Get-AdbGenerationAssessment -Capture (New-Capture 'run-as: unknown package: --help' -ExitCode 254) -CommandKey $runAsRule.key -HelpPatterns $runAsRule.helpPatterns
Assert-Generation ($assessment.status -ne 'VALID') 'A package lookup error must stay separate from run-as usage.'
$eventRule = $ruleSet.commands | Where-Object key -eq 'shell getevent'
$eventHelp = Invoke-AdbGenerationEntry -Rule $eventRule -ApiLevel 24 -DiscoveryOptions $ruleSet.bareDiscovery -Runner {
    param($SerialNumber, $Arguments, $TimeoutSec)
    Assert-Generation (($Arguments -join ' ') -ceq 'shell getevent -h') 'Never start an input stream during help capture.'
    New-Capture 'Usage: getevent [device]'
}
Assert-Generation ($eventHelp.hasHelp -and $eventHelp.helpSwitch -ceq '-h') 'Retain the explicit getevent usage probe.'
$expandedEdges = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'fixtures/expanded-pilot-edge-captures.json') -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($edge in $expandedEdges) {
    $edgeRule = @($ruleSet.commands | Where-Object key -eq $edge.command)[0]
    $edgePatterns = if ($edgeRule.PSObject.Properties['helpPatterns']) { @($edgeRule.helpPatterns) } else { @() }
    $edgeAssessment = Get-AdbGenerationAssessment -Capture $edge.capture -CommandKey $edge.command -ApiMajor ([int]$edge.api) -HelpPatterns $edgePatterns
    Assert-Generation ($edgeAssessment.status -eq $edge.expectedStatus) "Expanded pilot regression: API $($edge.api), $($edge.command) should be $($edge.expectedStatus), got $($edgeAssessment.status)."
    if ($edge.command -eq 'shell showmap' -and $edge.capture.output -match 'unrecognized argument') { Assert-Generation ($edgeAssessment.switchAccepted -eq $false -and -not $edgeAssessment.normalizedText.Contains('unrecognized argument')) 'Rejected showmap help switches must be recorded and stripped.' }
    if ($edge.command -eq 'shell showmap' -and $edge.capture.output -match 'Invalid arguments') { Assert-Generation ($null -eq $edgeAssessment.switchAccepted -and -not $edgeAssessment.normalizedText.Contains('Invalid arguments')) 'Missing showmap operands must be separated from help and not considered an accepted invocation.' }
    if ($edge.command -eq 'shell dexdump') { Assert-Generation ($null -eq $edgeAssessment.switchAccepted -and $edgeAssessment.normalizedText -notmatch '(?i)no file specified') 'A missing dexdump operand must not be stored as accepted help or kept in the document.' }
}
$plusInventory = Get-AdbGenerationBinaryInventory -Capture (New-Capture "check-lost+found`nshowmap`n")
Assert-Generation ($plusInventory.complete -and 'check-lost+found' -cin $plusInventory.names) 'Valid plus signs in binary names must not mark an inventory as partial.'
$bracketInventory = Get-AdbGenerationBinaryInventory -Capture (New-Capture "[`ntop`n")
Assert-Generation ($bracketInventory.complete -and '[' -cin $bracketInventory.names) 'The literal test applet [ is a valid inventory name; recording it must not enable executing it.'
$modernDex = New-Capture "11-12 13:41:31.627  3405  3405 E dexdump : dexdump_main.cc:131 No file specified`n11-12 13:41:31.627  3405  3405 E dexdump : dexdump_main.cc:42 dexdump: [-h] dexfile...`n11-12 13:41:31.627  3405  3405 E dexdump : dexdump_main.cc:50  -f : display file header`n11-12 13:41:31.627  3405  3405 E dexdump : dexdump_main.cc:51  -h : display all sections header`n"
$modernDexAssessment = Get-AdbGenerationAssessment -Capture $modernDex -CommandKey 'shell dexdump' -ApiMajor 35
Assert-Generation ($modernDexAssessment.status -eq 'VALID_WITH_DIAGNOSTICS' -and $modernDexAssessment.normalizationSteps[0].lineCount -eq 4 -and -not $modernDexAssessment.normalizedText.Contains('13:41')) 'Android logger prefixes around dex help must be removed with an explicit normalization record.'
Assert-Generation ($modernDexAssessment.rawHash -eq (Get-AdbGenerationHash $modernDex.output)) 'Logger normalization must preserve the hash of the original capture.'
$modernTopRule = @($ruleSet.commands | Where-Object { $_.key -eq 'shell top' -and [int]$_.minApi -ge 25 })
Assert-Generation ($modernTopRule.Count -eq 1 -and $modernTopRule[0].helpProbes[0].helpSwitch -eq '--help') 'Modern top must use --help; -h starts runtime output.'
$packageCapture = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'fixtures/api24-package-live.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$packageNames = @(Find-AdbGenerationSubcommands -Text $packageCapture.output -Parent 'shell cmd package' -ApiLevel 24)
Assert-Generation ($packageNames.Count -eq 0) 'Actions in package help without a child-help mechanism must not become help candidates.'
$notificationCapture = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'fixtures/api35-notification-live.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$notificationNames = @(Find-AdbGenerationSubcommands -Text $notificationCapture.output -Parent 'shell cmd notification' -ApiLevel 35)
Assert-Generation ($notificationNames.Count -eq 1 -and $notificationNames[0].name -eq 'post' -and $notificationNames[0].helpEvidence -eq 'INLINE_HELP') 'The live notification help must retain post --help, not all sixteen actions.'
$nestedHelp = @(Find-AdbGenerationSubcommands -Text "Example commands:`n  compile [-m MODE]`n    Options:`n      -m select mode`n  explain [--help] TEXT" -Parent 'shell example' -ApiLevel 24)
Assert-Generation ($nestedHelp.Count -eq 1 -and $nestedHelp[0].name -eq 'explain') 'Only the inline-help child should survive, including after a nested Options section.'
$partialCapture = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'fixtures/api24-partial-inventory.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$partialInventory = Get-AdbGenerationBinaryInventory -Capture $partialCapture
Assert-Generation ($partialInventory.usable -and -not $partialInventory.complete -and $partialInventory.issues.Count -gt 0) 'Partial API 24 ls output must retain its usable names and permission diagnostics.'
Assert-Generation (@('input','content','svc','dumpsys' | Where-Object { $_ -notin $partialInventory.names }).Count -eq 0) 'The four selected commands must remain in the partial binary inventory.'
Assert-Generation ('Permission' -notin $partialInventory.names -and 'denied' -notin $partialInventory.names) 'Error messages must not become binary names.'
$liveFixtures = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'fixtures/api19-live-captures.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$liveExpected = @{ 'shell input'='VALID_WITH_DIAGNOSTICS'; 'shell content'='VALID_WITH_DIAGNOSTICS'; 'shell svc'='VALID_WITH_DIAGNOSTICS'; 'shell dumpsys'='VALID_NO_HELP' }
foreach ($key in @('shell input','shell content','shell svc','shell dumpsys')) {
    $lookup = @{}
    foreach ($fixture in @($liveFixtures | Where-Object command -eq $key)) { $lookup[($fixture.arguments -join "`0")] = $fixture.capture }
    $replay = { param($SerialNumber,$Arguments,$TimeoutSec) if (-not $lookup.ContainsKey(($Arguments -join "`0"))) { throw 'An uncaptured query was requested during offline replay.' }; $lookup[($Arguments -join "`0")] }
    $rule = $ruleSet.commands | Where-Object key -eq $key
    $replayed = Invoke-AdbGenerationEntry -SerialNumber simulated -ApiLevel 19 -Rule $rule -Runner $replay
    Assert-Generation ($replayed.status -eq $liveExpected[$key]) "Live API 19 capture regression: $key"
    if ($key -eq 'shell dumpsys') {
        Assert-Generation ($replayed.candidates.Count -eq 75 -and $replayed.discovery.listedNameCount -eq 75 -and
            @($replayed.candidates | Where-Object helpEligible).Count -eq 0) 'Retain the 75 dumpsys services without treating inventory as proof of independent help.'
    }
    if ($key -eq 'shell input') {
        Assert-Generation ($replayed.normalizedText.Contains("[<arg>...]`n`nThe sources are:")) 'Live legacy input help must retain its original paragraph spacing.'
    }
}
$screenrecord = $ruleSet.commands | Where-Object key -eq 'shell screenrecord'
Assert-Generation (@($screenrecord.helpProbes | Where-Object { $_.arguments.Count -eq 2 }).Count -eq 0) 'screenrecord must never have a bare invocation in its allowed queries.'
$listRule = $ruleSet.commands | Where-Object key -eq 'shell cmd'
$instance = 'android.hardware.camera.provider.ICameraProvider/internal/0'
$serviceList = "Currently running services:`n  activity`n  $instance`n  $instance`n  ../escape`n  disabled`n  stale"
$bulkCandidates = @(Find-AdbGenerationSubcommands -Text $serviceList -Parent 'shell cmd' -ApiLevel 35 -Source LIST -Extractor Cmd -SourceArguments $listRule.listArguments -HasChildHelpMechanism)
foreach ($candidate in $bulkCandidates) {
    $candidate | Add-Member -NotePropertyName observedInCurrentCapture -NotePropertyValue ($candidate.name -cne 'stale')
    $candidate | Add-Member -NotePropertyName capturePath -NotePropertyValue 'captures/cmd-list.json'
    if ($candidate.name -ceq 'disabled') { $candidate.reviewStatus = 'REJECTED' }
}
$selectedServices = @(Get-AdbCmdServiceHelpCandidates ([pscustomobject]@{candidates=$bulkCandidates}))
Assert-Generation (($selectedServices.name -join ',') -ceq "activity,$instance") 'Bulk cmd selection must support Binder instances and reject duplicate, malformed, rejected, and stale entries.'
$legacyArguments = @('shell', 'service', 'list')
$legacyInventory = "Found 3 services:`n0`tbattery: []`n1`tusb: [android.hardware.usb.IUsbManager]`nmalformed"
$legacyCandidates = @(Find-AdbGenerationSubcommands -Text $legacyInventory -Parent 'shell dumpsys' -ApiLevel 16 -Source LIST -Extractor dumpsys -SourceArguments $legacyArguments -HasChildHelpMechanism -InventoryOnly)
foreach ($candidate in $legacyCandidates) {
    $candidate | Add-Member -NotePropertyName observedInCurrentCapture -NotePropertyValue $true
    $candidate | Add-Member -NotePropertyName capturePath -NotePropertyValue 'captures/service-list.json'
}
$legacyServices = @(Get-AdbCmdServiceHelpCandidates ([pscustomobject]@{candidates=$legacyCandidates}) -Dispatcher dumpsys)
Assert-Generation (($legacyServices.name -join ',') -ceq 'battery,usb') 'Legacy service discovery must strip indices and interfaces and skip malformed lines.'
$colorRule = New-AdbGenerationChildRule -Parent $listRule -Name color_display -ApiLevel 31
$fileRule = New-AdbGenerationChildRule -Parent $listRule -Name file_integrity -ApiLevel 35
$silentFailure = { param($SerialNumber,$Arguments,$TimeoutSec) New-Capture '' -ExitCode 255 }
$colorDenied = Invoke-AdbGenerationEntry -Rule $colorRule -ApiLevel 31 -ExplicitHelpOnly -Runner $silentFailure
$fileUnknown = Invoke-AdbGenerationEntry -Rule $fileRule -ApiLevel 35 -ExplicitHelpOnly -Runner $silentFailure
Assert-Generation ($colorDenied.status -ceq 'EXECUTION_FAILED' -and $colorDenied.attempts[0].assessment.diagnostics.kind -ceq 'PERMISSION_DENIED' -and
    $fileUnknown.status -ceq 'UNRESOLVED') 'Only the configured service may classify its silent failure as permission denied.'
$toyboxParent = $ruleSet.commands | Where-Object key -CEQ 'shell toybox'
$toyboxClear = New-AdbGenerationChildRule -Parent $toyboxParent -Name clear -ApiLevel 35
$shortHelp = Invoke-AdbGenerationEntry -Rule $toyboxClear -ApiLevel 35 -ExplicitHelpOnly -Runner {
    param($SerialNumber,$Arguments,$TimeoutSec)
    if (($Arguments -join ' ') -cne 'shell toybox --help clear') { throw 'Unexpected Toybox invocation' }
    New-Capture 'Clear the screen.'
}
Assert-Generation ($shortHelp.status -ceq 'VALID' -and $shortHelp.normalizedText.Trim() -ceq 'Clear the screen.') 'An explicit Toybox query can have verified help without a usage line.'
$discardWarning = 'WARNING: All discarded data is permanently lost!'
$discardHelp = Get-AdbGenerationAssessment -CommandKey 'shell toybox blkdiscard' -ApiMajor 33 -Capture (New-Capture "usage: blkdiscard DEVICE`n`n$discardWarning`n")
Assert-Generation ($discardHelp.status -ceq 'VALID' -and $discardHelp.normalizedText.Contains($discardWarning)) 'The documented discard warning must stay in the help.'
Assert-Generation ((ConvertTo-AdbHelpPathName "shell cmd $instance") -ceq 'shell cmd android.hardware.camera.provider.ICameraProvider~2F~internal~2F~0') 'The original Binder identity must map to one safe filename.'
$explicitRule = [pscustomobject]@{
    key = "shell cmd $instance"; minApi = '24'; extractor = 'Generic'; noOutputPolicy = 'REGISTERED_NO_OUTPUT'
    helpProbes = @([pscustomobject]@{arguments=@('shell','cmd',$instance,'help');helpSwitch='help'})
}
$wmShellRule = $ruleSet.commands | Where-Object key -ceq 'shell wm shell'
$script:wmProbeCount = 0
$wmReady = Invoke-AdbGenerationEntry -Rule $wmShellRule -ApiLevel 36.1 -ExplicitHelpOnly -Runner {
    param($SerialNumber,$Arguments,$TimeoutSec)
    switch (++$script:wmProbeCount) {
        1 { return New-Capture '' }
        2 { return New-Capture "  Usage: adb shell cmd statusbar <command>`n    known commands:" }
    }
    New-Capture "  Window Manager Shell commands:`n    help`n      Print this help text."
}
Assert-Generation ($wmReady.status -ceq 'VALID' -and $wmReady.selectedAttempt -eq 2 -and
    $wmReady.attempts.Count -eq 3 -and $wmReady.attempts[1].assessment.status -ceq 'UNRESOLVED' -and
    $wmReady.helpSwitch -ceq 'help') 'A delayed child-help response must retain the silent and unrelated probes and select the valid response.'
$wmError = Invoke-AdbGenerationEntry -Rule $wmShellRule -ApiLevel 36.1 -ExplicitHelpOnly -Runner {
    param($SerialNumber,$Arguments,$TimeoutSec)
    New-Capture -LocalError 'Permission denied' -ExitCode 1
}
Assert-Generation ($wmError.attempts.Count -eq 1 -and $wmError.status -ceq 'EXECUTION_FAILED') 'A permission failure must not trigger a retry for silent successful probes.'
$silent = Invoke-AdbGenerationEntry -Rule $explicitRule -ApiLevel 35 -DiscoveryOptions $ruleSet.bareDiscovery -ExplicitHelpOnly -Runner {
    param($SerialNumber,$Arguments,$TimeoutSec)
    Assert-Generation (($Arguments -join ' ') -ceq "shell cmd $instance help") 'Bulk cmd capture must use explicit help only.'
    New-Capture
}
Assert-Generation ($silent.attempts.Count -eq 1 -and $silent.status -eq 'UNRESOLVED') 'One silent explicit invocation must not establish registered no-output.'
$cmdFixtures = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'fixtures/cmd-live-captures.json') -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($api in @('24','35')) {
    $lookup = @{}
    foreach ($fixture in @($cmdFixtures | Where-Object apiLevel -eq $api)) { $lookup[($fixture.arguments -join "`0")] = $fixture.capture }
    $cmdReplay = { param($SerialNumber,$Arguments,$TimeoutSec) if (-not $lookup.ContainsKey(($Arguments -join "`0"))) { throw 'An uncaptured cmd query was requested.' }; $lookup[($Arguments -join "`0")] }
    $cmdResult = Invoke-AdbGenerationEntry -SerialNumber simulated -ApiLevel $api -Rule $listRule -Runner $cmdReplay
    Assert-Generation ($cmdResult.status -eq 'VALID' -and $cmdResult.hasHelp -and $cmdResult.helpSwitch -ceq '') "The short no-argument cmd help must be recognized on API $api."
    Assert-Generation ($cmdResult.normalizedText.StartsWith('cmd:') -and $cmdResult.normalizedText.Contains('use -l to list')) 'The complete cmd guidance must be saved, including its no-service prefix.'
    Assert-Generation ($cmdResult.attempts[0].capture.exitCode -eq 20 -and $cmdResult.attempts[0].assessment.matchedHelpPatterns.Count -eq 1) 'A nonzero exit code must not hide configured cmd help.'
}
$unconfiguredCmd = Get-AdbGenerationAssessment -Capture (New-Capture 'cmd: no service specified; use -l to list all services' -ExitCode 20) -CommandKey 'shell other'
Assert-Generation (-not $unconfiguredCmd.hasHelp) 'The command-specific help pattern must not become a universal heuristic.'
$listRunner = { param($SerialNumber,$Arguments,$TimeoutSec) if ($Arguments[-1] -eq '-l') { New-Capture "Currently running services:`n  activity`n  package" } else { New-Capture 'No help from this query' -ExitCode 1 } }
$entry = Invoke-AdbGenerationEntry -SerialNumber simulated -ApiLevel 24 -Rule $listRule -Runner $listRunner
Assert-Generation ($entry.status -eq 'VALID_NO_HELP' -and $entry.candidates.Count -eq 2 -and $entry.candidates[0].source -eq 'LIST') 'A parent without help must still enumerate its children.'
$mixedListRunner = { param($SerialNumber,$Arguments,$TimeoutSec) if ($Arguments[-1] -eq '-l') { New-Capture "Currently running services:`n  package`n  android.hardware.foo.IFoo/../default" } else { New-Capture 'No help from this query' -ExitCode 1 } }
$mixedList = Invoke-AdbGenerationEntry -SerialNumber simulated -ApiLevel 35 -Rule $listRule -Runner $mixedListRunner
Assert-Generation ($mixedList.status -eq 'VALID_NO_HELP' -and $mixedList.candidates.Count -eq 1 -and $mixedList.discovery.unparsedCount -eq 1) 'An unsupported interface is inventory diagnostics, not a help candidate, and must not erase parent functionality.'
$failedList = Invoke-AdbGenerationEntry -SerialNumber simulated -ApiLevel 24 -Rule $listRule -Runner { param($SerialNumber,$Arguments,$TimeoutSec) New-Capture '' -TimedOut $true }
Assert-Generation ($failedList.candidates.Count -eq 0 -and $failedList.discovery.unparsedCount -eq 1 -and $failedList.status -eq 'EXECUTION_FAILED') 'Failed discovery must retain diagnostics without inventing a help candidate.'
$script:runnerCalls = 0
$runner = {
    param($SerialNumber, $Arguments, $TimeoutSec)
    $script:runnerCalls++
    if ($Arguments[-1] -eq '--help') { New-Capture -Output "unknown option --help`n$clean" -ExitCode 1 }
    else { New-Capture -Output $clean }
}
$probes = @([pscustomobject]@{arguments=@('shell','input','--help');helpSwitch='--help'}, [pscustomobject]@{arguments=@('shell','input');helpSwitch=''})
$result = Invoke-AdbGenerationCommand -SerialNumber simulated -CommandKey 'shell input' -Probes $probes -ApiMajor 19 -Runner $runner
Assert-Generation ($result.status -eq 'VALID' -and $result.helpSwitch -ceq '' -and $script:runnerCalls -eq 2) 'Prefer an allowed clean alternative and preserve the empty argument.'
$tempRoot = Join-Path $PSScriptRoot ('PowerAdb-generation-test-' + [guid]::NewGuid().ToString('N'))
try {
    $eventPath = Join-Path $tempRoot 'events.jsonl'
    Write-AdbGenerationEvent -Path $eventPath -Event PROBE_STARTED -Data @{ arguments = @('shell','example','--help') }
    $unicodeLogText = 'Unicode line 1: ' + [char]0x03BB + "`nUnicode line 2"
    Write-AdbGenerationEvent -Path $eventPath -Event PROBE_COMPLETED -Data (New-Capture $unicodeLogText -ExitCode 1)
    $events = @([IO.File]::ReadAllLines($eventPath) | ForEach-Object { $_ | ConvertFrom-Json })
    Assert-Generation ($events.Count -eq 2 -and $events[1].data.output -ceq $unicodeLogText -and $events[1].data.exitCode -eq 1) 'Execution logs must append complete JSON records and preserve multiline Unicode output.'
    Assert-Generation ([IO.File]::ReadAllBytes($eventPath)[0] -eq 123) 'Execution logs must use UTF-8 without a BOM.'
    $result.candidates = $candidates
    $saved = Save-AdbGenerationResult -Root $tempRoot -ApiLevel 19 -AvdName simulated -BuildFingerprint fixture -RulesHash fixture -Result $result
    $path = Join-Path $tempRoot 'metadata/api-19.json'
    $metadata = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
    Assert-Generation ($null -ne $metadata.commands.PSObject.Properties['input'] -and
        $null -eq $metadata.commands.PSObject.Properties['shell input']) 'API metadata must store short command keys.'
    $legacy = Read-AdbApiMetadata $path
    $legacy.commands.'shell input'.candidates[0].reviewStatus = 'REJECTED'
    Write-AdbGenerationJson -Path $path -Value $legacy
    [void](Save-AdbGenerationResult -Root $tempRoot -ApiLevel 19 -AvdName simulated -BuildFingerprint fixture -RulesHash fixture -Result $result)
    Update-AdbGenerationReviewIndex -Root $tempRoot
    $index = Get-Content -LiteralPath (Join-Path $tempRoot 'metadata/subcommand-review.json') -Raw | ConvertFrom-Json
    Assert-Generation ($index.pending.Count -eq 1 -and $index.pending[0].name -eq 'system-server') 'Manual decisions must survive regeneration of the review queue.'
    Assert-Generation (Test-Path -LiteralPath (Join-Path $tempRoot '.raw-adb-help/19/shell/input/input.txt')) 'Normalized help must be written separately from captures.'
    $bytes = [IO.File]::ReadAllBytes((Join-Path $tempRoot '.raw-adb-help/19/shell/input/input.txt'))
    Assert-Generation ($bytes[0] -ne 239 -and $bytes[-1] -eq 10 -and $bytes[-2] -ne 10) 'Documents need UTF-8 without BOM and exactly one trailing LF.'
    $argumentScript = Join-Path $tempRoot 'argument fixture.ps1'
    Write-AdbGenerationText -Path $argumentScript -Text 'param([string]$Value) [Console]::Write($Value)'
    $argumentValue = 'a"b\ c\'
    $roundTrip = & $module { param($Path,$Value) Invoke-GenerationProcess -FilePath 'powershell.exe' -Arguments @('-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$Path,'-Value',$Value) -TimeoutSec 10 } $argumentScript $argumentValue
    Assert-Generation ($roundTrip.output -ceq $argumentValue) ("Native argument quoting must preserve quotes, spaces and trailing backslashes. Capture: " + ($roundTrip | ConvertTo-Json -Compress))
    Assert-Generation (Test-AdbGenerationCache -Root $tempRoot -ApiLevel 19 -CommandKey 'shell input' -AvdName simulated -BuildFingerprint fixture -RulesHash fixture) 'A complete unchanged capture should be reusable.'
    Assert-Generation (-not (Test-AdbGenerationCache -Root $tempRoot -ApiLevel 19 -CommandKey 'shell input' -AvdName simulated -BuildFingerprint fixture -RulesHash changed)) 'Rules changes must invalidate the cache.'
    $cachedChannel = Save-AdbGenerationResult -Root $tempRoot -ApiLevel 33 -AvdName simulated -BuildFingerprint fixture -RulesHash fixture -Result $stderrHelp
    Assert-Generation ($cachedChannel.helpChannel -ceq 'STDERR' -and (Test-AdbGenerationCache -Root $tempRoot -ApiLevel 33 -CommandKey 'shell input' -AvdName simulated -BuildFingerprint fixture -RulesHash fixture)) 'The verified channel must be stored with the reusable observation.'
    $unresolved = Invoke-AdbGenerationCommand -SerialNumber simulated -CommandKey 'shell input' -Probes @($probes[0]) -ApiMajor 19 -Runner { param($SerialNumber,$Arguments,$TimeoutSec) New-Capture 'unknown option --help' -ExitCode 1 }
    $saved = Save-AdbGenerationResult -Root $tempRoot -ApiLevel 19 -AvdName simulated -BuildFingerprint fixture -RulesHash fixture -Result $unresolved
    Assert-Generation ($saved.candidates.Count -eq 2 -and -not $saved.candidates[0].observedInCurrentCapture) 'Previously discovered candidates must survive a later failed capture.'
    Assert-Generation (-not (Test-Path -LiteralPath (Join-Path $tempRoot '.raw-adb-help/19/shell/input/input.txt'))) 'A failed new capture must not leave a stale normalized help file.'
    foreach ($terminalStatus in @('VALID_NO_HELP', 'MISSING_IMPLEMENTATION', 'NOT_FOUND')) {
        $noHelp = Invoke-AdbGenerationCommand -SerialNumber simulated -CommandKey 'shell example' -Probes @($probes[0]) -ApiMajor 19 -Runner { param($SerialNumber,$Arguments,$TimeoutSec) New-Capture '' }
        $noHelp.status = $terminalStatus
        $noHelp.hasHelp = $false
        $noHelpRoot = Join-Path $tempRoot $terminalStatus
        $emptyEntry = Save-AdbGenerationResult -Root $noHelpRoot -ApiLevel 19 -AvdName simulated -BuildFingerprint fixture -RulesHash fixture -Result $noHelp
        $emptyPath = Join-Path $noHelpRoot ('.raw-adb-help/19/' + $emptyEntry.document)
        Assert-Generation ($null -ne $emptyEntry.document -and (Test-Path -LiteralPath $emptyPath) -and (Get-Item -LiteralPath $emptyPath).Length -eq 0) "$terminalStatus must create a zero-byte document without a BOM or newline."
        Assert-Generation ($emptyEntry.documentHash -eq (Get-AdbGenerationHash '') -and (Test-AdbGenerationCache -Root $noHelpRoot -ApiLevel 19 -CommandKey 'shell example' -AvdName simulated -BuildFingerprint fixture -RulesHash fixture)) "$terminalStatus must hash and cache the empty document."
        Write-AdbGenerationText -Path $emptyPath -Text 'stale help'
        Assert-Generation (-not (Test-AdbGenerationCache -Root $noHelpRoot -ApiLevel 19 -CommandKey 'shell example' -AvdName simulated -BuildFingerprint fixture -RulesHash fixture)) 'Changes to an empty document must invalidate the cache.'
        [void](Save-AdbGenerationResult -Root $noHelpRoot -ApiLevel 19 -AvdName simulated -BuildFingerprint fixture -RulesHash fixture -Result $noHelp)
        Assert-Generation ((Get-Item -LiteralPath $emptyPath).Length -eq 0) 'A confirmed no-help result must truncate stale help to zero bytes.'
    }
    $timedOutResult = Invoke-AdbGenerationCommand -SerialNumber simulated -CommandKey 'shell input' -Probes @($probes[0]) -ApiMajor 19 -Runner { param($SerialNumber,$Arguments,$TimeoutSec) New-Capture '' -TimedOut $true }
    $failedEntry = Save-AdbGenerationResult -Root $tempRoot -ApiLevel 19 -AvdName simulated -BuildFingerprint fixture -RulesHash fixture -Result $timedOutResult
    Assert-Generation ($null -eq $failedEntry.document -and -not (Test-Path -LiteralPath (Join-Path $tempRoot '.raw-adb-help/19/shell/input/input.txt'))) 'A timeout must not produce an empty document suggesting a terminal no-help result.'
    $fakeAvd = Join-Path $tempRoot 'avd'
    [void][IO.Directory]::CreateDirectory($fakeAvd)
    Write-AdbGenerationText -Path (Join-Path $fakeAvd 'Offline_API_19.ini') -Text "target=android-19`n"
    Write-AdbGenerationText -Path (Join-Path $fakeAvd 'Offline_API_35.ini') -Text "target=android-35`n"
    function Start-Process { throw 'A planning test attempted to start a process.' }
    function adb { throw 'A planning test attempted to invoke adb.' }
    function emulator { throw 'A planning test attempted to invoke emulator.' }
    $plan = @(& (Join-Path $PSScriptRoot '../scripts/Export-RawAdbData.ps1') -ApiLevels 19 -CommandFilter input -AvdDirectory $fakeAvd)
    Assert-Generation ($plan.Count -eq 1 -and $plan[0].command -eq 'shell input') 'Default script mode must only build a plan.'
    $whatIfPlan = @(& (Join-Path $PSScriptRoot '../scripts/Export-RawAdbData.ps1') -ApiLevels 19 -CommandFilter input -AvdDirectory $fakeAvd -Execute -WhatIf)
    $aheadPlanOptions = @{ ApiLevels=@(19,35); CommandFilter=@('input'); AvdDirectory=$fakeAvd; ReadOnly=$true }
    $serialPlan = @(& (Join-Path $PSScriptRoot '../scripts/Export-RawAdbData.ps1') @aheadPlanOptions)
    $aheadPlan = @(& (Join-Path $PSScriptRoot '../scripts/Export-RawAdbData.ps1') @aheadPlanOptions -StartNextAvd -Execute -WhatIf)
    Assert-Generation ($aheadPlan.Count -eq 2 -and
        ($aheadPlan | ConvertTo-Json -Depth 8 -Compress) -ceq ($serialPlan | ConvertTo-Json -Depth 8 -Compress)) 'Starting one AVD ahead must preserve the capture plan and WhatIf.'
    $cmdPlan = @(& (Join-Path $PSScriptRoot '../scripts/Export-RawAdbData.ps1') -ApiLevels @() -AllCmdServices -AvdDirectory $fakeAvd)
    Assert-Generation ($cmdPlan.Count -eq 1 -and $cmdPlan[0].apiLevel -eq '35' -and
        $cmdPlan[0].command -ceq 'shell cmd' -and $cmdPlan[0].allCmdServices -and $cmdPlan[0].listQuery -ceq 'shell cmd -l') 'Bulk cmd mode must select the configured list rule on supported APIs only.'
    $dumpPlan = @(& (Join-Path $PSScriptRoot '../scripts/Export-RawAdbData.ps1') -ApiLevels 35 -AllDumpsysServices -AvdDirectory $fakeAvd)
    Assert-Generation ($dumpPlan.Count -eq 1 -and $dumpPlan[0].command -ceq 'shell dumpsys' -and
        $dumpPlan[0].allDumpsysServices -and $dumpPlan[0].listQuery -ceq 'shell dumpsys -l') 'Bulk dumpsys mode must plan the service inventory.'
    Write-AdbGenerationText -Path (Join-Path $fakeAvd 'Offline_API_16.ini') -Text "target=android-16`n"
    $legacyPlan = @(& (Join-Path $PSScriptRoot '../scripts/Export-RawAdbData.ps1') -ApiLevels 16 -AllDumpsysServices -AvdDirectory $fakeAvd)
    Assert-Generation ($legacyPlan.Count -eq 1 -and $legacyPlan[0].listQuery -ceq 'shell service list') 'Legacy dumpsys must plan the service list query.'
    $toyboxPlan = @(& (Join-Path $PSScriptRoot '../scripts/Export-RawAdbData.ps1') -ApiLevels 35 -AllToyboxApplets -AvdDirectory $fakeAvd)
    Assert-Generation ($toyboxPlan.Count -eq 1 -and $toyboxPlan[0].allToyboxApplets -and
        !$toyboxPlan[0].bareDiscovery -and $toyboxPlan[0].listQuery -ceq 'shell toybox') 'Bulk Toybox mode must plan only the explicit help and inventory queries.'
    Write-AdbGenerationText -Path (Join-Path $fakeAvd 'Offline_API_28.ini') -Text "target=android-28`n"
    $postCommand = 'shell cmd notification post'
    $postPlan = @(& (Join-Path $PSScriptRoot '../scripts/Export-RawAdbData.ps1') -ApiLevels 28,35 -CommandFilter cmd -ChildFilter $postCommand -AvdDirectory $fakeAvd)
    $post = @($postPlan | Where-Object command -ceq $postCommand)
    Assert-Generation ($post.Count -eq 1 -and $post[0].apiLevel -ceq '35' -and !$post[0].bareDiscovery -and
        @($post[0].helpQueries).Count -eq 1 -and $post[0].helpQueries[0] -ceq "$postCommand --help") 'A configured deeper child must use its explicit help invocation only within its supported API range.'
    $unknownPostPlan = @(& (Join-Path $PSScriptRoot '../scripts/Export-RawAdbData.ps1') -ApiLevels 35 -CommandFilter cmd -ChildFilter 'shell cmd notification unreviewed' -AvdDirectory $fakeAvd)
    Assert-Generation ($unknownPostPlan.Count -eq 1 -and $unknownPostPlan[0].command -ceq 'shell cmd') 'A child filter must not synthesize an unconfigured deeper invocation.'
    $svcWrapperNames = 'shell svc bluetooth', 'shell svc data', 'shell svc wifi'
    $svcPlan = @(& (Join-Path $PSScriptRoot '../scripts/Export-RawAdbData.ps1') -ApiLevels 28,35 -CommandFilter svc -ChildFilter $svcWrapperNames -AvdDirectory $fakeAvd)
    $wrapperRows = @($svcPlan | Where-Object { $_.command -cin $svcWrapperNames })
    Assert-Generation ($wrapperRows.Count -eq 3 -and @($wrapperRows | Where-Object {
        $_.apiLevel -cne '35' -or $_.bareDiscovery -or $_.helpQueries.Count -ne 1 -or $_.helpQueries[0] -cne $_.command
    }).Count -eq 0) 'Svc wrapper children must use only their configured usage probe on the matching APIs.'
    Assert-Generation ($whatIfPlan.Count -eq 1) 'WhatIf must avoid invoking any device tool even with Execute.'
    $filePlan = & $module { param($Script,$AvdPath) Invoke-GenerationProcess -FilePath 'powershell.exe' -Arguments @('-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$Script,'-ApiLevels','19','-CommandFilter','input','-AvdDirectory',$AvdPath) -TimeoutSec 10 } (Join-Path $PSScriptRoot '../scripts/Export-RawAdbData.ps1') $fakeAvd
    Assert-Generation ($filePlan.exitCode -eq 0 -and $filePlan.output.Contains('shell input') -and $filePlan.output.Contains('No adb or emulator was invoked')) 'Windows PowerShell -File must resolve default paths and only plan.'
    $eligibilityRoot = Join-Path $tempRoot 'help-eligibility'
    $missingProbe = [pscustomobject]@{arguments=@('shell','cmd','notification','help');helpSwitch='help'}
    $missingChild = Invoke-AdbGenerationCommand -SerialNumber simulated -CommandKey 'shell cmd notification' -Probes @($missingProbe) -ApiMajor 24 -Runner { param($SerialNumber,$Arguments,$TimeoutSec) New-Capture 'No shell command implementation.' -ExitCode 1 }
    [void](Save-AdbGenerationResult -Root $eligibilityRoot -ApiLevel 24 -AvdName simulated -BuildFingerprint fixture -RulesHash fixture -Result $missingChild)
    $parentProbe = [pscustomobject]@{arguments=@('shell','cmd');helpSwitch=''}
    $parentResult = Invoke-AdbGenerationCommand -SerialNumber simulated -CommandKey 'shell cmd' -Probes @($parentProbe) -ApiMajor 24 -Runner { param($SerialNumber,$Arguments,$TimeoutSec) New-Capture 'usage: cmd' }
    $parentResult.candidates = @(Find-AdbGenerationSubcommands -Text '  notification' -Parent 'shell cmd' -ApiLevel 24 -Source LIST -Extractor Cmd -HasChildHelpMechanism)
    $parentEntry = Save-AdbGenerationResult -Root $eligibilityRoot -ApiLevel 24 -AvdName simulated -BuildFingerprint fixture -RulesHash fixture -Result $parentResult
    Assert-Generation (-not $parentEntry.candidates[0].helpEligible -and $parentEntry.candidates[0].helpStatus -eq 'MISSING_IMPLEMENTATION') 'A child known not to provide help must be excluded from help discovery review.'
    Update-AdbGenerationReviewIndex -Root $eligibilityRoot
    $helpQueue = Get-Content -LiteralPath (Join-Path $eligibilityRoot 'metadata/subcommand-review.json') -Raw | ConvertFrom-Json
    Assert-Generation ($helpQueue.pending.Count -eq 0) 'An unsupported child must not return to the pending queue.'
} finally {
    # Only delete the absolute, uniquely named test directory under this test workspace.
    $resolved = [IO.Path]::GetFullPath($tempRoot)
    $tempBase = [IO.Path]::GetFullPath($PSScriptRoot) + [IO.Path]::DirectorySeparatorChar
    if ($resolved.StartsWith($tempBase, [StringComparison]::OrdinalIgnoreCase) -and (Split-Path $resolved -Leaf) -like 'PowerAdb-generation-test-*') {
        if (Test-Path -LiteralPath $resolved) { Remove-Item -LiteralPath $resolved -Recurse -Force }
    }
}
Write-Output "$script:checks offline checks passed. No adb or emulator was invoked."
