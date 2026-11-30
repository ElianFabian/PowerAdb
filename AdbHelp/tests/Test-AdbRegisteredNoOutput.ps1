#Requires -Version 5.1
# Replay saved native responses and synthetic negative cases without device tools.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '../scripts/AdbHelp.Generation.psm1') -Force -WarningAction SilentlyContinue
$checks = 0
function Assert-Silent {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw $Message }
    $script:checks++
}
$fixture = Get-Content (Join-Path $PSScriptRoot 'fixtures/api24-registered-no-output.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$config = Get-Content (Join-Path $PSScriptRoot '../config/AdbGenerationRules.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$cmdRule = $config.commands | Where-Object key -ceq 'shell cmd'
$root = Join-Path $PSScriptRoot ('PowerAdb-silent-test-' + [guid]::NewGuid().ToString('N'))
$proofPath = Join-Path $root '.raw-adb-help/24/captures/registration.json'
$rule = [pscustomobject]@{ key = 'shell cmd media.extractor'; minApi = '24'; extractor = 'Generic'; noOutputPolicy = 'REGISTERED_NO_OUTPUT';
    helpProbes = @([pscustomobject]@{ arguments = @('shell','cmd','media.extractor','help'); helpSwitch = 'help' }) }
$script:mode = 'NATIVE'
$runner = {
    param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions)
    $record = @($fixture.cases | ForEach-Object { $_.attempts } | Where-Object { ($_.arguments -join "`0") -ceq ($Arguments -join "`0") }) | Select-Object -First 1
    if ($null -eq $record) { throw 'The replay requested an uncaptured invocation.' }
    $capture = $record.capture | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    if ($Arguments[-1] -eq 'help') {
        switch ($script:mode) {
            NONZERO { $capture.exitCode = 1 }
            LOCAL_ERROR { $capture.localError = 'transport failure' }
            TIMEOUT { $capture.timedOut = $true; $capture.incomplete = $true; $capture.stopReason = 'TIMEOUT' }
            PARTIAL { $capture.incomplete = $true; $capture.stopReason = 'SAMPLE_UNKNOWN' }
            UNKNOWN { $capture.output = 'an unrecognized nonempty response' }
            REJECTED { $capture.output = 'Unknown command help' }
            HELP { $capture.output = 'Usage: media.extractor help'; $capture.exitCode = 255 }
        }
    }
    return $capture
}
try {
    Write-AdbGenerationJson -Path $proofPath -Value $fixture.registrationAttempt
    $reference = [pscustomobject]@{ parentCommand = 'shell cmd'; name = 'media.extractor'; capturePath = 'captures/registration.json'; captureHash = Get-AdbGenerationHash ([IO.File]::ReadAllText($proofPath)) }
    $parameters = @{ SerialNumber = 'saved-native'; ApiLevel = '24'; Root = $root; BuildFingerprint = 'fixture'; RulesHash = 'fixture';
        DiscoveryOptions = [pscustomobject]@{enabled=$true}; Runner = $runner; RefreshDiscovery = $true }
    foreach ($case in $fixture.cases) {
        $rule.key = $case.command
        $name = ($case.command -split ' ')[-1]
        $rule.helpProbes[0].arguments = @('shell','cmd',$name,'help')
        $reference.name = $name
        $result = Invoke-AdbGenerationEntry @parameters -Rule $rule -RegistrationEvidence $reference
        Assert-Silent ($result.status -eq 'REGISTERED_NO_OUTPUT' -and $result.hasHelp -eq $false -and $null -eq $result.helpSwitch -and $null -eq $result.switchAccepted) 'Registered silent responses must be separate from functionality, invocation acceptance, and unresolved output.'
        Assert-Silent ($result.noOutputEvidence.checkedInvocations.Count -eq 2 -and $result.noOutputEvidence.sourceArguments[2] -eq '-l' -and $result.noOutputEvidence.evidence.Trim() -ceq $name) 'Both evaluated invocations and exact inventory provenance must be retained.'
        $saved = Save-AdbGenerationResult -Root $root -ApiLevel 24 -AvdName saved -BuildFingerprint fixture -RulesHash fixture -Result $result
        Assert-Silent ((Get-Item -LiteralPath (Join-Path $root ('.raw-adb-help/24/'+$saved.document))).Length -eq 0 -and $saved.noOutputEvidence.policy -eq 'REGISTERED_NO_OUTPUT') 'The new state must save a genuinely zero-byte document and its proof.'
        Assert-Silent (Test-AdbGenerationCache -Root $root -ApiLevel 24 -CommandKey $rule.key -AvdName saved -BuildFingerprint fixture -RulesHash fixture) 'A complete silent case with intact registration proof must be reusable.'
        $bulkRule = New-AdbGenerationChildRule -Parent $cmdRule -Name $name -ApiLevel '24' -AllCmdServices
        $bulkResult = Invoke-AdbGenerationEntry @parameters -Rule $bulkRule -RegistrationEvidence $reference -ExplicitHelpOnly
        Assert-Silent ($bulkResult.status -ceq 'REGISTERED_NO_OUTPUT' -and $bulkResult.attempts.Count -eq 2) 'The API 24 allowlist must verify registration and both silent invocations in bulk mode.'
        $bulkUnregistered = Invoke-AdbGenerationEntry @parameters -Rule $bulkRule -ExplicitHelpOnly
        Assert-Silent ($bulkUnregistered.status -ceq 'UNRESOLVED') 'Bulk mode also requires a verified inventory entry.'
        $otherApiRule = New-AdbGenerationChildRule -Parent $cmdRule -Name $name -ApiLevel '25' -AllCmdServices
        Assert-Silent ($otherApiRule.helpProbes.Count -eq 1 -and $otherApiRule.helpProbes[0].helpSwitch -ceq 'help') 'The bulk bare probe must remain limited to the allowlisted API.'
    }
    $rule.key = 'shell cmd media.extractor'; $rule.helpProbes[0].arguments = @('shell','cmd','media.extractor','help'); $reference.name = 'media.extractor'
    $unregistered = Invoke-AdbGenerationEntry @parameters -Rule $rule
    Assert-Silent ($unregistered.status -eq 'UNRESOLVED') 'Empty exit-zero responses without verified registration remain unresolved.'
    foreach ($mode in @('NONZERO','LOCAL_ERROR','TIMEOUT','PARTIAL','UNKNOWN','REJECTED','HELP')) {
        $script:mode = $mode
        $result = Invoke-AdbGenerationEntry @parameters -Rule $rule -RegistrationEvidence $reference
        Assert-Silent ($result.status -ne 'REGISTERED_NO_OUTPUT') "Invalid silent classification for $mode."
        if ($mode -eq 'HELP') { Assert-Silent ($result.status -eq 'VALID' -and $result.hasHelp) 'Real help takes precedence even with exit code 255.' }
    }
    $script:mode = 'NATIVE'
    $parameters.DiscoveryOptions = [pscustomobject]@{enabled=$false}
    $result = Invoke-AdbGenerationEntry @parameters -Rule $rule -RegistrationEvidence $reference
    Assert-Silent ($result.status -eq 'UNRESOLVED') 'A silent help probe without the bare probe is insufficient.'
    $parameters.DiscoveryOptions = [pscustomobject]@{enabled=$true}
    $reference.name = 'some-other-service'
    $result = Invoke-AdbGenerationEntry @parameters -Rule $rule -RegistrationEvidence $reference
    Assert-Silent ($result.status -eq 'UNRESOLVED') 'Registration must match the complete command name.'
    $reference.name = 'media.extractor'
    foreach ($mode in @('INCOMPLETE','FAILED','LOCAL_ERROR','WRONG_ROLE','WRONG_QUERY','ABSENT_NAME')) {
        $proof = $fixture.registrationAttempt | ConvertTo-Json -Depth 30 | ConvertFrom-Json
        switch ($mode) {
            INCOMPLETE { $proof.capture.incomplete = $true }
            FAILED { $proof.capture.exitCode = 1 }
            LOCAL_ERROR { $proof.capture.localError = 'adb: error: device offline' }
            WRONG_ROLE { $proof.helpSwitch = '' }
            WRONG_QUERY { $proof.arguments = @('shell','ls','/system/bin') }
            ABSENT_NAME { $proof.capture.output = "Currently running services:`n  unrelated_service`n" }
        }
        Write-AdbGenerationJson -Path $proofPath -Value $proof
        $reference.captureHash = Get-AdbGenerationHash ([IO.File]::ReadAllText($proofPath))
        $result = Invoke-AdbGenerationEntry @parameters -Rule $rule -RegistrationEvidence $reference
        Assert-Silent ($result.status -eq 'UNRESOLVED') "Invalid registration proof accepted: $mode."
    }
    Write-AdbGenerationJson -Path $proofPath -Value $fixture.registrationAttempt
    $reference.captureHash = Get-AdbGenerationHash ([IO.File]::ReadAllText($proofPath))
    $result = Invoke-AdbGenerationEntry @parameters -Rule $rule -RegistrationEvidence $reference
    [void](Save-AdbGenerationResult -Root $root -ApiLevel 24 -AvdName saved -BuildFingerprint fixture -RulesHash fixture -Result $result)
    Write-AdbGenerationText -Path $proofPath -Text ([IO.File]::ReadAllText($proofPath) + "`n")
    Assert-Silent (-not (Test-AdbGenerationCache -Root $root -ApiLevel 24 -CommandKey $rule.key -AvdName saved -BuildFingerprint fixture -RulesHash fixture)) 'Tampering with registration must invalidate whole-case reuse.'
    Write-AdbGenerationJson -Path $proofPath -Value $fixture.registrationAttempt
    $parent = Invoke-AdbGenerationCommand -SerialNumber saved -CommandKey 'shell cmd' -Probes @([pscustomobject]@{arguments=@('shell','cmd');helpSwitch=''}) -Runner {param($SerialNumber,$Arguments,$TimeoutSec) [pscustomobject]@{output='usage: cmd';localError='';exitCode=0;timedOut=$false;incomplete=$false;durationMs=0}}
    $parent.attempts += $fixture.registrationAttempt
    $parent.candidates = @(Find-AdbGenerationSubcommands -Text $fixture.registrationAttempt.capture.output -Parent 'shell cmd' -ApiLevel 24 -Source LIST -Extractor Cmd -SourceArguments @('shell','cmd','-l') -HasChildHelpMechanism | Where-Object name -in @('media.extractor','batteryproperties'))
    $savedParent = Save-AdbGenerationResult -Root $root -ApiLevel 24 -AvdName saved -BuildFingerprint fixture -RulesHash fixture -Result $parent
    Assert-Silent (@($savedParent.candidates | Where-Object helpEligible -eq $true).Count -eq 0) 'Known registered silent children must leave the independent-help queue.'
    Update-AdbGenerationReviewIndex -Root $root
    $index = Get-Content (Join-Path $root 'metadata/subcommand-review.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-Silent ($index.pending.Count -eq 0) 'A regenerated pending index must not reintroduce silent children.'
    $metrics = Get-AdbGenerationSummary -Cases @([pscustomobject]@{apiLevel='24';status='REGISTERED_NO_OUTPUT';document='empty.txt';documentBytes=0;source='CACHE';probeCacheHits=0;probesExecuted=0;knownHelpBefore=$false})
    Assert-Silent ($metrics.byApi[0].registeredNoOutput -eq 1 -and $metrics.byApi[0].confirmedNoHelp -eq 0 -and $metrics.byApi[0].unavailable -eq 0 -and $metrics.byApi[0].unresolved -eq 0 -and $metrics.byApi[0].emptyDocuments -eq 1) 'Metrics must count registered silent responses separately.'
} finally {
    $resolved = [IO.Path]::GetFullPath($root)
    $workspace = [IO.Path]::GetFullPath($PSScriptRoot) + [IO.Path]::DirectorySeparatorChar
    if ($resolved.StartsWith($workspace,[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $resolved -Leaf) -like 'PowerAdb-silent-test-*' -and (Test-Path -LiteralPath $resolved)) { Remove-Item -LiteralPath $resolved -Recurse -Force }
}
"$checks registered-no-output checks passed. No adb or emulator was invoked."
