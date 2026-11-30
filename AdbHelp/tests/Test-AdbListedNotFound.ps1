#Requires -Version 5.1
# Inventory/not-found distinctions and explicit argument failures, without device tools.
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
Import-Module (Join-Path $PSScriptRoot '../scripts/AdbHelp.Generation.psm1') -Force -WarningAction SilentlyContinue
$fixture=Get-Content (Join-Path $PSScriptRoot 'fixtures/listed-not-found-native.json') -Raw -Encoding UTF8|ConvertFrom-Json
$root=Join-Path $PSScriptRoot ('PowerAdb-listed-test-'+[guid]::NewGuid().ToString('N'))
$checks=0
function Assert-Listed {param([bool]$Value,[string]$Message) if(-not $Value){throw $Message};$script:checks++}
$rule=[pscustomobject]@{key='shell tcpdump';extractor='Generic';minApi='16';helpProbes=@([pscustomobject]@{arguments=@('shell','tcpdump');helpSwitch=''})}
$runner={param($SerialNumber,$Arguments,$TimeoutSec) $fixture.missingAttempt.capture|ConvertTo-Json -Depth 30|ConvertFrom-Json}
try {
    $parameters=@{SerialNumber='saved';ApiLevel='35';Root=$root;BuildFingerprint=$fixture.snapshot.buildFingerprint;Rule=$rule;Runner=$runner}
    $result=Invoke-AdbGenerationEntry @parameters -BinaryInventories @($fixture.snapshot)
    Assert-Listed ($result.status -eq 'LISTED_NOT_FOUND' -and $result.hasHelp -eq $false) 'A listed name with a native not-found response needs its own final state.'
    Assert-Listed ($result.attempts[0].assessment.status -eq 'NOT_FOUND' -and $result.listingEvidence.directory -eq '/system/bin') 'Native assessment and inventory context must remain distinct.'
    $saved=Save-AdbGenerationResult -Root $root -ApiLevel 35 -AvdName saved -BuildFingerprint $fixture.snapshot.buildFingerprint -RulesHash fixture -Result $result
    Assert-Listed ((Get-Item -LiteralPath (Join-Path $root ('.raw-adb-help/35/'+$saved.document))).Length -eq 0) 'Listed not-found writes a zero-byte document.'
    Assert-Listed (Test-AdbGenerationCache -Root $root -ApiLevel 35 -CommandKey 'shell tcpdump' -AvdName saved -BuildFingerprint $fixture.snapshot.buildFingerprint -RulesHash fixture) 'An intact inventory proof must permit complete-case reuse.'
    Assert-Listed (-not (Test-AdbGenerationCache -Root $root -ApiLevel 35 -CommandKey 'shell tcpdump' -AvdName saved -BuildFingerprint $fixture.snapshot.buildFingerprint -RulesHash fixture -RetryListedAsRoot)) 'A cached shell-only miss must not bypass a requested root retry.'
    $explicitRule = $rule | Select-Object *
    $explicitRule | Add-Member -NotePropertyName explicitHelpOnly -NotePropertyValue $true
    $probeCalls = [Collections.Generic.List[string]]::new()
    $pathProbe = [pscustomobject]@{ output = 'ls: /system/bin/tcpdump: Permission denied'; localError = ''; exitCode = 1; timedOut = $false; incomplete = $false; stopReason = 'COMPLETED' }
    $probeArguments = @{ SerialNumber='saved'; ApiMajor=35; TimeoutSec=3; Runner={
        param($SerialNumber, $Arguments, $TimeoutSec)
        $probeCalls.Add(($Arguments -join ' '))
        $pathProbe
    } }
    $pathCase = $result | ConvertTo-Json -Depth 30 | ConvertFrom-Json
    Add-AdbGenerationListedPathDenial @probeArguments -Result $pathCase -Rule $rule
    Assert-Listed ($probeCalls.Count -eq 0 -and $pathCase.status -ceq 'LISTED_NOT_FOUND') 'Only reviewed, explicit probes can diagnose a listed miss.'
    Add-AdbGenerationListedPathDenial @probeArguments -Result $pathCase -Rule $explicitRule
    Assert-Listed ($probeCalls[0] -ceq 'shell ls -ld /system/bin/tcpdump' -and $pathCase.status -ceq 'EXECUTION_FAILED' -and
        'PERMISSION_DENIED' -cin $pathCase.attempts[0].assessment.diagnostics.kind -and
        $pathCase.attempts[0].capture.output -ceq $result.attempts[0].capture.output -and
        $pathCase.attempts[0].capture.pathAccessCapture.output -ceq $pathProbe.output) 'The exact access denial should retain both native captures.'
    $rootCapture = [pscustomobject]@{output="usage: tcpdump [OPTIONS]`n";localError='';exitCode=0;timedOut=$false;incomplete=$false}
    $privileged = [pscustomobject]@{
        arguments = $pathCase.attempts[0].arguments; helpSwitch = $pathCase.attempts[0].helpSwitch; capture = $rootCapture
        assessment = Get-AdbGenerationAssessment -Capture $rootCapture -CommandKey 'shell tcpdump'
    }
    $pathCase | Add-Member -NotePropertyMembers @{rootAttempt=$privileged;rootDeniedAttempt=0}
    $rootFolder = Join-Path $root 'root-cache'
    $rootEntry = Save-AdbGenerationResult -Root $rootFolder -ApiLevel 35 -AvdName saved -BuildFingerprint $fixture.snapshot.buildFingerprint -RulesHash fixture -Result $pathCase
    $cacheOptions = @{Root=$rootFolder;ApiLevel=35;CommandKey='shell tcpdump';AvdName='saved';BuildFingerprint=$fixture.snapshot.buildFingerprint;RulesHash='fixture'}
    Assert-Listed (Test-AdbGenerationCache @cacheOptions -RetryListedAsRoot) 'Verified root help must be reusable.'
    $rawRoot = Join-Path $rootFolder '.raw-adb-help/35'
    foreach ($relative in $rootEntry.rootHelp.document, $rootEntry.rootHelp.capture.path, $rootEntry.rootHelp.deniedCapture.path) {
        $artifact = Join-Path $rawRoot $relative
        $originalText = [IO.File]::ReadAllText($artifact)
        Write-AdbGenerationText $artifact "$originalText`n"
        Assert-Listed (-not (Test-AdbGenerationCache @cacheOptions)) "A modified root artifact must invalidate reuse: $relative"
        Write-AdbGenerationText $artifact $originalText
    }
    $wrongBuild = $cacheOptions.Clone()
    $wrongBuild.BuildFingerprint = 'another-build'
    Assert-Listed (-not (Test-AdbGenerationCache @wrongBuild)) 'Root help cannot be reused on another build.'
    $wrongRules = $cacheOptions.Clone()
    $wrongRules.RulesHash = 'another-rules-hash'
    Assert-Listed (-not (Test-AdbGenerationCache @wrongRules)) 'Root help cannot be reused under different rules.'
    $pathProbe.output = 'ls: /system/bin/tcpdump: No such file or directory'
    $missing = $result | ConvertTo-Json -Depth 30 | ConvertFrom-Json
    Add-AdbGenerationListedPathDenial @probeArguments -Result $missing -Rule $explicitRule
    Assert-Listed ($missing.status -ceq 'LISTED_NOT_FOUND') 'A genuinely missing path cannot authorize a root retry.'
    $pathProbe.output = 'ls: /system/bin/unrelated: Permission denied'
    Add-AdbGenerationListedPathDenial @probeArguments -Result $missing -Rule $explicitRule
    Assert-Listed ($missing.status -ceq 'LISTED_NOT_FOUND') 'An access denial for another path cannot authorize a root retry.'
    $proofPath=Join-Path $root ('.raw-adb-help/35/'+$saved.listingEvidence.capturePath)
    $original=[IO.File]::ReadAllText($proofPath)
    Write-AdbGenerationText -Path $proofPath -Text ($original+"`n")
    Assert-Listed (-not(Test-AdbGenerationCache -Root $root -ApiLevel 35 -CommandKey 'shell tcpdump' -AvdName saved -BuildFingerprint $fixture.snapshot.buildFingerprint -RulesHash fixture)) 'A changed inventory proof must invalidate reuse.'
    Write-AdbGenerationText -Path $proofPath -Text $original
    Assert-Listed ((Invoke-AdbGenerationEntry @parameters).status -eq 'NOT_FOUND') 'No inventory evidence must retain ordinary not-found.'
    foreach($mode in @('ABSENT','OTHER_API','OTHER_BUILD','WRONG_QUERY','INCOMPLETE','TIMEOUT','LOCAL_ERROR')) {
        $snapshot=$fixture.snapshot|ConvertTo-Json -Depth 40|ConvertFrom-Json
        switch($mode){
            ABSENT {$snapshot.capture.output="basename`n"}
            OTHER_API {$snapshot.apiLevel='24'}
            OTHER_BUILD {$snapshot.buildFingerprint='other'}
            WRONG_QUERY {$snapshot.capture.arguments=@('shell','cmd','-l')}
            INCOMPLETE {$snapshot.capture.incomplete=$true}
            TIMEOUT {$snapshot.capture.timedOut=$true}
            LOCAL_ERROR {$snapshot.capture.localError='adb: error: offline'}
        }
        Assert-Listed ((Invoke-AdbGenerationEntry @parameters -BinaryInventories @($snapshot)).status -eq 'NOT_FOUND') "Invalid inventory accepted: $mode."
    }
    $partial=$fixture.snapshot|ConvertTo-Json -Depth 40|ConvertFrom-Json
    $partial.capture.output="ls: denied: Permission denied`ntcpdump`n";$partial.capture.exitCode=1
    Assert-Listed ((Invoke-AdbGenerationEntry @parameters -BinaryInventories @($partial)).status -eq 'LISTED_NOT_FOUND') 'An observed usable name in a partial inventory remains valid evidence.'
    $typed=$fixture.snapshot|ConvertTo-Json -Depth 40|ConvertFrom-Json
    $typed.capture.arguments=@(Get-AdbGenerationTypedInventoryArguments $typed.directory)
    $typed.capture.output="PRESENT`nN:tcpdump`nD:unrelated`n";$typed.capture.exitCode=0
    Assert-Listed ((Invoke-AdbGenerationEntry @parameters -BinaryInventories @($typed)).status -eq 'LISTED_NOT_FOUND') 'A typed inventory from the same build can prove that a missing binary was listed.'
    $typed.capture.output="PRESENT`nD:tcpdump`n"
    Assert-Listed ((Invoke-AdbGenerationEntry @parameters -BinaryInventories @($typed)).status -eq 'NOT_FOUND') 'A directory with the command name must not establish binary registration.'
    $helpRunner={param($SerialNumber,$Arguments,$TimeoutSec) [pscustomobject]@{output='usage: tcpdump [OPTIONS]';localError='';exitCode=0;timedOut=$false;incomplete=$false;durationMs=0}}
    $parameters.Runner=$helpRunner
    Assert-Listed ((Invoke-AdbGenerationEntry @parameters -BinaryInventories @($fixture.snapshot)).status -eq 'VALID') 'An inventory cannot turn actual help into not-found.'
    foreach($attempt in $fixture.routeAttempts){
        $assessment=Get-AdbGenerationAssessment -Capture $attempt.capture -CommandKey 'shell route' -ApiMajor 19
        Assert-Listed ($assessment.status -eq 'EXECUTION_FAILED' -and $assessment.diagnostics[0].kind -eq 'ARGUMENT_ERROR') 'Invalid argument alone is an explicit failure even with client exit 0.'
    }
    $help=[pscustomobject]@{output="Invalid argument`nusage: route [OPTIONS]`n";localError='';exitCode=0;timedOut=$false;incomplete=$false}
    $assessment=Get-AdbGenerationAssessment -Capture $help -CommandKey 'shell route'
    Assert-Listed ($assessment.status -eq 'VALID_WITH_DIAGNOSTICS' -and $null -eq $assessment.switchAccepted -and $assessment.normalizedText -ceq "usage: route [OPTIONS]`n") 'An argument error at a help boundary must preserve the help without inventing acceptance.'
    $help.output="usage: route`n  Example text: Invalid argument`n"
    Assert-Listed ((Get-AdbGenerationAssessment -Capture $help).status -eq 'VALID') 'Diagnostic words inside descriptions are not native error rows.'
    $metrics=Get-AdbGenerationSummary -Cases @([pscustomobject]@{apiLevel='35';status='LISTED_NOT_FOUND';document='empty.txt';documentBytes=0;source='CACHE';probeCacheHits=0;probesExecuted=0;knownHelpBefore=$false})
    Assert-Listed ($metrics.byApi[0].listedNotFound -eq 1 -and $metrics.byApi[0].unavailable -eq 1 -and $metrics.byApi[0].emptyDocuments -eq 1) 'Listed not-found is a counted subset of unavailable commands, not an extra case.'
} finally {
    $resolved=[IO.Path]::GetFullPath($root);$workspace=[IO.Path]::GetFullPath($PSScriptRoot)+[IO.Path]::DirectorySeparatorChar
    if($resolved.StartsWith($workspace,[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $resolved -Leaf) -like 'PowerAdb-listed-test-*' -and (Test-Path -LiteralPath $resolved)){Remove-Item -LiteralPath $resolved -Recurse -Force}
}
"$checks listed-not-found checks passed. No adb or emulator was invoked."
