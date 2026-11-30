#Requires -Version 5.1
# Offline checks for bounded capture, automatic bare discovery, and decision caching.
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../scripts/AdbHelp.Generation.psm1') -Force
$module = Get-Module AdbHelp.Generation
$checks = 0
function Assert-Discovery { param([bool]$Condition,[string]$Message) if (-not $Condition) { throw $Message }; $script:checks++ }
function Invoke-LocalCapture {
    param([string]$Code,[hashtable]$Options = @{})
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes('$ProgressPreference = ''SilentlyContinue''; ' + $Code))
    & $module { param($Code,$Options) Invoke-GenerationProcess -FilePath powershell.exe -Arguments @('-NoProfile','-NonInteractive','-EncodedCommand',$Code) -TimeoutSec 5 @Options } $encoded $Options
}
function New-DiscoveryCapture {
    param([string]$Text = 'usage: sample [options]',[bool]$Incomplete = $false,[string]$Reason = 'COMPLETED',[bool]$TimedOut = $false)
    [pscustomobject]@{output=$Text;localError='';exitCode=0;timedOut=$TimedOut;incomplete=$Incomplete;durationMs=1;stopReason=$Reason;sample=$Text;sampleDecision='COMPLETE'}
}
$stdin = Invoke-LocalCapture -Code 'if ($null -eq [Console]::ReadLine()) { [Console]::Out.Write("EOF") }'
Assert-Discovery ($stdin.output -eq 'EOF' -and -not $stdin.timedOut) 'Discovery processes must receive closed stdin rather than wait for interactive input.'
$help = Invoke-LocalCapture -Code "[Console]::Out.Write('Usage: sample [options]' + [Environment]::NewLine + ('description ' * 3000) + [Environment]::NewLine + 'Error: unexpected trailing failure')" -Options @{SampleCharacters=1000;MaxOutputBytes=100000;SampleEvaluator={param($Text) 'CONTINUE'}}
Assert-Discovery (-not $help.incomplete -and $help.sample.Length -eq 1000 -and $help.output.EndsWith('Error: unexpected trailing failure')) 'Continuing a help sample must retain the complete tail.'
Assert-Discovery ((Get-AdbGenerationAssessment -Capture $help).status -eq 'UNRESOLVED') 'A help-looking prefix must not hide an unknown trailing error.'
$unknown = Invoke-LocalCapture -Code "[Console]::Out.Write(('runtime output ' * 10000)); Start-Sleep -Seconds 30" -Options @{SampleCharacters=1000;SampleEvaluator={param($Text) 'UNKNOWN'}}
Assert-Discovery ($unknown.incomplete -and -not $unknown.timedOut -and $unknown.stopReason -eq 'SAMPLE_UNKNOWN' -and $unknown.bytesCaptured -le 2000) 'A non-help sample must stop reading and return without waiting for the sleeping process.'
Assert-Discovery ((Get-AdbGenerationAssessment -Capture $unknown).status -eq 'UNRESOLVED') 'Stopping an inconclusive sample must never establish no help.'
$limited = Invoke-LocalCapture -Code "[Console]::Out.Write(('a' * 20000)); [Console]::Error.Write(('b' * 20000))" -Options @{MaxOutputBytes=2048}
Assert-Discovery ($limited.incomplete -and $limited.stopReason -eq 'OUTPUT_LIMIT' -and $limited.bytesCaptured -eq 2048) 'The output budget must bound retained bytes across both streams.'
$exact = Invoke-LocalCapture -Code "[Console]::Out.Write(('a' * 2048))" -Options @{MaxOutputBytes=2048}
Assert-Discovery (-not $exact.incomplete -and $exact.bytesCaptured -eq 2048) 'Exactly filling the budget with completed output is not truncation.'
$binary = Invoke-LocalCapture -Code '[Console]::OpenStandardOutput().Write([byte[]](137,80,78,71,13,10,26,10,0,1),0,10); Start-Sleep -Seconds 30' -Options @{SampleCharacters=1000;SampleEvaluator={param($Text) throw 'Binary output must not reach text classification.'}}
Assert-Discovery ($binary.stopReason -eq 'BINARY_OUTPUT' -and $binary.incomplete -and -not $binary.timedOut) 'Binary output must stop before the text classifier or timeout.'
$unicode = Invoke-LocalCapture -Code '[Console]::OutputEncoding = New-Object Text.UTF8Encoding($false); [Console]::Out.Write((([string][char]0x03bb) * 1500))' -Options @{SampleCharacters=1000;MaxOutputBytes=10000;SampleEvaluator={param($Text) 'CONTINUE'}}
Assert-Discovery (-not $unicode.incomplete -and $unicode.output.Length -eq 1500 -and $unicode.sample.Length -eq 1000) 'UTF-8 read boundaries must preserve multibyte characters and character-sized samples.'
Assert-Discovery ($unicode.sample -ceq (([string][char]0x03bb) * 1000)) 'A partially read UTF-8 code point must not become a replacement character inside the sample.'
$temp = Join-Path $PSScriptRoot ('PowerAdb-discovery-test-' + [guid]::NewGuid().ToString('N'))
try {
    $rules = Get-Content (Join-Path $PSScriptRoot '../config/AdbGenerationRules.json') -Raw | ConvertFrom-Json
    $propertyRule = @($rules.commands | Where-Object key -eq 'shell getprop')[0]
    $propertyOptions = [pscustomobject]@{enabled=$true;sampleCharacters=1000;maxOutputBytes=1048576;exclusions=@()}
    $script:propertyMode='EMPTY';$script:propertyCalls=@()
    $propertyRunner={
        param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions)
        $script:propertyCalls+=($Arguments -join ' ')
        if($Arguments.Count -eq 2){
            if($script:propertyMode -eq 'NO_EVIDENCE'){New-DiscoveryCapture ''}
            else{New-DiscoveryCapture '[ro.sdk]: [19]' $true 'SAMPLE_DATA'}
        }elseif($Arguments[-1] -eq '--help' -and $script:propertyMode -eq 'LONG_HELP'){New-DiscoveryCapture 'usage: getprop [NAME [DEFAULT]]'}
        elseif($Arguments[-1] -eq '-h' -and $script:propertyMode -eq 'SHORT_HELP'){New-DiscoveryCapture 'usage: getprop [NAME [DEFAULT]]'}
        elseif($Arguments[-1] -eq '-h' -and $script:propertyMode -eq 'TIMEOUT'){New-DiscoveryCapture '' $true 'TIMEOUT' $true}
        elseif($Arguments[-1] -eq '-h' -and $script:propertyMode -eq 'UNKNOWN_ERROR'){New-DiscoveryCapture 'Error: unexpected failure'}
        else{New-DiscoveryCapture ''}
    }
    $properties=Invoke-AdbGenerationEntry -SerialNumber simulated -ApiLevel 19 -Rule $propertyRule -DiscoveryOptions $propertyOptions -Runner $propertyRunner
    Assert-Discovery ($properties.status -eq 'VALID_NO_HELP' -and $properties.hasHelp -eq $false -and $properties.noHelpEvidence.checkedSwitches.Count -eq 2 -and $script:propertyCalls -contains 'shell getprop -h') 'Recognized properties plus completed empty -h/--help probes must confirm no help even when the property sample is partial.'
    $savedProperties=Save-AdbGenerationResult -Root (Join-Path $temp 'getprop-policy') -ApiLevel 19 -AvdName fixture -BuildFingerprint fixture -RulesHash fixture -Result $properties
    Assert-Discovery ($savedProperties.noHelpEvidence.policy -eq 'GETPROP_SWITCHES_EXHAUSTED' -and (Get-Item -LiteralPath (Join-Path $temp ('getprop-policy/.raw-adb-help/19/'+$savedProperties.document))).Length -eq 0) 'Confirmed getprop no-help must persist a zero-byte document and its explicit evidence.'
    foreach($mode in @('LONG_HELP','SHORT_HELP')){
        $script:propertyMode=$mode
        $properties=Invoke-AdbGenerationEntry -SerialNumber simulated -ApiLevel 24 -Rule $propertyRule -DiscoveryOptions $propertyOptions -Runner $propertyRunner
        Assert-Discovery ($properties.status -eq 'VALID' -and $properties.hasHelp -and $properties.normalizedText.Contains('usage: getprop')) 'Help obtained through either getprop switch must take precedence over the empty-document policy.'
    }
    foreach($mode in @('TIMEOUT','NO_EVIDENCE','UNKNOWN_ERROR')){
        $script:propertyMode=$mode
        $properties=Invoke-AdbGenerationEntry -SerialNumber simulated -ApiLevel 19 -Rule $propertyRule -DiscoveryOptions $propertyOptions -Runner $propertyRunner
        Assert-Discovery ($properties.status -ne 'VALID_NO_HELP') 'Timeouts, missing functionality evidence and unknown errors must not satisfy the getprop no-help policy.'
    }
    $dexRule = @($rules.commands | Where-Object key -eq 'shell dexdump')[0]
    $edges = Get-Content (Join-Path $PSScriptRoot 'fixtures/expanded-pilot-edge-captures.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $dex = @($edges | Where-Object { $_.command -eq 'shell dexdump' -and $_.api -eq '35' })[0].capture.output
    $prefixCapture = New-DiscoveryCapture $dex.Substring(0, [Math]::Min(1000,$dex.Length))
    Assert-Discovery ((Get-AdbGenerationAssessment -Capture $prefixCapture -CommandKey 'shell dexdump' -ApiMajor 35 -HelpPatterns $dexRule.helpPatterns).hasHelp) 'DEX logger prefixes must not prevent recognition of the documented syntax inside the first sample.'
    $fakeAvd = Join-Path $temp 'avd'
    [void][IO.Directory]::CreateDirectory($fakeAvd)
    Write-AdbGenerationText -Path (Join-Path $fakeAvd 'Offline_API_19.ini') -Text "target=android-19`n"
    $plan = @(& (Join-Path $PSScriptRoot '../scripts/Export-RawAdbData.ps1') -ApiLevels 19 -CommandFilter service -AvdDirectory $fakeAvd)
    Assert-Discovery ($plan.Count -eq 1 -and $plan[0].command -eq 'shell service' -and $plan[0].bareDiscovery) 'An explicitly selected unconfigured binary must receive automatic bare discovery without a manual help rule.'
    $blockedPlan = @(& (Join-Path $PSScriptRoot '../scripts/Export-RawAdbData.ps1') -ApiLevels 19 -CommandFilter reboot -AvdDirectory $fakeAvd)
    Assert-Discovery ($blockedPlan[0].helpQueries.Count -eq 0 -and $blockedPlan[0].bareExclusionReason) 'Operational commands without a reviewed rule must not gain an unverified generic switch fallback.'
    $script:probeCalls = 0
    $runner = {param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions) $script:probeCalls++; New-DiscoveryCapture}
    $context = @{SerialNumber='simulated';Arguments=@('shell','sample');Root=$temp;ApiLevel='24';BuildFingerprint='fixture';RulesHash='fixture';CommandKey='shell sample';Runner=$runner}
    $first = Invoke-AdbGenerationDiscoveryProbe @context
    $second = Invoke-AdbGenerationDiscoveryProbe @context
    Assert-Discovery ($script:probeCalls -eq 1 -and -not $first.cacheHit -and $second.cacheHit) 'A repeated invocation must reuse its persisted decision without calling the runner.'
    $cache = Get-Content (Join-Path $temp 'metadata/discovery-api-24.json') -Raw | ConvertFrom-Json
    $record = $cache.entries.($first.cacheKey)
    Assert-Discovery ($record.context.arguments.Count -eq 2 -and $record.complete -and $record.reusable) 'Decision records must preserve invocation, completion and reuse state.'
    [void](Invoke-AdbGenerationDiscoveryProbe @context -Refresh)
    Assert-Discovery ($script:probeCalls -eq 2) 'Explicit refresh must bypass discovery decisions.'
    $context.BuildFingerprint = 'other-build'
    [void](Invoke-AdbGenerationDiscoveryProbe @context)
    Assert-Discovery ($script:probeCalls -eq 3) 'Build changes must invalidate discovery decisions.'
    $context.BuildFingerprint = 'fixture'
    [void](Invoke-AdbGenerationDiscoveryProbe @context -SampleCharacters 500)
    Assert-Discovery ($script:probeCalls -eq 4) 'Sample-budget changes must invalidate discovery decisions.'
    $cache = Get-Content (Join-Path $temp 'metadata/discovery-api-24.json') -Raw | ConvertFrom-Json
    Write-AdbGenerationText -Path (Join-Path $temp $cache.entries.($first.cacheKey).capturePath) -Text '{}'
    [void](Invoke-AdbGenerationDiscoveryProbe @context)
    Assert-Discovery ($script:probeCalls -eq 5) 'A tampered capture must invalidate its cached decision.'
    $negative = @{SerialNumber='simulated';Arguments=@('shell','negative');Root=$temp;ApiLevel='24';BuildFingerprint='fixture';RulesHash='fixture';CommandKey='shell negative';Runner={param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions) $script:probeCalls++; New-DiscoveryCapture 'unrecognized output' $true 'SAMPLE_UNKNOWN'}}
    $before = $script:probeCalls
    [void](Invoke-AdbGenerationDiscoveryProbe @negative)
    $again = Invoke-AdbGenerationDiscoveryProbe @negative
    Assert-Discovery ($script:probeCalls -eq ($before+1) -and $again.cacheHit -and $again.incomplete) 'An intentional sample stop may be reused without becoming complete help.'
    $negative.CommandKey='shell oversize'; $negative.Arguments=@('shell','oversize')
    $negative.Runner={param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions) $script:probeCalls++; New-DiscoveryCapture 'Usage: oversized help' $true 'OUTPUT_LIMIT'}
    $before=$script:probeCalls
    [void](Invoke-AdbGenerationDiscoveryProbe @negative)
    $again=Invoke-AdbGenerationDiscoveryProbe @negative
    Assert-Discovery ($script:probeCalls -eq ($before+1) -and $again.cacheHit -and $again.incomplete) 'A fixed output-budget stop should be reusable as an incomplete decision without becoming accepted help.'
    $negative.Runner = {param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions) $script:probeCalls++; New-DiscoveryCapture '' $true 'TIMEOUT' $true}
    $negative.CommandKey='shell timeout'; $negative.Arguments=@('shell','timeout')
    $before=$script:probeCalls
    [void](Invoke-AdbGenerationDiscoveryProbe @negative)
    [void](Invoke-AdbGenerationDiscoveryProbe @negative)
    Assert-Discovery ($script:probeCalls -eq ($before+2)) 'Transient timeouts must be retried rather than cached as reusable decisions.'
    $rule = [pscustomobject]@{key='shell sample';minApi='16';extractor='Generic';helpProbes=@([pscustomobject]@{arguments=@('shell','sample','--help');helpSwitch='--help'})}
    $options=[pscustomobject]@{enabled=$true;sampleCharacters=1000;maxOutputBytes=1048576;exclusions=@()}
    $script:observedArguments=@()
    $entry = Invoke-AdbGenerationEntry -SerialNumber simulated -ApiLevel 24 -Rule $rule -DiscoveryOptions $options -Runner {param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions) $script:observedArguments+=($Arguments -join ' '); New-DiscoveryCapture}
    Assert-Discovery ($entry.status -eq 'VALID' -and $entry.helpSwitch -ceq '' -and ($script:observedArguments -join ',') -eq 'shell sample') 'Bare discovery must be inserted even when the command rule contains only --help.'
    $options.exclusions=@([pscustomobject]@{command='shell sample';reason='Operational fixture'})
    $script:observedArguments=@()
    $entry = Invoke-AdbGenerationEntry -SerialNumber simulated -ApiLevel 24 -Rule $rule -DiscoveryOptions $options -Runner {param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions) $script:observedArguments+=($Arguments -join ' '); New-DiscoveryCapture}
    Assert-Discovery (($script:observedArguments -join ',') -eq 'shell sample --help' -and $entry.bareDiscovery.exclusionReason -eq 'Operational fixture') 'Known operational exclusions must retain explicit help and record the skipped bare mechanism.'
    $rule.key='shell toybox reboot'
    $rule.helpProbes=@([pscustomobject]@{arguments=@('shell','toybox','--help','reboot');helpSwitch='--help'})
    $options.exclusions=@([pscustomobject]@{command='shell reboot';reason='Reboot is operational'})
    $script:observedArguments=@()
    [void](Invoke-AdbGenerationEntry -SerialNumber simulated -ApiLevel 24 -Rule $rule -DiscoveryOptions $options -Runner {param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions) $script:observedArguments+=($Arguments -join ' '); New-DiscoveryCapture})
    Assert-Discovery (($script:observedArguments -join ',') -eq 'shell toybox --help reboot') 'An operational applet must not bypass the bare exclusion through a wrapper command.'
    $processRunner = {param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions) Invoke-LocalCapture -Code "[Console]::Out.Write('Usage: sample [options]' + [Environment]::NewLine + ('description ' * 2000))" -Options $CaptureOptions}
    $actual = Invoke-AdbGenerationDiscoveryProbe -SerialNumber simulated -Arguments @('shell','sample') -ApiLevel 24 -CommandKey 'shell sample' -Runner $processRunner
    Assert-Discovery (-not $actual.incomplete -and $actual.sampleDecision -eq 'CONTINUE' -and $actual.output.Length -gt 1000) 'The real prefix evaluator must continue recognized help in the same local process.'
    $tableRunner={param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions) Invoke-LocalCapture -Code "[Console]::Out.Write('Filesystem Size Used Free' + [Environment]::NewLine + '/system 100M 50M 50M' + [Environment]::NewLine)" -Options $CaptureOptions}
    $tableCapture=Invoke-AdbGenerationDiscoveryProbe -SerialNumber simulated -Arguments @('shell','df') -ApiLevel 19 -CommandKey 'shell df' -Runner $tableRunner
    Assert-Discovery (-not $tableCapture.incomplete -and (Get-AdbGenerationAssessment -Capture $tableCapture -CommandKey 'shell df' -ApiMajor 19).status -eq 'VALID_NO_HELP') 'A finite short table must reach EOF rather than be mistaken for an interactive stream.'
    foreach ($interactive in @(
        [pscustomobject]@{command='shell sqlite3';text="SQLite version 3.7.11`nEnter `".help`" for instructions`nEnter SQL statements terminated with a `";`"`nsqlite> "},
        [pscustomobject]@{command='shell tcpdump';text="tcpdump: verbose output suppressed`nlistening on eth0, link-type EN10MB (Ethernet), capture size 96 bytes`n"})) {
        $runtimeText=$interactive.text
        $runtimeRunner={param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions) Invoke-LocalCapture -Code ("[Console]::Out.Write('"+$runtimeText.Replace("'","''")+"'); Start-Sleep -Seconds 30") -Options $CaptureOptions}
        $runtimeCapture=Invoke-AdbGenerationDiscoveryProbe -SerialNumber simulated -Arguments @($interactive.command -split ' ') -ApiLevel 19 -CommandKey $interactive.command -Runner $runtimeRunner
        Assert-Discovery ($runtimeCapture.stopReason -eq 'SAMPLE_DATA' -and -not $runtimeCapture.timedOut -and $runtimeCapture.sample.Length -lt 1000) 'A recognized short interactive/runtime banner must stop before waiting for 1000 characters or timeout.'
    }
    $metrics = Get-AdbGenerationSummary -Cases @(
        [pscustomobject]@{apiLevel='24';status='VALID';document='help.txt';documentBytes=10;source='CACHE';probeCacheHits=0;probesExecuted=0;knownHelpBefore=$true},
        [pscustomobject]@{apiLevel='24';status='NOT_FOUND';document='absent.txt';documentBytes=0;source='EXECUTED';probeCacheHits=1;probesExecuted=0;knownHelpBefore=$false},
        [pscustomobject]@{apiLevel='24';status='UNRESOLVED';document=$null;documentBytes=0;source='EXECUTED';probeCacheHits=0;probesExecuted=1;knownHelpBefore=$false})
    Assert-Discovery ($metrics.byApi[0].selected -eq 3 -and $metrics.byApi[0].helpRate -eq 33.33 -and $metrics.byApi[0].emptyDocuments -eq 1 -and $metrics.byApi[0].unresolved -eq 1) 'Metrics must distinguish empty from missing documents and use selected cases as the denominator.'
    Assert-Discovery ($metrics.byApi[0].cachedCases -eq 1 -and $metrics.byApi[0].probeCacheHits -eq 1 -and $metrics.byApi[0].retainedKnownHelp -eq 1) 'Metrics must separate whole-case reuse, probe decisions, and known help retention.'
    $script:listCalls=0
    $listRule=[pscustomobject]@{key='shell toybox';minApi='23';extractor='Toybox';helpProbes=@([pscustomobject]@{arguments=@('shell','toybox','--help');helpSwitch='--help'});listArguments=@('shell','toybox');childHelpTemplate=@('shell','toybox','--help','{name}')}
    $listResult=Invoke-AdbGenerationEntry -SerialNumber simulated -ApiLevel 24 -Rule $listRule -DiscoveryOptions ([pscustomobject]@{enabled=$true}) -Runner {
        param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions)
        if($Arguments[-1] -eq '--help'){New-DiscoveryCapture 'usage: toybox [COMMAND]'}
        else{$script:listCalls++;if($script:listCalls -eq 1){New-DiscoveryCapture 'cat' $true 'SAMPLE_UNKNOWN'}else{New-DiscoveryCapture "cat ls reboot`n"}}
    }
    $savedList=Save-AdbGenerationResult -Root (Join-Path $temp 'list-provenance') -ApiLevel 24 -AvdName fixture -BuildFingerprint fixture -RulesHash fixture -Result $listResult
    Assert-Discovery ($savedList.candidates.Count -eq 3 -and $savedList.candidates[0].capturePath -eq $savedList.captures[-1].path) 'Identical bare/list arguments must reference the complete LIST capture, not the earlier truncated HELP probe.'
} finally {
    $resolved=[IO.Path]::GetFullPath($temp)
    $base=[IO.Path]::GetFullPath($PSScriptRoot)+[IO.Path]::DirectorySeparatorChar
    if($resolved.StartsWith($base,[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $resolved -Leaf) -like 'PowerAdb-discovery-test-*' -and (Test-Path -LiteralPath $resolved)) {Remove-Item -LiteralPath $resolved -Recurse -Force}
}
Write-Output "$checks discovery checks passed. No adb or emulator was invoked."
