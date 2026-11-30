#Requires -Version 5.1
<#
.SYNOPSIS
    Re-evaluates restored generation captures offline against current rules.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Root,
    [string]$RulesPath,
    [string[]]$CommandFilter = @(),
    [switch]$RefreshChildEvidence,
    [switch]$RefreshHelpInvocation,
    [int]$TimeoutSec = 10
)

$ErrorActionPreference = 'Stop'
if (!$RulesPath) { $RulesPath = Join-Path $PSScriptRoot '../config/AdbGenerationRules.json' }
$module = Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Generation.psm1') -Force -PassThru -WarningAction SilentlyContinue
$generatorHash = & $module { Get-GenerationImplementationHash }
$configuration = Get-Content -LiteralPath $RulesPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($configuration.schemaVersion -ne 1) { throw 'Unsupported generation rules schema.' }
$discovery = $configuration.bareDiscovery
$rootDirectory = (Resolve-Path -LiteralPath $Root).Path
$reports = [Collections.Generic.List[object]]::new()

function ConvertTo-CacheApiVersion([string]$Version) {
    return [version]($Version -replace '^(\d+)$', '$1.0')
}

function Read-CacheArtifact([string]$Directory, [string]$Relative, [string]$ExpectedHash) {
    $file = [IO.Path]::GetFullPath((Join-Path $Directory $Relative))
    if (!$file.StartsWith($Directory + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Artifact outside the API directory: $file"
    }
    $text = [IO.File]::ReadAllText($file)
    if ((Get-AdbGenerationHash $text) -cne $ExpectedHash) { throw "Artifact hash mismatch: $file" }
    return $text
}

foreach ($file in Get-ChildItem -LiteralPath (Join-Path $rootDirectory 'metadata') -Filter 'api-*.json' -File) {
    $metadata = Read-AdbApiMetadata $file.FullName
    $api = [string]$metadata.apiLevel
    if ($metadata.schemaVersion -ne 2 -or $api -notmatch '^\d+(?:\.\d+)?$' -or $file.BaseName -cne "api-$api") {
        throw "Invalid generation metadata: $file"
    }
    $version = ConvertTo-CacheApiVersion $api
    $directory = Join-Path $rootDirectory ".raw-adb-help/$api"
    $available = @{}
    foreach ($registered in $configuration.commands) {
        $max = if ($registered.maxApi) { $registered.maxApi } else { '999.0' }
        if ($version -ge (ConvertTo-CacheApiVersion $registered.minApi) -and $version -le (ConvertTo-CacheApiVersion $max)) {
            if (!$available.ContainsKey($registered.key)) { $available[$registered.key] = $registered }
        }
    }
    $changed = $false
    foreach ($property in $metadata.commands.PSObject.Properties) {
        $command = $property.Name
        if ($CommandFilter.Count -and $command -cnotin $CommandFilter) { continue }
        $entry = $property.Value
        $report = [pscustomobject]@{ apiLevel=$api; command=$command; status='REVALIDATED'; reason=$null }
        $reports.Add($report)
        try {
            if ($entry.status -cnotin 'VALID','VALID_WITH_DIAGNOSTICS','VALID_NO_HELP','REGISTERED_NO_OUTPUT','MISSING_IMPLEMENTATION','NOT_FOUND','LISTED_NOT_FOUND' -and !$entry.requiresRoot) {
                throw 'No reusable result to revalidate.'
            }
            $rule = $available[$command]
            $explicit = $false
            if ($rule) {
                $explicit = [bool]$rule.explicitHelpOnly
            } elseif ($command -cmatch '^(shell [^ ]+) (.+)$' -and $available.ContainsKey($Matches[1])) {
                $parent = $available[$Matches[1]]
                if (!$parent.childHelpTemplate -and !$parent.serviceHelpSwitches) { throw 'No current child-help rule.' }
                $rule = New-AdbGenerationChildRule -Parent $parent -Name $Matches[2] -ApiLevel $api -AllCmdServices:($parent.key -ceq 'shell cmd')
                $explicit = $parent.key -ceq 'shell cmd' -or [bool]$parent.serviceHelpSwitches -or [bool]$parent.explicitChildHelpOnly
            } elseif ($command -cmatch '^shell ([A-Za-z0-9_][A-Za-z0-9_.-]*)$' -and $discovery.enabled) {
                $binary = $Matches[1]
                $probes = @([pscustomobject]@{arguments=@('shell',$binary,'--help');helpSwitch='--help'})
                if (@($discovery.exclusions | Where-Object command -eq $command).Count) { $probes = @() }
                $rule = [pscustomobject]@{key=$command;minApi='16';discoveryType='SINGLE';extractor='Generic';helpProbes=$probes}
            } else {
                throw 'No equivalent current generation rule.'
            }
            $attempts = @(foreach ($reference in $entry.captures) {
                Read-CacheArtifact $directory $reference.path $reference.hash | ConvertFrom-Json
            })
            $document = if ($entry.document) { Read-CacheArtifact $directory $entry.document $entry.documentHash } else { '' }
            $runner = {
                param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions)
                $call = $Arguments -join [char]0
                $saved = $attempts | Where-Object { ($_.arguments -join [char]0) -ceq $call } | Select-Object -First 1
                if (!$saved) {
                    $transport = @($attempts | ForEach-Object {
                        $_.capture.shellCapture
                        $_.capture.logcatCapture
                        if ($_.capture.shellCapture) { $_.capture.pathAccessCapture }
                    } | Where-Object { $_ -and ($_.arguments -join [char]0) -ceq $call } | Select-Object -First 1)
                    if ($transport.Count) { return $transport[0] }
                }
                if (!$saved) { throw "Missing probe: $($Arguments -join ' ')" }
                if ($saved.capture.incomplete -and !$CaptureOptions.SampleEvaluator -and
                    ($rule.listArguments -join [char]0) -ceq $call) {
                    $completeList = $attempts | Where-Object {
                        ($_.arguments -join [char]0) -ceq $call -and
                        !$_.capture.incomplete -and !$_.capture.timedOut -and $_.capture.stopReason -ceq 'COMPLETED'
                    } | Select-Object -First 1
                    if ($completeList) { $saved = $completeList }
                }
                if ($rule.helpReadinessRetries -and $rule.requiredHelpPattern -and $null -ne $entry.selectedAttempt) {
                    $ready = $attempts[$entry.selectedAttempt]
                    $first = [array]::IndexOf($attempts, $saved)
                    if ($first -lt $entry.selectedAttempt -and ($ready.arguments -join [char]0) -ceq $call) {
                        $retries = @($attempts[$first..($entry.selectedAttempt - 1)])
                        if ($retries.Count -gt $rule.helpReadinessRetries) { throw 'Archived help exceeded the readiness retry limit.' }
                        foreach ($earlier in $retries) {
                            $capture = $earlier.capture
                            $evaluation = @{
                                Capture=$capture; CommandKey=$command; ApiMajor=$version.Major
                                HelpPatterns=@($rule.helpPatterns | Where-Object { $_ }); RequiredHelpPattern=$rule.requiredHelpPattern
                            }
                            $assessment = Get-AdbGenerationAssessment @evaluation
                            if (($earlier.arguments -join [char]0) -cne $call -or $capture.exitCode -ne 0 -or
                                $capture.timedOut -or $capture.incomplete -or $capture.stopReason -cne 'COMPLETED' -or
                                $capture.localError -or $assessment.status -cne 'UNRESOLVED' -or $assessment.diagnostics.Count) {
                                throw 'Current rules would stop before the archived readiness retry.'
                            }
                        }
                        $saved = $ready
                    }
                }
                if ($saved.capture.timedOut) { throw "Timed-out probe: $($Arguments -join ' ')" }
                if ($CaptureOptions.SplitShellStreams -and !$saved.capture.splitShellStreams) {
                    throw "Missing split streams: $($Arguments -join ' ')"
                }
                if ($saved.capture.incomplete) {
                    if (!$CaptureOptions.SampleEvaluator -or !$saved.capture.sample -or
                        (& $CaptureOptions.SampleEvaluator $saved.capture.sample) -cne $saved.capture.sampleDecision) {
                        throw "Incomplete probe: $($Arguments -join ' ')"
                    }
                }
                if ($saved.capture.pathAccessCapture) { return ($saved.capture | Select-Object * -ExcludeProperty pathAccessCapture) }
                return $saved.capture
            }
            $rulesHash = Get-AdbGenerationRuleHash $rule $api $discovery $explicit $TimeoutSec
            $options = @{
                ApiLevel=$api; Rule=$rule; DiscoveryOptions=$discovery; Root=$rootDirectory
                BuildFingerprint=$entry.buildFingerprint; RulesHash=$rulesHash; Runner=$runner; TimeoutSec=$TimeoutSec
                RegistrationEvidence=$entry.noOutputEvidence; ExplicitHelpOnly=$explicit; Replay=$true
            }
            $result = Invoke-AdbGenerationEntry @options
            if ($entry.listingEvidence -and $result.status -ceq 'NOT_FOUND') {
                $listed = & $module {
                    param($Root,$Api,$Name,$Fingerprint,$Proof)
                    Test-GenerationListingReference -Root $Root -ApiLevel $Api -CommandKey $Name -BuildFingerprint $Fingerprint -Reference $Proof
                } $rootDirectory $api $command $entry.buildFingerprint $entry.listingEvidence
                if (!$listed) { throw 'The original inventory no longer proves registration.' }
                $result.status = 'LISTED_NOT_FOUND'
                if ($entry.requiresRoot) {
                    $result | Add-Member -NotePropertyName listingEvidence -NotePropertyValue $entry.listingEvidence -Force
                    $denied = Read-CacheArtifact $directory $entry.rootHelp.deniedCapture.path $entry.rootHelp.deniedCapture.hash | ConvertFrom-Json
                    $pathRunner = {
                        param($SerialNumber,$Arguments,$TimeoutSec)
                        $pathCapture = $denied.capture.pathAccessCapture
                        if (!$pathCapture -or ($Arguments -join [char]0) -cne ($pathCapture.arguments -join [char]0)) {
                            throw "Missing probe: $($Arguments -join ' ')"
                        }
                        return $pathCapture
                    }
                    Add-AdbGenerationListedPathDenial -Result $result -Rule $rule -ApiMajor $version.Major -TimeoutSec $TimeoutSec -Runner $pathRunner
                }
            }
            if ($entry.requiresRoot) {
                if (!(& $module { param($Dir,$Entry,$Command) Test-GenerationRootCache $Dir $Entry $Command } $directory $entry $command)) {
                    throw 'Invalid root capture or denied-attempt evidence.'
                }
                $privileged = Read-CacheArtifact $directory $entry.rootHelp.capture.path $entry.rootHelp.capture.hash | ConvertFrom-Json
                $rootQuery = $privileged.arguments -join [char]0
                $denied = $result.attempts | Where-Object { ($_.arguments -join [char]0) -ceq $rootQuery -and
                    'PERMISSION_DENIED' -cin $_.assessment.diagnostics.kind } | Select-Object -First 1
                if (!$denied) { throw 'Current probes do not reproduce the root retry.' }
                $evaluation = @{
                    Capture=$privileged.capture; CommandKey=$command; ApiMajor=$version.Major
                    HelpPatterns=@($rule.helpPatterns | Where-Object { $_ }); RequiredHelpPattern=$rule.requiredHelpPattern
                }
                $configured = $rule.helpProbes | Where-Object { ($_.arguments -join [char]0) -ceq $rootQuery } | Select-Object -First 1
                if ($configured.logcatHelpPattern) {
                    $rootRunner = {
                        param($SerialNumber,$Arguments,$TimeoutSec,$CaptureOptions)
                        $transport = @($privileged.capture.shellCapture, $privileged.capture.logcatCapture,
                            $privileged.capture.pathAccessCapture) | Where-Object {
                                $_ -and ($_.arguments -join [char]0) -ceq ($Arguments -join [char]0)
                            } | Select-Object -First 1
                        if (!$transport) { throw "Missing privileged probe: $($Arguments -join ' ')" }
                        return $transport
                    }
                    $retry = Invoke-AdbGenerationCommand -CommandKey $command -ApiMajor $version.Major -Probes @($configured) -Runner $rootRunner
                    $assessment = $retry.attempts[$retry.selectedAttempt].assessment
                    if ($retry.attempts[$retry.selectedAttempt].helpChannel -cne $entry.rootHelp.helpChannel) { throw 'Root help channel changed.' }
                } else {
                    $assessment = Get-AdbGenerationAssessment @evaluation
                }
                if ($assessment.status -cne $privileged.assessment.status -or
                    (Get-AdbGenerationHash $assessment.normalizedText) -cne $entry.rootHelp.documentHash) {
                    throw 'Root help changed under the current rules.'
                }
            }
            $selected = if ($null -ne $result.selectedAttempt) { $result.attempts[$result.selectedAttempt].arguments -join ' ' }
            $original = if ($null -ne $entry.selectedAttempt) { $attempts[$entry.selectedAttempt].arguments -join ' ' }
            if ($entry.helpChannel -and $null -ne $result.selectedAttempt -and
                $result.attempts[$result.selectedAttempt].helpChannel -cne $entry.helpChannel) { throw 'Help channel changed.' }
            if ($result.status -cne $entry.status -or $result.normalizedText -cne $document) {
                throw "Result changed: $($entry.status) -> $($result.status)"
            }
            $replaceInvocation = $result.helpSwitch -cne $entry.helpSwitch -or
                $result.switchAccepted -ne $entry.switchAccepted -or $selected -cne $original
            if ($replaceInvocation -and (!$RefreshHelpInvocation -or !$result.hasHelp -or !$selected -or $entry.requiresRoot)) {
                throw 'Selected help invocation changed.'
            }
            $replaceCandidates = $false
            if ($rule.listArguments -or @($entry.candidates | Where-Object observedInCurrentCapture).Count -or @($result.candidates).Count) {
                $before = @($entry.candidates | Where-Object observedInCurrentCapture | ForEach-Object { "$($_.source)|$($_.kind)|$($_.name)|$($_.evidence)" } | Sort-Object -CaseSensitive)
                $after = @($result.candidates | ForEach-Object { "$($_.source)|$($_.kind)|$($_.name)|$($_.evidence)" } | Sort-Object -CaseSensitive)
                $replaceCandidates = ($before -join [char]0) -cne ($after -join [char]0)
                if ($replaceCandidates -and (!$RefreshChildEvidence -or $entry.requiresRoot)) { throw 'Child-help evidence changed.' }
            }
            if ($replaceInvocation -or $replaceCandidates) {
                $result.serialNumber = $entry.serialNumber
                $capturedAt = $entry.generatedAt
                $entry = Save-AdbGenerationResult -Root $rootDirectory -ApiLevel $api -AvdName $entry.avdName -BuildFingerprint $entry.buildFingerprint -RulesHash $rulesHash -Result $result
                $entry.generatedAt = $capturedAt
                $metadata.commands.$command = $entry
            }
            if ($explicit -and $entry.bareDiscovery.enabled) {
                $entry.bareDiscovery = $result.bareDiscovery
            }
            $entry.rulesHash = $rulesHash
            $entry.generatorHash = $generatorHash
            $entry | Add-Member -NotePropertyName revalidation -NotePropertyValue ([pscustomobject]@{ kind='OFFLINE_REPLAY'; verifiedAt=[DateTime]::UtcNow.ToString('o') }) -Force
            $changed = $true
        } catch {
            $report.status = 'PENDING'
            $report.reason = $_.Exception.Message
        }
    }
    if ($changed) { Write-AdbApiMetadata -Path $file.FullName -Value $metadata }
}
$reports.ToArray()
