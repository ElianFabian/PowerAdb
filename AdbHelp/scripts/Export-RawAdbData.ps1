#Requires -Version 5.1
<#
.SYNOPSIS
    Plans ADB help generation and executes it only with -Execute.
.DESCRIPTION
    Default selection: input, content, svc and dumpsys on API 19, 24 and 35.
    Planning reads local AVD files and never invokes adb or emulator.
    Select individual children with ChildFilter or current cmd services with AllCmdServices.
    ChildFilter can select a configured explicit help rule beneath a selected parent.
.PARAMETER AllCmdServices
    Discover services through cmd -l and use the configured service help probes.
    When CommandFilter is omitted, only cmd is selected. MaxChildren can limit the batch per API.
.PARAMETER AllDumpsysServices
    Discover services through the API's service list and test the configured help switches for each listed service.
    MaxChildren can limit the batch per API. ChildFilter can select specific listed services instead.
.PARAMETER AllToyboxApplets
    Discover applets through toybox and request each applet's help with toybox --help NAME.
    MaxChildren can limit the batch per API. This mode never invokes an applet directly.
.PARAMETER InventoryOnly
    Collect typed directory listings from /system/bin and /system/xbin without probing binary help.
    Newly launched emulators use read-only mode.
.PARAMETER ReadOnly
    Launch owned emulators in read-only mode.
.PARAMETER StartNextAvd
    Start one AVD ahead on a second port pair while collecting the current AVD.
.EXAMPLE
    .\Export-RawAdbData.ps1 -ApiLevels 19,24,35 -CommandFilter input,content,svc,dumpsys
    Displays a plan only.
.EXAMPLE
    .\Export-RawAdbData.ps1 -InventoryOnly -ApiLevels @() -Root .\.raw-adb-help\full-command-inventory -Execute
    Collects the two directory listings from each configured API level in the supported range.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string[]]$ApiLevels = @('19', '24', '35'),
    [string]$MinApi = '16',
    [string]$MaxApi = '37.1',
    [string[]]$CommandFilter = @('input', 'content', 'svc', 'dumpsys'),
    [string[]]$ChildFilter = @(),
    [ValidateRange(0, 2147483647)][int]$MaxChildren,
    [switch]$AllCmdServices,
    [switch]$AllDumpsysServices,
    [switch]$AllToyboxApplets,
    [string[]]$AvdName = @(),
    [ValidatePattern('^emulator-\d+$')][string]$ExistingSerial,
    [string]$AvdDirectory,
    [string]$SdkRoot,
    [string]$Root,
    [string]$RulesPath,
    [ValidateRange(1, 3600)][int]$TimeoutSec = 10,
    [ValidateRange(1, 3600)][int]$BootTimeoutSec = 300,
    [ValidateRange(5554, 5682)][int]$EmulatorPort = 5580,
    [switch]$SkipExisting = $true,
    [switch]$RefreshDiscovery,
    [switch]$RetryHelpAsRoot,
    [switch]$InventoryOnly,
    [switch]$ReadOnly,
    [switch]$StartNextAvd,
    [switch]$Execute
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Root)) { $Root = Join-Path $PSScriptRoot '../.raw-adb-help/default' }
if ([string]::IsNullOrWhiteSpace($RulesPath)) { $RulesPath = Join-Path $PSScriptRoot '../config/AdbGenerationRules.json' }
$serviceFamilies = @(if ($AllCmdServices) { 'cmd' }; if ($AllDumpsysServices) { 'dumpsys' }; if ($AllToyboxApplets) { 'toybox' })
if (!$PSBoundParameters.ContainsKey('MaxChildren')) { $MaxChildren = if ($serviceFamilies.Count) { [int]::MaxValue } else { 3 } }
if ($serviceFamilies.Count -and !$PSBoundParameters.ContainsKey('CommandFilter')) { $CommandFilter = $serviceFamilies }
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Generation.psm1') -Force -WarningAction SilentlyContinue
$OutputEncoding = New-Object Text.UTF8Encoding($false)
[Console]::OutputEncoding = $OutputEncoding
function Get-RuleValue {
    param($Object, [string]$Name, $Default = $null)
    if ($null -ne $Object -and $Object.PSObject.Properties[$Name]) { return $Object.$Name }
    return $Default
}
function ConvertTo-ApiVersion {
    param([string]$Value)
    if ($Value -notmatch '^\d+(?:\.\d+)?$') { throw "Invalid API level: $Value" }
    if ($Value -notmatch '\.') { $Value += '.0' }
    return [version]$Value
}
function Test-RuleApi {
    param($Rule, [string]$Api)
    return (ConvertTo-ApiVersion $Api) -ge (ConvertTo-ApiVersion $Rule.minApi) -and
        (ConvertTo-ApiVersion $Api) -le (ConvertTo-ApiVersion (Get-RuleValue $Rule 'maxApi' '999.0'))
}
function Test-GenerationPortsAvailable {
    param([int]$BasePort)
    foreach ($port in @($BasePort, ($BasePort + 1))) {
        $listener = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Loopback), $port
        try { $listener.Start() }
        catch [Net.Sockets.SocketException] { return $false }
        finally { $listener.Stop() }
    }
    return $true
}
foreach ($name in @('ApiLevels', 'CommandFilter', 'ChildFilter', 'AvdName')) {
    $items = @(Get-Variable -Name $name -ValueOnly)
    Set-Variable -Name $name -Value @($items | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_.Length -gt 0 }) -WhatIf:$false -Confirm:$false
}
if ($EmulatorPort % 2 -ne 0) { throw 'EmulatorPort must be even.' }
if ($StartNextAvd -and $ExistingSerial) {
    throw 'StartNextAvd requires emulators launched by this run.'
}
if ($AllCmdServices -and ($InventoryOnly -or $ChildFilter.Count)) { throw 'AllCmdServices requires help generation without a ChildFilter.' }
if ($AllDumpsysServices -and ($InventoryOnly -or $ChildFilter.Count)) { throw 'AllDumpsysServices requires help generation without a ChildFilter.' }
if ($AllToyboxApplets -and ($InventoryOnly -or $ChildFilter.Count)) { throw 'AllToyboxApplets requires help generation without a ChildFilter.' }
$rulesText = Get-Content -LiteralPath $RulesPath -Raw -Encoding UTF8
$rules = $rulesText | ConvertFrom-Json
if ($rules.schemaVersion -ne 1) { throw 'Unsupported generation rules schema.' }
$discoveryOptions = Get-RuleValue $rules 'bareDiscovery' ([pscustomobject]@{ enabled = $false })
if ([bool](Get-RuleValue $discoveryOptions 'enabled' $false)) {
    if ([int]$discoveryOptions.sampleCharacters -lt 1 -or [int]$discoveryOptions.sampleCharacters -gt 1000000 -or [int]$discoveryOptions.maxOutputBytes -lt [int]$discoveryOptions.sampleCharacters -or [int]$discoveryOptions.maxOutputBytes -gt 67108864) { throw 'Invalid discovery sample or output budget.' }
}
foreach ($rule in $rules.commands) {
    foreach ($pattern in @(Get-RuleValue $rule 'helpPatterns' @())) {
        [void][regex]::new($pattern, [Text.RegularExpressions.RegexOptions]::None, [TimeSpan]::FromMilliseconds(250))
    }
    foreach ($probe in @(Get-RuleValue $rule 'helpProbes' @())) {
        $pattern = Get-RuleValue $probe 'logcatHelpPattern'
        $tag = Get-RuleValue $probe 'logcatHelpTag'
        if ($tag -and (!$pattern -or $tag -cnotmatch '^[a-zA-Z0-9_][a-zA-Z0-9_.-]*$')) {
            throw "Invalid logcat help tag for $($rule.key)."
        }
        if ($pattern) {
            if (!(Get-RuleValue $rule 'explicitHelpOnly' $false) -or $rule.key -cnotmatch '^shell [a-zA-Z0-9_][a-zA-Z0-9_.-]*$' -or
                ($probe.arguments -join ' ') -cne $rule.key -or $probe.helpSwitch -cne '') {
                throw "Logcat help must be an explicit bare probe for $($rule.key)."
            }
            [void][regex]::new($pattern, [Text.RegularExpressions.RegexOptions]::None, [TimeSpan]::FromMilliseconds(250))
        }
    }
}
$rulesHash = Get-AdbGenerationHash $rulesText
$selectedRules = @($rules.commands | Where-Object { $CommandFilter.Count -eq 0 -or $_.key -in $CommandFilter -or ($_.key -replace '^shell ', '') -in $CommandFilter })
foreach ($filter in $CommandFilter) {
    if (@($selectedRules | Where-Object { $_.key -eq $filter -or ($_.key -replace '^shell ', '') -eq $filter }).Count -eq 0) {
        $binary = $filter -replace '^shell ', ''
        if (-not [bool](Get-RuleValue $discoveryOptions 'enabled' $false) -or $binary -notmatch '^[a-zA-Z0-9_][a-zA-Z0-9_.-]*$') { throw "No configured generation rule for '$filter'." }
        $operational = @(@(Get-RuleValue $discoveryOptions 'exclusions' @()) | Where-Object command -eq "shell $binary").Count -gt 0
        $selectedRules += [pscustomobject]@{ key = "shell $binary"; minApi = '16'; discoveryType = 'SINGLE'; extractor = 'Generic';
            helpProbes = $(if ($operational) { @() } else { @([pscustomobject]@{ arguments = @('shell',$binary,'--help'); helpSwitch = '--help' }) }) }
    }
}
if ($ChildFilter.Count) {
    $parentKeys = @($selectedRules | ForEach-Object key)
    $selectedRules += @($rules.commands | Where-Object {
        $candidate = $_
        $candidate.key -cin $ChildFilter -and $candidate.key -cnotin $parentKeys -and
            (Get-RuleValue $candidate 'explicitHelpOnly' $false) -and
            @($parentKeys | Where-Object { $candidate.key.StartsWith("$_ ", [StringComparison]::Ordinal) }).Count -gt 0
    })
}
if ($AllCmdServices) {
    $cmdRules = @($selectedRules | Where-Object key -ceq 'shell cmd')
    if (!$cmdRules.Count) { throw 'AllCmdServices requires cmd in the command selection.' }
    foreach ($cmdRule in $cmdRules) {
        if ($cmdRule.extractor -cne 'Cmd' -or ($cmdRule.listArguments -join ' ') -cne 'shell cmd -l' -or
            ($cmdRule.childHelpTemplate -join ' ') -cne 'shell cmd {name} help' -or $cmdRule.childHelpSwitch -cne 'help') {
            throw 'AllCmdServices requires the registered cmd list and explicit service-help rules.'
        }
    }
}
if ($AllDumpsysServices -and !(@($selectedRules | Where-Object key -ceq 'shell dumpsys').Count)) {
    throw 'AllDumpsysServices requires dumpsys in the command selection.'
}
if ($AllToyboxApplets) {
    $toyboxRules = @($selectedRules | Where-Object key -ceq 'shell toybox')
    if (!$toyboxRules.Count) { throw 'AllToyboxApplets requires toybox in the command selection.' }
    foreach ($rule in $toyboxRules) {
        if ($rule.extractor -cne 'Toybox' -or ($rule.listArguments -join ' ') -cne 'shell toybox' -or
            ($rule.childHelpTemplate -join ' ') -cne 'shell toybox --help {name}' -or
            @(Get-RuleValue $rule 'serviceHelpSwitches' @()).Count) {
            throw 'AllToyboxApplets requires the registered Toybox inventory and applet help template.'
        }
    }
}
$avds = @(Get-AdbGenerationAvd -AvdDirectory $AvdDirectory -SdkRoot $SdkRoot | Where-Object {
    $null -ne $_.apiLevel -and (ConvertTo-ApiVersion $_.apiLevel) -ge (ConvertTo-ApiVersion $MinApi) -and
    (ConvertTo-ApiVersion $_.apiLevel) -le (ConvertTo-ApiVersion $MaxApi) -and
    ($ApiLevels.Count -eq 0 -or (ConvertTo-ApiVersion $_.apiLevel).ToString() -in @($ApiLevels | ForEach-Object { (ConvertTo-ApiVersion $_).ToString() })) -and
    ($AvdName.Count -eq 0 -or $_.avdName -in $AvdName)
} | Sort-Object { ConvertTo-ApiVersion $_.apiLevel })
foreach ($api in $ApiLevels) {
    if (@($avds | Where-Object { (ConvertTo-ApiVersion $_.apiLevel) -eq (ConvertTo-ApiVersion $api) }).Count -eq 0) { Write-Warning "No configured AVD selected for API $api." }
}
$plan = @(foreach ($avd in $avds) {
    foreach ($rule in $selectedRules) {
        if (-not (Test-RuleApi $rule $avd.apiLevel)) { continue }
        $discoverBare = [bool](Get-RuleValue $discoveryOptions 'enabled' $false) -and
            -not (Get-RuleValue $rule 'explicitHelpOnly' $false)
        $leafCommand = 'shell ' + @($rule.key -split ' ')[-1]
        $exclusion = @(Get-RuleValue $discoveryOptions 'exclusions' @()) |
            Where-Object { $_.command -eq $rule.key -or $_.command -eq $leafCommand } |
            Select-Object -First 1
        $exclusionReason = Get-RuleValue $exclusion 'reason' ''
        $helpQueries = @($rule.helpProbes | ForEach-Object { $_.arguments -join ' ' } |
            Where-Object { -not ($discoverBare -and $exclusionReason -and $_ -ceq $rule.key) })
        $listQuery = @(Get-RuleValue $rule 'listArguments' @()) -join ' '
        if ($rule.key -ceq 'shell dumpsys' -and $avd.apiLevel -cin '16', '17', '18' -and $listQuery -ceq 'shell dumpsys -l') {
            $listQuery = 'shell service list'
        }
        $row = [pscustomobject]@{ avdName = $avd.avdName; apiLevel = $avd.apiLevel; command = $rule.key;
            bareDiscovery = $discoverBare -and -not $exclusionReason;
            bareExclusionReason = $exclusionReason;
            helpQueries = $helpQueries;
            discoveryType = $rule.discoveryType; listQuery = $listQuery;
            selectedChildren = @($ChildFilter | Where-Object { $_.StartsWith($rule.key + ' ', [StringComparison]::Ordinal) })
            allCmdServices = [bool]$AllCmdServices -and $rule.key -ceq 'shell cmd';
            allDumpsysServices = [bool]$AllDumpsysServices -and $rule.key -ceq 'shell dumpsys';
            allToyboxApplets = [bool]$AllToyboxApplets -and $rule.key -ceq 'shell toybox' }
        if (@($rule.helpProbes | Where-Object { Get-RuleValue $_ 'logcatHelpPattern' }).Count) {
            $row | Add-Member -NotePropertyName helpChannel -NotePropertyValue 'SHELL_OR_PID_SCOPED_LOGCAT'
        }
        $row
    }
})
if (-not $Execute -or $WhatIfPreference) {
    if ($InventoryOnly) { $avds | Select-Object avdName, apiLevel }
    else { $plan }
    Write-Host 'Plan only. No adb or emulator was invoked.'
    return
}
if ($avds.Count -eq 0) { throw 'No AVD matches the requested selection.' }
if (!$InventoryOnly) {
    $avds = @($avds | Where-Object apiLevel -in $plan.apiLevel)
    if (!$avds.Count) { throw 'No selected AVD has an applicable generation rule.' }
}
if ($RetryHelpAsRoot -and $ExistingSerial) { throw 'Root help retries require an emulator started by this run.' }
if ($ExistingSerial -and $avds.Count -ne 1) { throw 'ExistingSerial requires exactly one selected AVD.' }
foreach ($avd in $avds) {
    $activeRules = @($selectedRules | Where-Object { Test-RuleApi $_ $avd.apiLevel })
    if (@($activeRules | Group-Object key | Where-Object Count -gt 1).Count -gt 0) { throw "Overlapping generation rules for API $($avd.apiLevel)." }
}
if (@($avds | Group-Object { (ConvertTo-ApiVersion $_.apiLevel).ToString() } | Where-Object Count -gt 1).Count -gt 0) { throw 'Select one AVD per API with -AvdName.' }
$adbPath = (Get-Command adb -CommandType Application -ErrorAction Stop).Source
$emulatorPath = (Get-Command emulator -CommandType Application -ErrorAction Stop).Source
$runId = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
$runRoot = Join-Path $Root ".raw-adb-help/runs/$runId"
$runLogPath = Join-Path $runRoot 'events.jsonl'
$metricCases = New-Object 'System.Collections.Generic.List[object]'
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.ExternalEvidence.psm1')
$externalEvidence = Read-AdbHelpExternalEvidence
$commandSources = Read-AdbCommandSources
$baselineHelp = @{}
foreach ($item in $plan) {
    $path = Join-Path $Root "metadata/api-$($item.apiLevel).json"
    if (Test-Path -LiteralPath $path) {
        $metadata = Read-AdbApiMetadata $path
        $entry = Get-RuleValue $metadata.commands $item.command
        $baselineHelp["$($item.apiLevel)|$($item.command)"] = (Get-RuleValue $entry 'status' '') -in @('VALID','VALID_WITH_DIAGNOSTICS') -and $null -ne (Get-RuleValue $entry 'document')
        $baselineChildren = if ($item.allCmdServices -or $item.allDumpsysServices -or $item.allToyboxApplets) {
            @($metadata.commands.PSObject.Properties | ForEach-Object Name | Where-Object { $_.StartsWith($item.command + ' ', [StringComparison]::Ordinal) })
        } else { $ChildFilter }
        foreach ($childKey in $baselineChildren) {
            $childEntry = Get-RuleValue $metadata.commands $childKey
            $baselineHelp["$($item.apiLevel)|$childKey"] = (Get-RuleValue $childEntry 'status' '') -in @('VALID','VALID_WITH_DIAGNOSTICS') -and $null -ne (Get-RuleValue $childEntry 'document')
        }
    }
}
function Add-GenerationMetric {
    param([string]$ApiLevel,[string]$Command,$Entry,[string]$Source,[int]$CacheHits,[int]$ProbesExecuted)
    $document = Get-RuleValue $Entry 'document'
    $length = if ($null -ne $document) { (Get-Item -LiteralPath (Join-Path $Root ".raw-adb-help/$ApiLevel/$document")).Length } else { 0 }
    $case = [ordered]@{ apiLevel = $ApiLevel; command = $Command; status = $Entry.status;
        document = $document; documentBytes = $length; source = $Source; probeCacheHits = $CacheHits; probesExecuted = $ProbesExecuted;
        knownHelpBefore = [bool]$baselineHelp["$ApiLevel|$Command"] }
    $evidence = $externalEvidence[(Get-AdbHelpExternalEvidenceKey $Command $ApiLevel)]
    if ($evidence) {
        $case.externalEvidence = $evidence
    }
    $metricCases.Add([pscustomobject]$case)
}
Write-AdbGenerationEvent -Path $runLogPath -Event RUN_STARTED -Data @{ runId = $runId; rulesHash = $rulesHash; plan = $plan; timeoutSec = $TimeoutSec; bootTimeoutSec = $BootTimeoutSec; startNextAvd = [bool]$StartNextAvd }
Write-Host "Execution log: $runLogPath"
$runner = {
    param($SerialNumber, $Arguments, $TimeoutSec, $CaptureOptions = @{})
    Write-AdbGenerationEvent -Path $runLogPath -Event PROBE_STARTED -Data @{ serial = $SerialNumber; arguments = $Arguments; timeoutSec = $TimeoutSec }
    $capture = Invoke-AdbGenerationProbe -SerialNumber $SerialNumber -Arguments $Arguments -TimeoutSec $TimeoutSec -AdbPath $adbPath -CaptureOptions $CaptureOptions
    Write-AdbGenerationEvent -Path $runLogPath -Event PROBE_COMPLETED -Data $capture
    return $capture
}
function Wait-GenerationShellUid {
    param([string]$ExpectedUid)
    $watch = [Diagnostics.Stopwatch]::StartNew()
    do {
        $probe = & $runner -SerialNumber $serial -Arguments @('shell','id','-u') -TimeoutSec 2
        if (-not $probe.incomplete -and -not $probe.timedOut -and $probe.exitCode -eq 0 -and
            -not $probe.localError -and $probe.output.Trim() -ceq $ExpectedUid) { return $true }
        Start-Sleep -Milliseconds 500
    } while ($watch.Elapsed.TotalSeconds -lt 15)
    return $false
}
function Get-GenerationTypedInventory {
    param([string]$Directory)
    $capture = & $runner -SerialNumber $serial -Arguments @(Get-AdbGenerationTypedInventoryArguments $Directory) -TimeoutSec $TimeoutSec
    $lines = @(($capture.output -split '\r+\n|\n') | Where-Object { $_ })
    $entries = [Collections.Generic.List[string]]::new()
    $directories = [Collections.Generic.List[string]]::new()
    $issues = [Collections.Generic.List[string]]::new()
    $state = if ($lines.Count -and $lines[0] -cin 'PRESENT','ABSENT','UNREADABLE') { $lines[0] } else { 'UNKNOWN' }
    if ($state -eq 'UNREADABLE' -or $state -eq 'UNKNOWN') { $issues.Add($state) }
    foreach ($line in ($lines | Select-Object -Skip 1)) {
        if ($state -ne 'PRESENT' -or $line -cnotmatch '^(D|N):([a-zA-Z0-9_.+-]+|\[)$') {
            $issues.Add($line)
            continue
        }
        if ($Matches[1] -ceq 'D') { $directories.Add($Matches[2]) }
        else { $entries.Add($Matches[2]) }
    }
    if ($capture.localError) { $issues.Add($capture.localError) }
    $complete = $issues.Count -eq 0 -and -not $capture.incomplete -and -not $capture.timedOut -and $capture.exitCode -eq 0
    $capture | Add-Member -NotePropertyName inventory -NotePropertyValue ([pscustomobject]@{
        state=$state; complete=$complete; usable=$complete -and $state -eq 'PRESENT'
        names=$entries.ToArray(); directories=$directories.ToArray(); issues=$issues.ToArray()
    })
    $capture
}
function Add-GenerationRootHelp {
    param($Result, $Rule)
    if (-not $RetryHelpAsRoot -or -not $ownsSerial -or $null -eq $process -or $process.HasExited) { return }
    $major = [int]($avd.apiLevel -split '\.')[0]
    Add-AdbGenerationListedPathDenial -Result $Result -Rule $Rule -SerialNumber $serial -ApiMajor $major -TimeoutSec $TimeoutSec -Runner $runner
    if ($Result.status -ne 'EXECUTION_FAILED') { return }
    $denied = $Result.attempts | Where-Object {
        ($_.helpSwitch -or (Get-RuleValue $_.capture 'pathAccessCapture')) -and -not $_.capture.timedOut -and -not $_.capture.incomplete -and
        @($_.assessment.diagnostics | Where-Object kind -eq 'PERMISSION_DENIED').Count -gt 0
    } | Select-Object -First 1
    if (-not $denied) { return }
    $deniedAttempt = [array]::IndexOf($Result.attempts, $denied)
    if (-not (Wait-GenerationShellUid '2000')) { throw 'ADB shell UID 2000 could not be verified before the root retry.' }
    $rootAttempt = $null
    try {
        $transition = & $runner -SerialNumber $serial -Arguments @('root') -TimeoutSec $TimeoutSec
        if (-not $transition.timedOut -and -not $transition.incomplete -and $transition.exitCode -eq 0 -and
            (Wait-GenerationShellUid '0')) {
            $probe = [pscustomobject]@{ arguments = @($denied.arguments); helpSwitch = $denied.helpSwitch }
            $configured = $Rule.helpProbes | Where-Object { ($_.arguments -join "`0") -ceq ($denied.arguments -join "`0") } | Select-Object -First 1
            $pattern = Get-RuleValue $configured 'logcatHelpPattern'
            if ($pattern) { $probe | Add-Member -NotePropertyName logcatHelpPattern -NotePropertyValue $pattern }
            $tag = Get-RuleValue $configured 'logcatHelpTag'
            if ($tag) { $probe | Add-Member -NotePropertyName logcatHelpTag -NotePropertyValue $tag }
            $retry = Invoke-AdbGenerationCommand -SerialNumber $serial -CommandKey $Result.command -ApiMajor $major -Probes @($probe) -Runner $runner -TimeoutSec $TimeoutSec -HelpPatterns @(Get-RuleValue $Rule 'helpPatterns' @()) -RequiredHelpPattern (Get-RuleValue $Rule 'requiredHelpPattern' '') -SplitShellStreams:([bool](Get-RuleValue $denied.capture 'splitShellStreams' $false))
            if ($retry.status -in @('VALID','VALID_WITH_DIAGNOSTICS')) {
                $rootAttempt = $retry.attempts[$retry.selectedAttempt]
            }
        } else {
            Write-Warning "Could not verify root on $($avd.avdName) for $($Result.command). See the execution log."
        }
    } finally {
        [void](& $runner -SerialNumber $serial -Arguments @('unroot') -TimeoutSec $TimeoutSec)
        if (-not (Wait-GenerationShellUid '2000')) { throw 'Failed to restore ADB shell UID 2000. Stopping this emulator run.' }
    }
    if ($rootAttempt) {
        $Result | Add-Member -NotePropertyMembers @{ rootAttempt = $rootAttempt; rootDeniedAttempt = $deniedAttempt }
        Write-Host "Root help captured: $($Result.command) on API $($avd.apiLevel)"
    }
}
function Stop-GenerationAvd {
    param($Slot, [bool]$OwnsSerial)
    try {
        if (!$OwnsSerial -and !$Slot.process.HasExited) {
            $identity = & $runner -SerialNumber $Slot.serial -Arguments @('emu', 'avd', 'name') -TimeoutSec 2
            $OwnsSerial = ($identity.output -split '\r?\n')[0].Trim() -ceq $Slot.avd.avdName
        }
        if ($OwnsSerial -and !$Slot.process.HasExited) {
            [void](& $runner -SerialNumber $Slot.serial -Arguments @('emu', 'kill') -TimeoutSec $TimeoutSec)
        }
        elseif (!$Slot.process.HasExited) { $Slot.process.Kill() }
        $shutdownWatch = [Diagnostics.Stopwatch]::StartNew()
        while (!(Test-GenerationPortsAvailable $Slot.port) -and $shutdownWatch.Elapsed.TotalSeconds -lt 30) {
            Start-Sleep -Milliseconds 500
        }
        $portsAvailable = Test-GenerationPortsAvailable $Slot.port
        if (!$portsAvailable) { Write-Warning "Emulator ports $($Slot.port)/$($Slot.port + 1) were not released after shutdown." }
        Write-AdbGenerationEvent -Path $runLogPath -Event AVD_CLEANUP_COMPLETED -Data @{
            avd = $Slot.avd.avdName; api = $Slot.avd.apiLevel; serial = $Slot.serial; ownedSerial = $OwnsSerial; portsAvailable = $portsAvailable
        }
    } finally {
        $Slot.process.Dispose()
    }
}
function Start-GenerationAvd {
    param($Avd, [int]$Port, [switch]$Ahead)
    if (!(Test-GenerationPortsAvailable $Port)) { throw "Emulator ports $Port/$($Port + 1) are occupied." }
    $serial = "emulator-$Port"
    $directory = Join-Path $runRoot "api-$($Avd.apiLevel)"
    [void][IO.Directory]::CreateDirectory($directory)
    $stdoutLog = Join-Path $directory 'emulator.stdout.log'
    $stderrLog = Join-Path $directory 'emulator.stderr.log'
    Write-AdbGenerationEvent -Path $runLogPath -Event AVD_STARTING -Data @{
        avd = $Avd.avdName; api = $Avd.apiLevel; serial = $serial; stdoutLog = $stdoutLog; stderrLog = $stderrLog; ahead = [bool]$Ahead
    }
    Write-Host "Starting $($Avd.avdName) on $serial."
    $arguments = @('-avd', ('"' + $Avd.avdName + '"'), '-port', "$Port", '-no-window', '-no-audio', '-no-snapshot', '-no-boot-anim')
    if ($InventoryOnly -or $ReadOnly) { $arguments += '-read-only' }
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $previousAvdHome = $env:ANDROID_AVD_HOME
    try {
        if ($AvdDirectory) { $env:ANDROID_AVD_HOME = (Resolve-Path -LiteralPath $AvdDirectory).Path }
        $process = Start-Process -FilePath $emulatorPath -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput $stdoutLog -RedirectStandardError $stderrLog
    } finally {
        $env:ANDROID_AVD_HOME = $previousAvdHome
    }
    $slot = [pscustomobject]@{
        avd = $Avd; port = $Port; serial = $serial; process = $process; watch = $watch; stdoutLog = $stdoutLog; stderrLog = $stderrLog
    }
    try {
        Write-AdbGenerationEvent -Path $runLogPath -Event EMULATOR_PROCESS_STARTED -Data @{ avd = $Avd.avdName; processId = $process.Id }
    } catch {
        Stop-GenerationAvd -Slot $slot -OwnsSerial $false
        throw
    }
    $slot
}
$operation = if ($InventoryOnly) { 'Start AVD and inventory system directories' } else { 'Start AVD and generate selected help' }
if ($StartNextAvd) {
    $avds = @(foreach ($selectedAvd in $avds) {
        if ($PSCmdlet.ShouldProcess($selectedAvd.avdName, $operation)) { $selectedAvd }
    })
}
foreach ($selectedAvd in $avds) {
    if ($selectedAvd.avdName -notmatch '^[a-zA-Z0-9_. -]+$') { throw 'Unexpected characters in AVD name.' }
}
$alternatePort = if ($EmulatorPort -eq 5682) { $EmulatorPort - 2 } else { $EmulatorPort + 2 }
$prepared = $null
try {
    for ($position = 0; $position -lt $avds.Count; $position++) {
        $avd = $avds[$position]
        if (!$StartNextAvd -and !$PSCmdlet.ShouldProcess($avd.avdName, $operation)) { continue }
        $slot = $null
        $process = $null
        $ownsSerial = $false
        try {
            $serial = $ExistingSerial
            $port = $EmulatorPort
            $watch = [Diagnostics.Stopwatch]::StartNew()
            if ($ExistingSerial) {
                $directory = Join-Path $runRoot "api-$($avd.apiLevel)"
                [void][IO.Directory]::CreateDirectory($directory)
                Write-AdbGenerationEvent -Path $runLogPath -Event AVD_STARTING -Data @{
                    avd = $avd.avdName; api = $avd.apiLevel; serial = $serial
                    stdoutLog = Join-Path $directory 'emulator.stdout.log'
                    stderrLog = Join-Path $directory 'emulator.stderr.log'
                }
                Write-Host "Using existing $serial; verifying $($avd.avdName). It will remain running."
                Write-AdbGenerationEvent -Path $runLogPath -Event AVD_ATTACHED -Data @{ avd = $avd.avdName; api = $avd.apiLevel; serial = $serial }
            } else {
                if ($null -ne $prepared) {
                    $slot = $prepared
                    $prepared = $null
                } else { $slot = Start-GenerationAvd -Avd $avd -Port $port }
                $serial = $slot.serial
                $port = $slot.port
                $process = $slot.process
                $watch = $slot.watch
                $stderrLog = $slot.stderrLog
                $stdoutLog = $slot.stdoutLog
            }
            $booted = $false
            do {
                $boot = & $runner -SerialNumber $serial -Arguments @('shell', 'getprop', 'sys.boot_completed') -TimeoutSec $TimeoutSec
                if (-not $boot.timedOut -and -not $boot.incomplete -and $boot.output.Trim() -eq '1') { $booted = $true; break }
                if ($null -ne $process -and $process.HasExited) { throw "Emulator launcher exited before boot. See $stderrLog and $stdoutLog." }
                if ($watch.Elapsed.TotalSeconds -ge $BootTimeoutSec) { break }
                Start-Sleep -Seconds 3
            } while ($watch.Elapsed.TotalSeconds -lt $BootTimeoutSec)
            if (-not $booted) { throw "Boot timeout for $($avd.avdName)." }
            $identity = & $runner -SerialNumber $serial -Arguments @('emu', 'avd', 'name') -TimeoutSec $TimeoutSec
            $ownsSerial = ($identity.output -split '\r?\n')[0].Trim() -ceq $avd.avdName
            if (-not $ownsSerial) { throw 'The selected serial belongs to another AVD.' }
            $apiCapture = & $runner -SerialNumber $serial -Arguments @('shell', 'getprop', 'ro.build.version.sdk') -TimeoutSec $TimeoutSec
            $major = $apiCapture.output.Trim()
            if ($major -notmatch '^\d+$' -or $apiCapture.timedOut -or $apiCapture.incomplete) { throw 'Runtime API could not be verified.' }
            $runtimeApi = "$major.0"
            if ([int]$major -ge 36) {
                $fullCapture = & $runner -SerialNumber $serial -Arguments @('shell', 'getprop', 'ro.build.version.sdk_full') -TimeoutSec $TimeoutSec
                $full = $fullCapture.output.Trim()
                if ($fullCapture.timedOut -or $fullCapture.incomplete -or $fullCapture.exitCode -ne 0 -or $fullCapture.localError) {
                    throw 'Runtime full API could not be read.'
                }
                if ($full) {
                    if ($full -notmatch '^\d+(?:\.\d+)?$' -or (ConvertTo-ApiVersion $full).Major -ne [int]$major) {
                        throw 'Runtime full API is invalid or disagrees with the runtime major API.'
                    }
                    $runtimeApi = $full
                } else {
                    $minorCapture = & $runner -SerialNumber $serial -Arguments @('shell', 'getprop', 'ro.build.version.sdk_minor') -TimeoutSec $TimeoutSec
                    $minor = $minorCapture.output.Trim()
                    if ($minor -notmatch '^\d+$' -or $minorCapture.timedOut -or $minorCapture.incomplete -or $minorCapture.exitCode -ne 0 -or $minorCapture.localError) {
                        throw 'Runtime minor API could not be verified.'
                    }
                    $runtimeApi = "$major.$minor"
                }
            }
            if ((ConvertTo-ApiVersion $runtimeApi) -ne (ConvertTo-ApiVersion $avd.apiLevel)) { throw "Runtime API $runtimeApi differs from configured API $($avd.apiLevel)." }
            $buildCapture = & $runner -SerialNumber $serial -Arguments @('shell', 'getprop', 'ro.build.fingerprint') -TimeoutSec $TimeoutSec
            $fingerprint = $buildCapture.output.Trim()
            if ($buildCapture.timedOut -or $buildCapture.incomplete -or $fingerprint.Length -eq 0) { throw 'Build fingerprint could not be read.' }
            Write-AdbGenerationEvent -Path $runLogPath -Event AVD_VERIFIED -Data @{ avd = $avd.avdName; api = $avd.apiLevel; fingerprint = $fingerprint; bootDurationMs = $watch.ElapsedMilliseconds }
            if ($StartNextAvd -and ($position + 1) -lt $avds.Count) {
                $nextAvd = $avds[$position + 1]
                $nextPort = if ($port -eq $EmulatorPort) { $alternatePort } else { $EmulatorPort }
                try {
                    $prepared = Start-GenerationAvd -Avd $nextAvd -Port $nextPort -Ahead
                } catch {
                    Write-AdbGenerationEvent -Path $runLogPath -Event AVD_PREFETCH_FAILED -Data @{
                        avd = $nextAvd.avdName; api = $nextAvd.apiLevel; port = $nextPort; error = $_.ToString()
                    }
                    Write-Warning "Could not start $($nextAvd.avdName) ahead. Retrying when its turn starts."
                }
            }
            $rawRoot = Join-Path $Root ".raw-adb-help/$($avd.apiLevel)"
            [void][IO.Directory]::CreateDirectory((Join-Path $rawRoot 'captures'))
            $binaryDirectories = @{}
            $binaryInventories = @()
            foreach ($directory in @('/system/bin', '/system/xbin')) {
                if ($InventoryOnly) {
                    $capture = Get-GenerationTypedInventory $directory
                    $leaf = ($directory -split '/')[-1]
                    Write-AdbGenerationJson -Path (Join-Path $rawRoot "captures/typed-inventory-$leaf.json") -Value ([ordered]@{
                        avdName=$avd.avdName; apiLevel=$avd.apiLevel; buildFingerprint=$fingerprint; directory=$directory; capture=$capture
                    })
                    Write-AdbGenerationEvent -Path $runLogPath -Event INVENTORY_SAVED -Data @{ api=$avd.apiLevel; directory=$directory; inventory=$capture.inventory }
                    if (-not $capture.inventory.complete -or ($leaf -eq 'bin' -and -not $capture.inventory.usable)) {
                        throw "Incomplete typed inventory for $directory."
                    }
                    continue
                }
                $capture = & $runner -SerialNumber $serial -Arguments @('shell', 'ls', $directory) -TimeoutSec $TimeoutSec
                $inventory = Get-AdbGenerationBinaryInventory -Capture $capture
                $capture | Add-Member -NotePropertyName inventory -NotePropertyValue $inventory
                $leaf = ($directory -split '/')[-1]
                $binaryDirectories[$directory] = @($inventory.names)
                $binaryInventories += [pscustomobject]@{apiLevel=$avd.apiLevel;buildFingerprint=$fingerprint;directory=$directory;capture=$capture}
                Write-AdbGenerationEvent -Path $runLogPath -Event INVENTORY_SAVED -Data @{ api = $avd.apiLevel; directory = $directory; inventory = $inventory }
                Write-AdbGenerationJson -Path (Join-Path $rawRoot "captures/inventory-$leaf.json") -Value $capture
                Write-AdbGenerationText -Path (Join-Path $rawRoot "shell/!shell-system-$leaf.txt") -Text $capture.output
                if ($directory -eq '/system/bin' -and -not $inventory.usable) { throw 'System binary inventory failed without usable names.' }
                if ($inventory.usable -and -not $inventory.complete) { Write-Warning "Partial inventory for $directory; keeping valid names and diagnostics." }
            }
            if ($InventoryOnly) { continue }
            foreach ($rule in $selectedRules) {
                if (-not (Test-RuleApi $rule $avd.apiLevel)) { continue }
                $allCmd = $AllCmdServices -and $rule.key -ceq 'shell cmd'
                $allDumpsys = $AllDumpsysServices -and $rule.key -ceq 'shell dumpsys'
                $allToybox = $AllToyboxApplets -and $rule.key -ceq 'shell toybox'
                $allChildren = $allCmd -or $allDumpsys -or $allToybox
                $explicitHelpOnly = [bool](Get-RuleValue $rule 'explicitHelpOnly' $false)
                $commandRulesHash = Get-AdbGenerationRuleHash $rule $avd.apiLevel $discoveryOptions $explicitHelpOnly $TimeoutSec
                $hasSelectedChildren = @($ChildFilter | Where-Object { $_.StartsWith("$($rule.key) ", [StringComparison]::Ordinal) }).Count -gt 0
                if (!$allChildren -and $SkipExisting -and -not $RefreshDiscovery -and !$hasSelectedChildren -and (Test-AdbGenerationCache -Root $Root -ApiLevel $avd.apiLevel -CommandKey $rule.key -AvdName $avd.avdName -BuildFingerprint $fingerprint -RulesHash $commandRulesHash -ExplicitHelpOnly:$explicitHelpOnly -RetryListedAsRoot:($RetryHelpAsRoot -and $explicitHelpOnly))) {
                    $metadata = Read-AdbApiMetadata (Join-Path $Root "metadata/api-$($avd.apiLevel).json")
                    Add-GenerationMetric -ApiLevel $avd.apiLevel -Command $rule.key -Entry $metadata.commands.($rule.key) -Source CACHE -CacheHits 0 -ProbesExecuted 0
                    Write-AdbGenerationEvent -Path $runLogPath -Event COMMAND_CACHE_REUSED -Data @{ api = $avd.apiLevel; command = $rule.key }
                    Write-Host "Cached: $($rule.key) on API $($avd.apiLevel)"; continue
                }
                Write-AdbGenerationEvent -Path $runLogPath -Event COMMAND_STARTED -Data @{ api = $avd.apiLevel; command = $rule.key; inventoryDirectories = @($binaryDirectories.Keys | Where-Object { ($rule.key -split ' ')[1] -cin $binaryDirectories[$_] }) }
                $result = Invoke-AdbGenerationEntry -SerialNumber $serial -ApiLevel $avd.apiLevel -Rule $rule -TimeoutSec $TimeoutSec -Runner $runner -DiscoveryOptions $discoveryOptions -Root $Root -BuildFingerprint $fingerprint -RulesHash $commandRulesHash -RefreshDiscovery:$RefreshDiscovery -BinaryInventories $binaryInventories -ExplicitHelpOnly:$explicitHelpOnly
                Add-GenerationRootHelp -Result $result -Rule $rule
                $save = @{ Root = $Root; ApiLevel = $avd.apiLevel; AvdName = $avd.avdName; BuildFingerprint = $fingerprint; RulesHash = $commandRulesHash }
                $saved = Save-AdbGenerationResult @save -Result $result
                $cacheHits = @($result.attempts | Where-Object { [bool](Get-RuleValue $_.capture 'cacheHit' $false) }).Count
                Add-GenerationMetric -ApiLevel $avd.apiLevel -Command $rule.key -Entry $saved -Source EXECUTED -CacheHits $cacheHits -ProbesExecuted ($result.attempts.Count - $cacheHits)
                if ($cacheHits -gt 0) { Write-AdbGenerationEvent -Path $runLogPath -Event DISCOVERY_CACHE_REUSED -Data @{ api = $avd.apiLevel; command = $rule.key; hits = $cacheHits } }
                Write-AdbGenerationEvent -Path $runLogPath -Event RESULT_SAVED -Data @{ api = $avd.apiLevel; command = $rule.key; status = $saved.status; document = $saved.document; documentHash = $saved.documentHash; captures = $saved.captures }
                $queried = 0
                $visited = @{}
                $candidates = if ($allCmd) { @(Get-AdbCmdServiceHelpCandidates $saved) }
                    elseif ($allDumpsys -or ($hasSelectedChildren -and $rule.key -ceq 'shell dumpsys')) {
                        @(Get-AdbCmdServiceHelpCandidates $saved -Dispatcher dumpsys)
                    } elseif ($allToybox) {
                        @($saved.candidates | Where-Object {
                            $_.source -ceq 'LIST' -and $_.kind -ceq 'CANDIDATE' -and
                            $_.helpEligible -and $_.observedInCurrentCapture -and
                            ($_.sourceArguments -join ' ') -ceq 'shell toybox'
                        })
                    } else { @($result.candidates) }
                if ($allChildren) {
                    $event = if ($allCmd) { 'CMD_SERVICE_SELECTION' } elseif ($allDumpsys) { 'DUMPSYS_SERVICE_SELECTION' } else { 'TOYBOX_APPLET_SELECTION' }
                    Write-AdbGenerationEvent -Path $runLogPath -Event $event -Data @{
                        api = $avd.apiLevel; listed = $result.discovery.listedNameCount; unparsed = $result.discovery.unparsedCount
                        eligible = @($candidates).Count; selected = [Math]::Min($MaxChildren, @($candidates).Count)
                    }
                }
                $template = @(Get-RuleValue $rule 'childHelpTemplate' @())
                $serviceSwitches = @(Get-RuleValue $rule 'serviceHelpSwitches' @())
                foreach ($candidate in $candidates) {
                    if ($null -eq $candidate.name -or $candidate.kind -ne 'CANDIDATE' -or $candidate.reviewStatus -eq 'REJECTED') { continue }
                    if (!$allChildren -and !$serviceSwitches.Count -and -not [bool](Get-RuleValue $candidate 'helpEligible' $false)) { continue }
                    if ($candidate.source -eq 'HELP' -and $result.status -notin @('VALID', 'VALID_WITH_DIAGNOSTICS')) { continue }
                    $childKey = "$($rule.key) $($candidate.name)"
                    if (@($selectedRules | Where-Object { $_.key -ceq $childKey -and (Test-RuleApi $_ $avd.apiLevel) }).Count) { continue }
                    if ($queried -ge $MaxChildren) { break }
                    if ((!$allChildren -and $childKey -cnotin $ChildFilter) -or (!$template.Count -and !$serviceSwitches.Count) -or $visited.ContainsKey($childKey)) { continue }
                    $visited[$childKey] = $true
                    $queried++
                    $explicitChildHelpOnly = $allChildren -or $serviceSwitches.Count -gt 0 -or [bool](Get-RuleValue $rule 'explicitChildHelpOnly' $false)
                    $childRule = New-AdbGenerationChildRule -Parent $rule -Name $candidate.name -ApiLevel $avd.apiLevel -AllCmdServices:$allCmd
                    $childRulesHash = Get-AdbGenerationRuleHash $childRule $avd.apiLevel $discoveryOptions $explicitChildHelpOnly $TimeoutSec
                    if ($explicitChildHelpOnly -and $SkipExisting -and !$RefreshDiscovery -and
                        (Test-AdbGenerationCache -Root $Root -ApiLevel $avd.apiLevel -CommandKey $childKey -AvdName $avd.avdName -BuildFingerprint $fingerprint -RulesHash $childRulesHash -ExplicitHelpOnly)) {
                        $metadata = Read-AdbApiMetadata (Join-Path $Root "metadata/api-$($avd.apiLevel).json")
                        $cached = $metadata.commands.$childKey
                        $candidate.helpStatus = $cached.status
                        @($result.candidates | Where-Object id -CEQ $candidate.id) | ForEach-Object { $_.helpStatus = $cached.status }
                        Add-GenerationMetric -ApiLevel $avd.apiLevel -Command $childKey -Entry $cached -Source CACHE -CacheHits 0 -ProbesExecuted 0
                        Write-AdbGenerationEvent -Path $runLogPath -Event COMMAND_CACHE_REUSED -Data @{ api = $avd.apiLevel; command = $childKey }
                        continue
                    }
                    $silentServiceApis = @(Get-RuleValue (Get-RuleValue $rule 'silentServiceBareProbeApis') $candidate.name @())
                    $checkSilentService = $rule.key -cin 'shell cmd', 'shell dumpsys' -and $avd.apiLevel -cin $silentServiceApis
                    $registration = $null
                    if ($candidate.source -eq 'LIST' -and ($checkSilentService -or (!$allChildren -and $rule.key -ceq 'shell cmd'))) {
                        $reference = @($saved.captures | Where-Object path -eq $candidate.capturePath) | Select-Object -First 1
                        if ($null -ne $reference) { $registration = [pscustomobject]@{ parentCommand = $rule.key; name = $candidate.name; capturePath = $reference.path; captureHash = $reference.hash } }
                    }
                    $child = Invoke-AdbGenerationEntry -SerialNumber $serial -ApiLevel $avd.apiLevel -Rule $childRule -TimeoutSec $TimeoutSec -Runner $runner -DiscoveryOptions $discoveryOptions -Root $Root -BuildFingerprint $fingerprint -RulesHash $childRulesHash -RefreshDiscovery:$RefreshDiscovery -RegistrationEvidence $registration -ExplicitHelpOnly:$explicitChildHelpOnly
                    Add-GenerationRootHelp -Result $child -Rule $childRule
                    $childSave = $save.Clone()
                    $childSave.RulesHash = $childRulesHash
                    $savedChild = Save-AdbGenerationResult @childSave -Result $child
                    $childCacheHits = @($child.attempts | Where-Object { [bool](Get-RuleValue $_.capture 'cacheHit' $false) }).Count
                    Add-GenerationMetric -ApiLevel $avd.apiLevel -Command $childKey -Entry $savedChild -Source EXECUTED -CacheHits $childCacheHits -ProbesExecuted ($child.attempts.Count - $childCacheHits)
                    Write-AdbGenerationEvent -Path $runLogPath -Event RESULT_SAVED -Data @{ api = $avd.apiLevel; command = $childKey; status = $savedChild.status; document = $savedChild.document; captures = $savedChild.captures }
                    $candidate.helpStatus = $child.status
                    @($result.candidates | Where-Object id -CEQ $candidate.id) | ForEach-Object { $_.helpStatus = $child.status }
                }
                if ($queried -gt 0) { [void](Save-AdbGenerationResult @save -Result $result) }
                Update-AdbGenerationReviewIndex -Root $Root
                Write-Host "Generated: $($rule.key), API $($avd.apiLevel), $($result.status)"
            }
            $metadataPath = Join-Path $Root "metadata/api-$($avd.apiLevel).json"
            if (Test-Path -LiteralPath $metadataPath -PathType Leaf) {
                [void](Update-AdbCommandSourceMetadata -Path $metadataPath -Sources $commandSources)
            }
        } catch {
            Write-AdbGenerationEvent -Path $runLogPath -Event RUN_FAILED -Data @{ avd = $avd.avdName; api = $avd.apiLevel; error = $_.ToString(); stack = $_.ScriptStackTrace }
            throw
        } finally {
            if ($ExistingSerial) { Write-AdbGenerationEvent -Path $runLogPath -Event AVD_LEFT_RUNNING -Data @{ avd = $avd.avdName; api = $avd.apiLevel; serial = $serial } }
            if ($null -ne $slot) { Stop-GenerationAvd -Slot $slot -OwnsSerial $ownsSerial }
        }
    }
} finally {
    if ($null -ne $prepared) { Stop-GenerationAvd -Slot $prepared -OwnsSerial $false }
}
if ($InventoryOnly) {
    Write-AdbGenerationEvent -Path $runLogPath -Event RUN_COMPLETED -Data @{ runId=$runId; apiLevels=@($avds | ForEach-Object apiLevel); inventoryOnly=$true }
    return
}
$summary = Get-AdbGenerationSummary -Cases @($metricCases.ToArray())
$assistedCases = @($summary.cases | Where-Object {
    Get-RuleValue (Get-RuleValue $_ 'externalEvidence') 'sourceUrl'
})
foreach ($apiSummary in $summary.byApi) {
    $apiSummary | Add-Member -NotePropertyName externalEvidenceCases -NotePropertyValue @($assistedCases | Where-Object apiLevel -eq $apiSummary.apiLevel).Count
}
Write-AdbGenerationJson -Path (Join-Path $runRoot 'summary.json') -Value $summary
Write-AdbGenerationJson -Path (Join-Path $Root 'metadata/generation-summary.json') -Value $summary
Write-AdbGenerationEvent -Path $runLogPath -Event RUN_COMPLETED -Data @{ runId = $runId; metrics = $summary.byApi }
$summary.byApi | Format-Table apiLevel,selected,helpDocuments,helpRate,emptyDocuments,registeredNoOutput,unresolved,cachedCases,probeCacheHits,externalEvidenceCases -AutoSize
