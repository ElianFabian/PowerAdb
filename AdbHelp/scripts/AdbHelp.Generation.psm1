#Requires -Version 5.1
# Generation is isolated from the unfinished processing helpers.
Set-StrictMode -Version 2.0
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Json.psm1')

$script:serviceNamePattern = '[a-zA-Z0-9_][a-zA-Z0-9_.-]*(?:/[a-zA-Z0-9_][a-zA-Z0-9_.-]*)*'

function ConvertTo-AdbHelpPathName {
    param([Parameter(Mandatory)][string]$Command)
    if ($Command -cmatch "^shell (?:cmd|dumpsys) $script:serviceNamePattern$") { return $Command.Replace('/', '~2F~') }
    if ($Command -cnotmatch '^(?:shell|emu) [a-zA-Z0-9_.-]+(?: [a-zA-Z0-9_.-]+)*$' -or
        @($Command.Split(' ') | Where-Object { $_ -in '.', '..' }).Count) {
        throw "Invalid command path: $Command"
    }
    return $Command
}

function Get-AdbCmdServiceHelpCandidates {
    param([Parameter(Mandatory)]$Entry, [ValidateSet('cmd','dumpsys')][string]$Dispatcher = 'cmd')
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($candidate in $Entry.candidates) {
        if (-not (Get-GenerationValue $candidate 'observedInCurrentCapture' $false) -or
            $candidate.source -cne 'LIST' -or $candidate.kind -cne 'CANDIDATE' -or
            $candidate.parent -cne "shell $Dispatcher" -or
            ($Dispatcher -eq 'cmd' -and $candidate.helpEvidence -cne 'CONFIGURED_CHILD_HELP') -or
            $candidate.reviewStatus -eq 'REJECTED' -or
            $candidate.name -cnotmatch "^$script:serviceNamePattern$" -or
            -not (Test-GenerationDispatcherList $Dispatcher $candidate.sourceArguments (Get-GenerationValue $candidate 'apiLevel'))) { continue }
        if (-not (Get-GenerationValue $candidate 'capturePath')) { throw "Missing $Dispatcher list capture for $($candidate.name)." }
        if (!$seen.Add($candidate.name)) { throw "$Dispatcher service names collide on this filesystem: $($candidate.name)" }
        $candidate
    }
}

function Test-GenerationDispatcherList {
    param([string]$Dispatcher, [string[]]$Arguments, [string]$ApiLevel)
    $query = $Arguments -join ' '
    return $query -ceq "shell $Dispatcher -l" -or
        ($Dispatcher -ceq 'dumpsys' -and $ApiLevel -cin '16', '17', '18' -and $query -ceq 'shell service list')
}

function Get-GenerationValue {
    param($Object, [string]$Name, $Default = $null)
    if ($null -eq $Object) { return $Default }
    if ($Object -is [System.Collections.IDictionary]) {
        if ($Object.Contains($Name)) { return $Object[$Name] }
    } elseif ($Object.PSObject.Properties[$Name]) { return $Object.$Name }
    return $Default
}

function Get-AdbGenerationHash {
    param([AllowEmptyString()][string]$Text)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-', '').ToLowerInvariant()
    } finally { $sha.Dispose() }
}

function ConvertTo-GenerationLineEndings {
    param([AllowEmptyString()][string]$Text)
    # Legacy shell transport may turn one newline into CR CR LF.
    return ([regex]::Replace($Text, '\r+\n', "`n")).Replace("`r", "`n")
}

function Get-GenerationImplementationHash {
    $moduleText = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'AdbHelp.Generation.psm1'))
    $scriptText = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Export-RawAdbData.ps1'))
    $jsonText = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'AdbHelp.Json.psm1'))
    return Get-AdbGenerationHash (ConvertTo-GenerationLineEndings (@($moduleText, $scriptText, $jsonText) -join "`n"))
}

function Get-AdbGenerationRuleHash {
    param($Rule, [string]$ApiLevel, $DiscoveryOptions, [bool]$ExplicitHelpOnly, [int]$TimeoutSec = 10)
    $ruleContext = [ordered]@{}
    foreach ($property in ($Rule.PSObject.Properties | Sort-Object Name -CaseSensitive)) {
        if ($property.Name -notin 'bareChildHelpApis','silentServiceBareProbeApis','serviceOutputRules','silentPermissionHelpApis','childHelpPatterns') {
            $ruleContext[$property.Name] = $property.Value
        }
    }
    $discovery = $null
    if (!$ExplicitHelpOnly -and (Get-GenerationValue $DiscoveryOptions 'enabled' $false)) {
        $leaf = 'shell ' + @($Rule.key -split ' ')[-1]
        $exclusion = @(Get-GenerationValue $DiscoveryOptions 'exclusions' @()) |
            Where-Object { $_.command -eq $Rule.key -or $_.command -eq $leaf } | Select-Object -First 1
        $discovery = [ordered]@{
            sampleCharacters = [int](Get-GenerationValue $DiscoveryOptions 'sampleCharacters' 1000)
            maxOutputBytes = [int](Get-GenerationValue $DiscoveryOptions 'maxOutputBytes' 1048576)
            exclusionReason = Get-GenerationValue $exclusion 'reason' ''
        }
    }
    $context = [ordered]@{ apiLevel=$ApiLevel; rule=$ruleContext; discovery=$discovery; explicitHelpOnly=$ExplicitHelpOnly; timeoutSec=$TimeoutSec }
    return Get-AdbGenerationHash (ConvertTo-AdbCompactJson $context -Depth 32)
}

function New-AdbGenerationChildRule {
    param($Parent, [string]$Name, [string]$ApiLevel, [switch]$AllCmdServices)
    $key = "$($Parent.key) $Name"
    $template = @(Get-GenerationValue $Parent 'childHelpTemplate' @())
    $switches = @(Get-GenerationValue $Parent 'serviceHelpSwitches' @())
    $probes = @(if ($switches.Count) {
        foreach ($switch in $switches) {
            [pscustomobject]@{ arguments = @(($key -split ' ')) + @($switch); helpSwitch = $switch }
        }
    } else {
        [pscustomobject]@{ arguments = @($template | ForEach-Object { $_.Replace('{name}', $Name) }); helpSwitch = Get-GenerationValue $Parent 'childHelpSwitch' }
    })
    $bare = [pscustomobject]@{ arguments = @($key -split ' '); helpSwitch = '' }
    $bareApis = @(Get-GenerationValue (Get-GenerationValue $Parent 'bareChildHelpApis') $Name @())
    if ($AllCmdServices -and $ApiLevel -cin $bareApis) { $probes = @($bare) + $probes }
    $policy = Get-GenerationValue $Parent 'silentChildPolicy'
    $silentApis = @(Get-GenerationValue (Get-GenerationValue $Parent 'silentServiceBareProbeApis') $Name @())
    $checkSilent = $Parent.key -cin 'shell cmd', 'shell dumpsys' -and $ApiLevel -cin $silentApis
    $serviceOutput = Get-GenerationValue (Get-GenerationValue (Get-GenerationValue $Parent 'serviceOutputRules') $ApiLevel) $Name
    $silentPermissionApis = @(Get-GenerationValue (Get-GenerationValue $Parent 'silentPermissionHelpApis') $Name @())
    if ($ApiLevel -cin $silentPermissionApis) {
        foreach ($probe in $probes | Where-Object helpSwitch -CEQ 'help') {
            $probe | Add-Member -NotePropertyName silentPermissionFailureExitCode -NotePropertyValue 255
        }
    }
    if ($checkSilent) { $policy = 'REGISTERED_NO_OUTPUT' }
    $checkSilentCmd = $checkSilent -and $Parent.key -ceq 'shell cmd'
    if ($checkSilentCmd) {
        $probes = @($bare) + @($probes | Where-Object { ($_.arguments -join [char]0) -cne ($bare.arguments -join [char]0) })
    } elseif ($checkSilent -or (Get-GenerationValue $serviceOutput 'unsupportedHelpPattern')) { $probes += $bare }
    $rule = [pscustomobject]@{
        key=$key; minApi=$Parent.minApi; helpProbes=$probes; extractor='Generic'
        noOutputPolicy=$policy; serviceOutputRule=$serviceOutput
    }
    $childHelpPatterns = @(Get-GenerationValue (Get-GenerationValue $Parent 'childHelpPatterns') $Name @())
    if ($childHelpPatterns.Count) {
        $rule | Add-Member -NotePropertyName helpPatterns -NotePropertyValue $childHelpPatterns
    }
    $retries = Get-GenerationValue $serviceOutput 'helpReadinessRetries' 0
    if ($retries -gt 0) {
        $rule | Add-Member -NotePropertyName helpReadinessRetries -NotePropertyValue $retries
        $rule | Add-Member -NotePropertyName requiredHelpPattern -NotePropertyValue (Get-GenerationValue $serviceOutput 'helpPattern')
    }
    if ($checkSilentCmd) { $rule | Add-Member -NotePropertyName allowExplicitSilentProbe -NotePropertyValue $true }
    $rule
}

function Write-AdbGenerationText {
    param([string]$Path, [AllowEmptyString()][string]$Text)
    $directory = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory)) { [void][IO.Directory]::CreateDirectory($directory) }
    [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding($false)))
}

function Read-AdbApiMetadata {
    param([string]$Path)
    $options = @{}
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $options.DateKind = 'String' }
    $metadata = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Resolve-Path -LiteralPath $Path).ProviderPath)) @options
    if ($metadata.schemaVersion -ne 2) { return $metadata }
    $commands = [ordered]@{}
    foreach ($property in $metadata.commands.PSObject.Properties) {
        $key = if ($property.Name.StartsWith('shell ', [StringComparison]::Ordinal)) { $property.Name } else { 'shell ' + $property.Name }
        if ($commands.Contains($key)) { throw "Duplicate command in API metadata: $key" }
        $commands[$key] = $property.Value
    }
    $metadata.commands = [pscustomobject]$commands
    $metadata
}

function Write-AdbApiMetadata {
    param([string]$Path, $Value)
    $commands = [ordered]@{}
    foreach ($property in $Value.commands.PSObject.Properties) {
        $key = $property.Name -creplace '^shell ', ''
        if ($commands.Contains($key)) { throw "Duplicate command in API metadata: $key" }
        $commands[$key] = $property.Value
    }
    $metadata = [ordered]@{}
    foreach ($property in $Value.PSObject.Properties) { $metadata[$property.Name] = $property.Value }
    $metadata.commands = $commands
    Write-AdbGenerationJson -Path $Path -Value $metadata
}

function Write-AdbGenerationJson {
    param([string]$Path, $Value)
    $temporary = "$Path.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        Write-AdbGenerationText -Path $temporary -Text (($Value | ConvertTo-Json -Depth 40) + "`n")
        for ($attempt = 0; ; $attempt++) {
            try {
                if (Test-Path -LiteralPath $Path) { [IO.File]::Replace($temporary, $Path, [NullString]::Value) }
                else { [IO.File]::Move($temporary, $Path) }
                break
            } catch {
                $failure = $_.Exception.GetBaseException()
                if ($attempt -ge 7 -or ($failure -isnot [IO.IOException] -and $failure -isnot [UnauthorizedAccessException])) { throw }
                Start-Sleep -Milliseconds 100
            }
        }
    } finally {
        if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary }
    }
}

function Write-AdbGenerationEvent {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Event, $Data)
    $directory = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory)) { [void][IO.Directory]::CreateDirectory($directory) }
    $record = [ordered]@{ timestamp = [DateTime]::UtcNow.ToString('o'); event = $Event; data = $Data }
    [IO.File]::AppendAllText($Path, (($record | ConvertTo-Json -Depth 40 -Compress) + "`n"), (New-Object Text.UTF8Encoding($false)))
}

function ConvertTo-GenerationNativeArgument {
    param([AllowEmptyString()][string]$Value)
    # Windows CommandLineToArgvW quoting, including trailing backslashes.
    return '"' + [regex]::Replace([regex]::Replace($Value, '(\\*)"', '$1$1\"'), '(\\+)$', '$1$1') + '"'
}

function ConvertFrom-GenerationUtf8Prefix {
    param([byte[]]$Bytes)
    $characters = New-Object char[] $Bytes.Length
    $count = [Text.Encoding]::UTF8.GetDecoder().GetChars($Bytes, 0, $Bytes.Length, $characters, 0, $false)
    return [string]::new($characters, 0, $count)
}

function Invoke-GenerationProcess {
    param([string]$FilePath, [string[]]$Arguments, [int]$TimeoutSec = 10,
          [ValidateRange(1, 67108864)][int]$MaxOutputBytes = 1048576,
          [ValidateRange(0, 1000000)][int]$SampleCharacters = 0, [scriptblock]$SampleEvaluator)
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = $FilePath
    $info.Arguments = ($Arguments | ForEach-Object { ConvertTo-GenerationNativeArgument $_ }) -join ' '
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.RedirectStandardInput = $true
    $info.StandardOutputEncoding = New-Object Text.UTF8Encoding($false)
    $info.StandardErrorEncoding = New-Object Text.UTF8Encoding($false)
    $process = New-Object Diagnostics.Process
    $process.StartInfo = $info
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $capture = [ordered]@{ output = ''; localError = ''; exitCode = $null; timedOut = $false; incomplete = $false; durationMs = 0;
        stopReason = 'COMPLETED'; bytesCaptured = 0; sample = ''; sampleDecision = 'NOT_SAMPLED'; sampleCharacters = $SampleCharacters; maxOutputBytes = $MaxOutputBytes }
    $streams = @()
    try {
        [void]$process.Start()
        $process.StandardInput.Close()
        foreach ($stream in @($process.StandardOutput.BaseStream, $process.StandardError.BaseStream)) {
            $streams += @{ stream = $stream; buffer = (New-Object byte[] 4096); task = $null; ended = $false; bytes = (New-Object IO.MemoryStream) }
        }
        $evaluated = $false
        $sampleLength = 0
        $stop = $false
        while (-not $stop) {
            $progress = $false
            foreach ($state in $streams) {
                if ($state.ended) { continue }
                if ($null -eq $state.task) {
                    $readSize = [Math]::Min(4096, $MaxOutputBytes - $capture.bytesCaptured + 1)
                    if ($SampleCharacters -gt 0 -and -not $evaluated) { $readSize = [Math]::Min($readSize, [Math]::Max(1, $SampleCharacters - $sampleLength)) }
                    $state.task = $state.stream.ReadAsync($state.buffer, 0, $readSize)
                }
                if (-not $state.task.IsCompleted) { continue }
                $count = $state.task.GetAwaiter().GetResult()
                $state.task = $null
                $progress = $true
                if ($count -eq 0) { $state.ended = $true; continue }
                $keep = [Math]::Min($count, $MaxOutputBytes - $capture.bytesCaptured)
                $state.bytes.Write($state.buffer, 0, $keep)
                $capture.bytesCaptured += $keep
                if ($count -gt $keep) { $capture.stopReason = 'OUTPUT_LIMIT'; $stop = $true; break }
                if ($SampleCharacters -gt 0) {
                    $binary = $false
                    for ($b = 0; $b -lt $keep; $b++) {
                        if ($state.buffer[$b] -eq 0 -or ($state.buffer[$b] -lt 8)) { $binary = $true; break }
                    }
                    if ($binary) {
                        $capture.stopReason = 'BINARY_OUTPUT'; $capture.sampleDecision = 'BINARY'
                        $prefix = $state.bytes.ToArray()
                        $capture['binaryPrefixBase64'] = [Convert]::ToBase64String($prefix, 0, [Math]::Min(64, $prefix.Length))
                        $stop = $true; break
                    }
                    if (-not $evaluated) {
                        $text = (@((ConvertFrom-GenerationUtf8Prefix $streams[0].bytes.ToArray()), (ConvertFrom-GenerationUtf8Prefix $streams[1].bytes.ToArray())) | Where-Object { $_.Length -gt 0 }) -join "`n"
                        $sampleLength = $text.Length
                        if ($text.Length -gt 0) {
                            $candidate = $text.Substring(0, [Math]::Min($SampleCharacters, $text.Length))
                            $decision = if ($null -ne $SampleEvaluator) { [string](& $SampleEvaluator $candidate) } else { 'CONTINUE' }
                            if ($decision -ne 'STREAMING_DATA' -and $text.Length -lt $SampleCharacters) { continue }
                            if ($decision -eq 'STREAMING_DATA') { $decision = 'DATA' }
                            $capture.sample = $candidate
                            $capture.sampleDecision = $decision
                            $evaluated = $true
                            if ($capture.sampleDecision -ne 'CONTINUE') { $capture.stopReason = 'SAMPLE_' + $capture.sampleDecision; $stop = $true; break }
                        }
                    }
                }
            }
            if ($stop) { break }
            if (@($streams | Where-Object { -not $_.ended }).Count -eq 0 -and $process.HasExited) { break }
            if ($timer.Elapsed.TotalSeconds -ge $TimeoutSec) { $capture.timedOut = $true; $capture.stopReason = 'TIMEOUT'; $stop = $true; break }
            if (-not $progress) { Start-Sleep -Milliseconds 10 }
        }
        if ($stop) {
            $capture.incomplete = $true
            try { $process.Kill() } catch { }
            [void]$process.WaitForExit(2000)
        }
        $capture.output = [Text.Encoding]::UTF8.GetString($streams[0].bytes.ToArray())
        $capture.localError = [Text.Encoding]::UTF8.GetString($streams[1].bytes.ToArray())
        if ($SampleCharacters -gt 0 -and $capture.sample.Length -eq 0) {
            $text = (@($capture.output, $capture.localError) | Where-Object { $_.Length -gt 0 }) -join "`n"
            $capture.sample = $text.Substring(0, [Math]::Min($SampleCharacters, $text.Length))
            if ($capture.sampleDecision -eq 'NOT_SAMPLED') { $capture.sampleDecision = 'COMPLETE' }
        }
        if ($process.HasExited) { $capture.exitCode = $process.ExitCode }
    } catch {
        $capture.localError = $_.Exception.Message
        $capture.incomplete = $true
        $capture.stopReason = 'CAPTURE_ERROR'
    } finally {
        $timer.Stop()
        $capture.durationMs = $timer.ElapsedMilliseconds
        $process.Dispose()
        foreach ($state in $streams) { $state.bytes.Dispose() }
    }
    return [pscustomobject]$capture
}

function Invoke-AdbGenerationProbe {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$SerialNumber, [Parameter(Mandatory)][string[]]$Arguments,
          [ValidateRange(1, 3600)][int]$TimeoutSec = 10, [string]$AdbPath = 'adb', [hashtable]$CaptureOptions = @{})
    $nativeArguments = @('-s', $SerialNumber)
    $splitStreams = $Arguments[0] -eq 'shell' -and (Get-GenerationValue $CaptureOptions 'SplitShellStreams' $false)
    $CaptureOptions = $CaptureOptions.Clone()
    $CaptureOptions.Remove('SplitShellStreams')
    if ($Arguments[0] -eq 'shell') {
        if ($Arguments.Count -lt 2) { throw 'A shell command is required.' }
        $firstCommandToken = 1
        $nativeArguments += 'shell'
        if ($Arguments[1] -ceq '-tt') {
            if ($Arguments.Count -lt 3 -or $splitStreams) { throw 'A forced shell TTY requires a command and merged streams.' }
            $firstCommandToken = 2
            $nativeArguments += '-tt'
        } elseif ($splitStreams) { $nativeArguments += '-T' }
        # Keep arguments literal. Supply EOF inside Android for legacy ADB transports.
        $literals = foreach ($token in $Arguments[$firstCommandToken..($Arguments.Count - 1)]) {
            "'" + $token.Replace("'", ("'" + '"' + "'" + '"' + "'")) + "'"
        }
        $redirect = if ($splitStreams) { ' </dev/null' } else { ' 2>&1 </dev/null' }
        $nativeArguments += ($literals -join ' ') + $redirect
    } else { $nativeArguments += $Arguments }
    $capture = Invoke-GenerationProcess -FilePath $AdbPath -Arguments $nativeArguments -TimeoutSec $TimeoutSec @CaptureOptions
    $capture | Add-Member -NotePropertyName serialNumber -NotePropertyValue $SerialNumber
    $capture | Add-Member -NotePropertyName arguments -NotePropertyValue @($Arguments)
    if ($splitStreams) { $capture | Add-Member -NotePropertyName splitShellStreams -NotePropertyValue $true }
    return $capture
}

function Test-GenerationFileList {
    param([string]$Text)
    $lines = @((ConvertTo-GenerationLineEndings $Text) -split "`n" | Where-Object { $_ -match '\S' })
    return $lines.Count -ge 3 -and @($lines | Select-Object -Unique).Count -ge 3 -and
        @($lines | Where-Object { $_ -notmatch '^[ \t]*[a-zA-Z0-9_.+/-]+[ \t]*$' }).Count -eq 0
}

function Invoke-GenerationLogcatHelpProbe {
    param([string]$SerialNumber, [string[]]$Arguments, [int]$TimeoutSec, [scriptblock]$Runner, [string]$Pattern, [string]$Tag)
    if ($Arguments.Count -ne 2 -or $Arguments[0] -cne 'shell' -or $Arguments[1] -cnotmatch '^[a-zA-Z0-9_][a-zA-Z0-9_.-]*$') {
        throw 'Logcat help requires a bare system binary invocation.'
    }
    $name = $Arguments[1]
    if (!$Tag) { $Tag = $name }
    if ($Tag -cnotmatch '^[a-zA-Z0-9_][a-zA-Z0-9_.-]*$') { throw 'Invalid logcat help tag.' }
    $path = "/system/bin/$name"
    $matchUsage = [regex]::new($Pattern, [Text.RegularExpressions.RegexOptions]::None, [TimeSpan]::FromMilliseconds(250))
    $scriptText = 'echo POWERADB_HELP_PID=$$; exec ' + $path
    $shell = & $Runner -SerialNumber $SerialNumber -Arguments @('shell','sh','-c',$scriptText) -TimeoutSec $TimeoutSec
    $capture = $shell | Select-Object *
    $capture | Add-Member -NotePropertyMembers @{ shellCapture = $shell; arguments = @($Arguments) } -Force
    if ($shell.timedOut -or $shell.incomplete) { return $capture }
    $marker = [regex]::Match((ConvertTo-GenerationLineEndings $shell.output), '\APOWERADB_HELP_PID=([1-9][0-9]*)\n')
    if (!$marker.Success) { return $capture }
    $capture.output = (ConvertTo-GenerationLineEndings $shell.output).Substring($marker.Length)
    if ($shell.exitCode -in 126,127) {
        $access = & $Runner -SerialNumber $SerialNumber -Arguments @('shell','ls','-ld',$path) -TimeoutSec $TimeoutSec
        $capture | Add-Member -NotePropertyName pathAccessCapture -NotePropertyValue $access
        if (!$access.timedOut -and !$access.incomplete -and $access.exitCode -ne 0 -and
            $access.output.Trim() -ceq "ls: ${path}: Permission denied") {
            $capture.output += $access.output
        }
        return $capture
    }
    if (![string]::IsNullOrWhiteSpace($capture.output) -or ![string]::IsNullOrWhiteSpace($shell.localError)) { return $capture }
    $processId = $marker.Groups[1].Value
    $log = & $Runner -SerialNumber $SerialNumber -Arguments @('logcat','-d','-b','main',"--pid=$processId",'-v','raw','-s',"${Tag}:E") -TimeoutSec $TimeoutSec
    $capture | Add-Member -NotePropertyName logcatCapture -NotePropertyValue $log
    if (!$log.timedOut -and !$log.incomplete -and $log.exitCode -eq 0 -and [string]::IsNullOrWhiteSpace($log.localError)) {
        $usage = @((ConvertTo-GenerationLineEndings $log.output) -split "`n" | Where-Object { $_ -and $matchUsage.IsMatch($_) })
        if ($usage.Count -eq 1) {
            $capture.output = $usage[0] + "`n"
            $capture | Add-Member -NotePropertyName capturedHelpChannel -NotePropertyValue 'LOGCAT'
        }
    }
    return $capture
}

function Get-AdbGenerationAssessment {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Capture, [string]$CommandKey = '', [int]$ApiMajor = 0,
          [string[]]$HelpPatterns = @(), [string]$RequiredHelpPattern)
    $text = (@([string](Get-GenerationValue $Capture 'output' ''), [string](Get-GenerationValue $Capture 'localError' '')) |
        Where-Object { $_.Length -gt 0 }) -join "`n"
    $text = ConvertTo-GenerationLineEndings $text
    $originalText = $text
    $normalizationSteps = @()
    if ($CommandKey -ceq 'shell dumpsys media.metrics' -and
        $text.StartsWith("Recognized parameters:`n", [StringComparison]::Ordinal) -and $text.EndsWith([string][char]0)) {
        $text = $text.TrimEnd([char]0)
        $normalizationSteps += [pscustomobject]@{ kind = 'MEDIA_METRICS_HELP_TERMINATOR'; lineCount = 0 }
    }
    $builtinRejection = $null
    if ($CommandKey -cmatch '^shell ([a-zA-Z0-9_.-]+)$') {
        $name = [regex]::Escape($Matches[1])
        $prefix = "(?:/system/bin/)?(?:sh|mksh):[ \t]+${name}:[ \t]+"
        $builtinUsage = [regex]::Match($text, "\A(?<diagnostic>(?<prefix>$prefix)(?:--|-[a-zA-Z0-9]):[ \t]+unknown option[ \t]*)\n\k<prefix>(?=usage:[ \t]+$name(?:[ \t]|\n|\z))")
        if ($builtinUsage.Success) {
            $builtinRejection = $builtinUsage.Groups['diagnostic'].Value
            $text = $builtinRejection + "`n" + $text.Substring($builtinUsage.Length)
            $normalizationSteps += [pscustomobject]@{ kind = 'SHELL_BUILTIN_USAGE_PREFIX'; lineCount = 1 }
        }
    }
    if ($CommandKey -in @('shell dexdump','shell dexlist')) {
        $tool = $CommandKey.Substring(6)
        $timestamp = '\d{2}-\d{2}[ \t]+\d{2}:\d{2}:\d{2}(?:\.\d+)?'
        $processIds = '[ \t]+\d+[ \t]+\d+[ \t]+'
        $prefix = "(?m)^(?:$timestamp$processIds[VDIWEF][ \t]+${tool}[ \t]*:[ \t]+\w+\.(?:cc|cpp|c):\d+[ \t]?|$tool[ \t]+[VDIWEF][ \t]+$timestamp$processIds\w+\.(?:cc|cpp|c):\d+\][ \t]?)"
        $prefixCount = [regex]::Matches($text, $prefix).Count
        if ($prefixCount -gt 0) {
            $text = [regex]::Replace($text, $prefix, '')
            $normalizationSteps += [pscustomobject]@{ kind = 'ANDROID_LOG_PREFIX'; lineCount = $prefixCount }
        }
    }
    if ($CommandKey -in @('shell cat','shell dd','shell du')) {
        $name = $CommandKey.Substring('shell '.Length)
        $joined = "(?im)^unknown option -- -(?=usage: $name[ \t])"
        $joinedCount = [regex]::Matches($text, $joined).Count
        if ($joinedCount -gt 0) {
            $text = [regex]::Replace($text, $joined, "unknown option -- -`n")
            $normalizationSteps += [pscustomobject]@{ kind = 'SPLIT_LEGACY_OPTION_DIAGNOSTIC'; lineCount = $joinedCount }
        }
    }
    if ($CommandKey -ceq 'shell dumpsys dropbox' -and $ApiMajor -in 24, 25 -and
        ((Get-GenerationValue $Capture 'arguments' @()) -join ' ') -ceq $CommandKey -and
        (Get-GenerationValue $Capture 'exitCode') -eq 0 -and (Get-GenerationValue $Capture 'stopReason' 'COMPLETED') -ceq 'COMPLETED' -and
        !(Get-GenerationValue $Capture 'timedOut' $false) -and !(Get-GenerationValue $Capture 'incomplete' $false) -and
        [string]::IsNullOrWhiteSpace((Get-GenerationValue $Capture 'localError' '')) -and
        $text -cmatch '\A[ \t]*Drop box contents: [0-9]+ entries[ \t]*\n' -and
        $text -cmatch '(?m)^(Usage: dumpsys dropbox \[--print\|--file\] \[YYYY-mm-dd\] \[HH:MM:SS\] \[tag\])[ \t]*\n*\z') {
        $footer = $Matches[1]
        $prefixLength = $text.LastIndexOf($footer, [StringComparison]::Ordinal)
        $lineCount = @($text.Substring(0, $prefixLength) -split "`n").Count - 1
        $text = $footer + "`n"
        $normalizationSteps += [pscustomobject]@{ kind = 'DROPBOX_RUNTIME_PREFIX'; lineCount = $lineCount }
    }
    $lines = @($text -split "`n")
    $diagnostics = New-Object 'System.Collections.Generic.List[object]'
    $helpPattern = '(?i)^[ \t]*(?:(?:usage|syntax|available commands|subcommands|sub-commands|SUBCMDs):|[a-z0-9_. ()-]+ commands:)'
    $hasHelp = @($lines | Where-Object { $_ -match $helpPattern }).Count -gt 0
    if ($CommandKey -ceq 'shell bu' -and
        $text -cmatch '\A[ \t\n]*backup[ \t]+\[-user USER_ID\][^\n]*' -and
        $text -cmatch '(?m)^[ \t]+restore[ \t]+\[-user USER_ID\][ \t]+FILE[ \t]+restore device contents from FILE[ \t]*$') {
        $hasHelp = $true
    }
    if (-not $hasHelp -and $CommandKey -clike 'shell cmd *') {
        $serviceHeading = '(?im)^[ \t]*[a-z][a-z0-9_. ()-]* commands(?: for tests)?[ \t]*:?[ \t]*\n[ \t]*help[ \t]*\n[ \t]+Prints? this help(?: text)?\.'
        $commandSection = '(?im)^Commands:[ \t]*\n[ \t]+[a-z][\w-]*[ \t]+[^\n]+\n[ \t]+[^\n]+\n(?:[ \t]*\n)*[ \t]+[a-z][\w-]*[ \t]+[^\n]+\n[ \t]+[^\n]+'
        $syntaxList = '(?m)\A[ \t\n]*help[ \t]*\n(?:[a-z][a-z0-9_-]*[ \t]+(?:[A-Z][A-Z0-9_]*|\[[a-zA-Z0-9_]+\])(?:[ \t]+(?:[A-Z][A-Z0-9_]*|\[[a-zA-Z0-9_]+\]))*[ \t]*\n){2,}'
        $hasHelp = $text -match $serviceHeading -or $text -match $commandSection -or $text -cmatch $syntaxList
    }
    if ($CommandKey -ceq 'shell dd' -and $text -match '(?im)^dd: usage:[ \t]+dd[ \t]+\[operand \.\.\.\][ \t]*$') { $hasHelp = $true }
    if ($CommandKey -ceq 'shell pintool' -and
        $text -cmatch '(?m)^[ \t]*Expected usage: pintool <mode> <required> \[option\][ \t]*$' -and
        $text -cmatch '(?m)^[ \t]*\./pintool <MODE>[ \t]*$') { $hasHelp = $true }
    $matchedHelpPatterns = @()
    foreach ($pattern in $HelpPatterns) {
        if ([regex]::IsMatch($text, $pattern, [Text.RegularExpressions.RegexOptions]::None, [TimeSpan]::FromMilliseconds(250))) {
            $hasHelp = $true
            $matchedHelpPatterns += $pattern
        }
    }
    # These runtime signatures preserve the exclusions in Test-HelpDocHeuristic.
    $dataPattern = '(?im)^[ \t]*(?:\[[ \t]*\d+\.\d+\]|\[[\w.-]+\]:[ \t]*\[|(?:PID[ \t]+USER|USER[ \t]+PID|Tasks:|Mem:)|DUMP OF SERVICE|Service .* status:|Filesystem[ \t]+(?:1K-blocks|1024-blocks|Size|Used)|Currently running services:|\d{2}-\d{2}[ \t]+\d{2}:\d{2}:\d{2}|(?:Mon|Tue|Wed|Thu|Fri|Sat|Sun)[ \t]+(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[ \t]+\d+|\d{1,2}:\d{2}:\d{2}[ \t]+up\b)'
    $hasData = $text -match $dataPattern
    if ($CommandKey -ceq 'shell dumpsys permissionmgr' -and
        $text -cmatch '\A# com\.android\.permissioncontroller\.PermissionControllerProto\$PermissionControllerDumpProto@[0-9A-Fa-f]+\n[ \t]*auto_revoke[ \t]*\{') { $hasData = $true }
    if ($CommandKey -ceq 'shell dmesg' -and $text -match '(?m)^<[0-7]>\[[ \t]*\d+\.\d+\][ \t]+\S') { $hasData = $true }
    if ($CommandKey -ceq 'shell pwd' -and $text -match '\A/[^\r\n]*\n?\z') { $hasData = $true }
    if ($CommandKey -in @('shell ls','shell toybox ls') -and (Test-GenerationFileList $text)) { $hasData = $true }
    if ($CommandKey -eq 'shell sqlite3' -and $text -match '(?m)^SQLite version \d[^\n]*\nEnter "\.help" for instructions') { $hasData = $true }
    if ($CommandKey -eq 'shell tcpdump' -and $text -match '(?m)^listening on [^\n]+, link-type [^\n]+, capture size \d+ bytes') { $hasData = $true }
    if ($text -match '(?m)^uid=\d+\([^\r\n]*\)[ \t]+gid=\d+\(') { $hasData = $true }
    # Headers alone are not positive evidence that a rejected operand worked.
    if ($CommandKey -eq 'shell ps' -and -not $hasHelp -and $hasData -and $text -notmatch '(?m)^[ \t]*\S+[ \t]+\d+[ \t]+\d+[ \t]+\d+') { $hasData = $false }
    if ($CommandKey -eq 'shell df' -and -not $hasHelp -and $hasData -and $text -notmatch '(?m)^[ \t]*\S+[ \t]+\d+(?:\.\d+)?[KMGTPE]?[ \t]+\d') { $hasData = $false }
    $flagRows = @($lines | Where-Object { $_ -match '^[ \t]*-[a-zA-Z0-9][a-zA-Z0-9_-]*(?:[ \t]+|<|,)' }).Count
    if (-not $hasData -and ($flagRows -ge 2 -or ($flagRows -gt 0 -and $text -match '(?im)^[ \t]*(?:options|flags):'))) { $hasHelp = $true }
    if ($CommandKey -cmatch "^shell dumpsys (?<Service>$script:serviceNamePattern)$") {
        $serviceName = [regex]::Escape($Matches.Service)
        # A service may ignore the option and include documentation-like lines in a runtime dump.
        $serviceUsage = "(?i)\A[ \t\n]*(?:usage|syntax):[ \t]*(?:dumpsys[ \t]+)?$serviceName[ \t]+\S"
        $optionsHeading = '(?i)\A[ \t\n]*[a-z0-9_. ()/-]+ dump options[ \t]*:'
        $serviceOptions = "(?i)\A[ \t\n]*dumpsys[ \t]+$serviceName[ \t]+options:[ \t]*\n(?:[ \t]+--?[a-z0-9][a-z0-9_-]*(?:[ \t]+[^:\n]+)?:[ \t]*\S[^\n]*\n?)+[ \t\n]*\z"
        $hasHelp = -not $hasData -and ($matchedHelpPatterns.Count -gt 0 -or $text -match $serviceUsage -or $text -match $serviceOptions -or
            ($text -match $optionsHeading -and @($lines | Where-Object { $_ -match '\S' }).Count -ge 2))
    }
    if ($RequiredHelpPattern -and -not [regex]::IsMatch($text, $RequiredHelpPattern, [Text.RegularExpressions.RegexOptions]::None, [TimeSpan]::FromMilliseconds(250))) {
        $hasHelp = $false
    }
    # Only diagnostic-shaped complete lines match. Descriptions and examples are retained.
    $patterns = [ordered]@{
        LINKER_WARNING = '(?i)^WARNING:[ \t]+linker:.*(?:text relocations|unused DT entry)'
        ADB_NOTICE = '^\* daemon (?:not running|started successfully)'
        SWITCH_REJECTED = '(?i)^(?:Error:[ \t]*)?(?:[\w./-]+:[ \t]*)?(?:invalid option|unknown option|unrecognized option|illegal option|bad option|unknown command|unrecognized command|unsupported command|unrecognized argument)\b'
        ARGUMENT_REQUIRED = '(?i)^[\w.+/-]+:[ \t]+Needs[ \t]+(?:\d+[ \t]+arguments?|-[a-z]+)(?:[ \t]+\(see "[^"]+ --help"\))?[ \t]*$'
        ARGUMENT_ERROR = '(?i)^(?:(?:Error|[\w./-]+):[ \t]*)?Invalid argument[ \t]*$'
        MISSING_IMPLEMENTATION = '(?i)^[ \t]*No shell command implementation\.[ \t]*$'
        NOT_FOUND = '(?i)^(?:/system/bin/)?(?:sh|mksh):.*(?:not found|inaccessible or not found)[ \t]*$'
        PERMISSION_DENIED = '(?i)^(?:(?:Error|[\w./-]+):[ \t]*)?(?:permission denied|permission denial:|.*SecurityException:)'
        FATAL = '(?i)^(?:(?:Error|[\w./-]+):[ \t]*)?(?:segmentation fault|illegal instruction|aborted\b|fatal exception|exception in thread|java\.[\w.]+Exception\b)'
        TRANSPORT_ERROR = '(?i)^adb(?:\.exe)?:[ \t]*(?:error:|device .* not found|no devices|device offline|failed to)'
    }
    if ($CommandKey -eq 'shell content') {
        $patterns['CONTENT_USAGE_ERROR'] = '^\[ERROR\][ \t]+Unsupported operation:[ \t]+(?:null|--help|-h|help)[ \t]*$'
    }
    if ($CommandKey -ceq 'shell appwidget' -and $text -match '\Ausage:[ \t]+adb shell appwidget(?:[ \t]|$)') {
        $patterns['SWITCH_REJECTED'] += '|^\[ERROR\][ \t]+Unsupported operation:[ \t]+(?:--help|-h|help)[ \t]*$'
        $patterns['MISSING_OPERAND'] = '^\[ERROR\][ \t]+Unsupported operation:[ \t]+null[ \t]*$'
    }
    if ($CommandKey -ceq 'shell sm' -and $ApiMajor -eq 23 -and
        $text -cmatch '\Ausage: sm list-disks \[adoptable\][ \t]*\n[\s\S]*\nError: java\.lang\.IllegalArgumentException[ \t\n]*\z') {
        $patterns['ARGUMENT_ERROR'] += '|^Error: java\.lang\.IllegalArgumentException[ \t]*$'
    }
    if ($CommandKey -eq 'shell dumpsys') {
        $patterns['DUMPSYS_HELP_UNSUPPORTED'] = "^Can't find service:[ \t]+--help[ \t]*$"
    }
    if ($CommandKey -cmatch "^shell dumpsys (?<Service>$script:serviceNamePattern)$") {
        $service = [regex]::Escape($Matches.Service)
        $patterns['TRANSPORT_ERROR'] += "|(?-i:^Error with service '${service}' while dumping: FAILED_TRANSACTION[ \t]*$)"
    }
    if ($CommandKey -ceq 'shell bu' -and
        $text -cmatch '\A(?:WARNING: bu is deprecated and may be removed in a future release)[ \t]*\n[ \t\n]*Usage: bu[ \t]+<command>') {
        $patterns['HELP_EXIT_NOTICE'] = '^WARNING: bu is deprecated and may be removed in a future release[ \t]*$'
    }
    if ($CommandKey -ceq 'shell incident_helper' -and $text -cmatch '(?m)^usage: incident_helper -s SECTION[ \t]*$') {
        $patterns['HELP_EXIT_NOTICE'] = '^Start incident_helper\.\.\.[ \t]*$'
    }
    if ($CommandKey -ceq 'shell abx' -and $text -cmatch '\Ajava\.lang\.IllegalArgumentException: Unsupported conversion[ \t]*\n[ \t\n]*usage: abx2xml [^\n]+\nusage: xml2abx [^\n]+') {
        $patterns['SWITCH_REJECTED'] += '|^java\.lang\.IllegalArgumentException: Unsupported conversion[ \t]*$'
    }
    if ($CommandKey -ceq 'shell abx2xml' -and
        $text -cmatch '\Ajava\.lang\.IllegalArgumentException: Missing arguments[ \t]*\n[ \t\n]*usage: abx2xml [^\n]+\nusage: xml2abx [^\n]+') {
        $patterns['ARGUMENT_REQUIRED'] += '|^java\.lang\.IllegalArgumentException: Missing arguments[ \t]*$'
    }
    if ($CommandKey -cmatch '^shell dalvikvm(?:32|64)?$' -and
        $text -cmatch '\AUnknown argument: --help[ \t]*\ndalvikvm: \[options\] class \[argument \.\.\.\]') {
        $patterns['SWITCH_REJECTED'] += '|^Unknown argument: --help[ \t]*$'
    }
    if ($CommandKey -ceq 'shell dalvikvm' -and $ApiMajor -in 16,17,18 -and
        $text -cmatch '(?m)^Unrecognized option ''--help''[ \t]*$' -and
        $text -cmatch '(?m)^dalvikvm: \[options\] class \[argument \.\.\.\][ \t]*$') {
        $patterns['HELP_EXIT_NOTICE'] = '^Dalvik VM init failed \(check log file\)[ \t]*$'
    }
    if ($CommandKey -ceq 'shell dalvikvm' -and $ApiMajor -eq 19 -and
        ((Get-GenerationValue $Capture 'arguments' @()) -join ' ') -cmatch '^shell dalvikvm -help \S+$' -and
        $text -cmatch '(?m)^dalvikvm: \[options\] class \[argument \.\.\.\][ \t]*$') {
        $patterns['HELP_EXIT_NOTICE'] = '^Failed to initialize runtime \(check log for details\)[ \t]*$'
    }
    if ($CommandKey -ceq 'shell oatdump' -and $text -match '(?m)^Usage: oatdump \[options\]') {
        $patterns['SWITCH_REJECTED'] += '|^Unknown argument --help[ \t]*$'
    }
    if ($CommandKey -ceq 'shell gsi_tool' -and $text -cmatch '(?m)^Usage:\n[ \t]*gsi_tool[ \t]+<[^\n>]+>[ \t]+\[options\]') {
        $patterns['GSI_SERVICE_WAIT'] = '^ServiceManager W \d{2}-\d{2} \d{2}:\d{2}:\d{2}(?:\.\d+)?[ \t]+\d+[ \t]+\d+[ \t]+Waited one second for gsiservice \(is service started\? are binder threads started and available\?\)[ \t]*$'
    }
    if ($CommandKey -in @('shell dexdump', 'shell dexlist')) { $patterns['MISSING_OPERAND'] = '(?i)^(?:(?:dexdump|dexlist): )?No file specified[ \t]*$' }
    if ($CommandKey -eq 'shell showmap') { $patterns['MISSING_OPERAND'] = '^Invalid arguments: Must provide <pid> at the end[ \t]*$' }
    if ($CommandKey -eq 'shell df') { $patterns['HELP_ARGUMENT_OPERAND'] = '^(?:--help|-h|help): No such file or directory[ \t]*$' }
    if ($CommandKey -eq 'shell ps') { $patterns['HELP_ARGUMENT_OPERAND'] = "^bad pid '(?:--help|-h|help)'[ \t]*$" }
    if ($CommandKey -eq 'shell pwd') { $patterns['SWITCH_REJECTED'] += '|^(?:/system/bin/)?(?:sh|mksh): pwd: (?:--|-h): unknown option[ \t]*$' }
    if ($builtinRejection) { $patterns['SWITCH_REJECTED'] += '|^' + [regex]::Escape($builtinRejection) + '$' }
    if ($CommandKey -ceq 'shell aflags') { $patterns['PERMISSION_DENIED'] += '|^Error: must be root[ \t]*$' }
    if ($CommandKey -ceq 'shell bootctl' -and (Get-GenerationValue $Capture 'exitCode') -eq 70) {
        $patterns['DEPENDENCY_UNAVAILABLE'] = '^(?:Error getting bootctrl v1\.0 module\.|Failed to get bootctl module\.)[ \t]*$'
    }
    if ($CommandKey -cmatch '^shell ip(?: |$)') {
        $patterns['PERMISSION_DENIED'] += '|^(?:request send failed|Cannot open netlink socket): Permission denied[ \t]*$'
        $patterns['FATAL'] += '|^RTNETLINK answers: No such file or directory[ \t]*$'
    }
    if ($null -ne (Get-GenerationValue $Capture 'pathAccessCapture') -and $CommandKey -cmatch '^shell ([\w.-]+)$') {
        $leaf = [regex]::Escape($Matches[1])
        $patterns['PERMISSION_DENIED'] += "|^ls: /system/(?:x?bin)/${leaf}: Permission denied[ \t]*$"
    }
    $patterns['UNHANDLED_OPERATION'] = '(?i)^(?:\[ERROR\][ \t]*)?(?:[\w./-]+:[ \t]*)?unsupported operation\b'
    $documentedWarning = if ($CommandKey -cin 'shell blkdiscard', 'shell toybox blkdiscard' -and $hasHelp -and
        (Get-GenerationValue $Capture 'exitCode') -eq 0 -and $text -match '(?m)^usage: blkdiscard[ \t]+') {
        '(?!WARNING: All discarded data is permanently lost![ \t]*$)'
    } else { '' }
    $patterns['UNRECOGNIZED_ERROR'] = "(?i)^$documentedWarning(?:\[ERROR\]|Error:|WARNING:)[ \t]*"
    for ($i = 0; $i -lt $lines.Count; $i++) {
        foreach ($rule in $patterns.Keys) {
            if ($lines[$i] -match $patterns[$rule]) {
                $diagnostics.Add([pscustomobject]@{ kind = $rule; line = $i + 1; text = $lines[$i]; removed = $false })
                break
            }
        }
    }
    if ($hasHelp -and $hasData) { $diagnostics.Add([pscustomobject]@{ kind = 'MIXED_OUTPUT'; line = 0; text = 'Help and runtime signatures coexist.'; removed = $false }) }
    $first = 0
    $last = $lines.Count - 1
    while ($first -le $last -and [string]::IsNullOrWhiteSpace($lines[$first])) { $first++ }
    while ($last -ge $first -and [string]::IsNullOrWhiteSpace($lines[$last])) { $last-- }
    # Strip only known removable diagnostics at the document boundaries.
    foreach ($direction in @('start', 'end')) {
        while ($first -le $last) {
            $index = if ($direction -eq 'start') { $first } else { $last }
            if ([string]::IsNullOrWhiteSpace($lines[$index])) {
                if ($direction -eq 'start') { $first++ } else { $last-- }
                continue
            }
                $match = @($diagnostics | Where-Object { $_.line -eq ($index + 1) -and $_.kind -in @('LINKER_WARNING', 'ADB_NOTICE', 'SWITCH_REJECTED', 'CONTENT_USAGE_ERROR', 'MISSING_OPERAND', 'ARGUMENT_REQUIRED', 'ARGUMENT_ERROR', 'HELP_EXIT_NOTICE', 'GSI_SERVICE_WAIT') })
            if ($match.Count -eq 0) { break }
            $match[0].removed = $true
            if ($direction -eq 'start') { $first++ } else { $last-- }
        }
    }
    $normalized = ''
    if ($hasHelp -and $first -le $last) {
        $normalized = (($lines[$first..$last] | ForEach-Object { $_.TrimEnd() }) -join "`n").Trim("`n")
        if ($ApiMajor -ge 16 -and $ApiMajor -le 23) { $normalized = $normalized -replace '\n{3,}', "`n`n" }
        if ($normalized.Length -gt 0) { $normalized += "`n" }
    }
    $kind = if ($hasHelp) { 'HELP' } elseif ([string]::IsNullOrWhiteSpace($text)) { 'EMPTY' }
        elseif ($hasData) { 'DATA' } else { 'UNKNOWN' }
    $failure = [bool](Get-GenerationValue $Capture 'timedOut' $false) -or [bool](Get-GenerationValue $Capture 'incomplete' $false) -or
        @($diagnostics | Where-Object { $_.kind -in @('FATAL', 'PERMISSION_DENIED', 'TRANSPORT_ERROR', 'DEPENDENCY_UNAVAILABLE') }).Count -gt 0
    $unremoved = @($diagnostics | Where-Object { -not $_.removed })
    $status = 'UNRESOLVED'
    if ($failure -or (-not $hasHelp -and @($diagnostics | Where-Object kind -eq 'ARGUMENT_ERROR').Count -gt 0)) { $status = 'EXECUTION_FAILED' }
    elseif ($hasHelp) {
        if ($unremoved.Count -eq 0) { $status = if ($diagnostics.Count -gt 0) { 'VALID_WITH_DIAGNOSTICS' } else { 'VALID' } }
    } elseif (@($diagnostics | Where-Object kind -eq 'MISSING_IMPLEMENTATION').Count -gt 0) { $status = 'MISSING_IMPLEMENTATION' }
    elseif (@($diagnostics | Where-Object kind -eq 'NOT_FOUND').Count -gt 0) { $status = 'NOT_FOUND' }
    elseif ($kind -eq 'DATA' -and $unremoved.Count -eq 0 -and (Get-GenerationValue $Capture 'exitCode') -eq 0) { $status = 'VALID_NO_HELP' }
    if ((Get-GenerationValue $Capture 'stopReason' '') -in @('SAMPLE_DATA', 'SAMPLE_UNKNOWN', 'BINARY_OUTPUT')) { $status = 'UNRESOLVED' }
    $accepted = $null
    if (@($diagnostics | Where-Object { $_.kind -in @('SWITCH_REJECTED', 'DUMPSYS_HELP_UNSUPPORTED', 'HELP_ARGUMENT_OPERAND') -or ($_.kind -eq 'CONTENT_USAGE_ERROR' -and $_.text -notmatch 'null[ \t]*$') }).Count -gt 0) { $accepted = $false }
    elseif ($hasHelp -and -not $failure -and @($diagnostics | Where-Object { $_.kind -in @('CONTENT_USAGE_ERROR','MISSING_OPERAND','ARGUMENT_REQUIRED','ARGUMENT_ERROR') }).Count -eq 0 -and (Get-GenerationValue $Capture 'exitCode') -eq 0) { $accepted = $true }
    [pscustomobject]@{ contentKind = $kind; status = $status; hasHelp = $hasHelp; normalizedText = $normalized;
        switchAccepted = $accepted; diagnostics = @($diagnostics.ToArray()); matchedHelpPatterns = $matchedHelpPatterns; normalizationSteps = $normalizationSteps; rawHash = Get-AdbGenerationHash $originalText }
}

function Get-AdbGenerationBinaryInventory {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Capture)
    $names = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
    $issues = New-Object 'System.Collections.Generic.List[string]'
    $text = ConvertTo-GenerationLineEndings ([string](Get-GenerationValue $Capture 'output' ''))
    foreach ($line in @($text -split "`n")) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        # Keep the original binary filters: reject complete error rows before tokenizing.
        if ($line -match '(?i)^[ \t]*ls:|permission denied|no such file|^[ \t]*adb(?:\.exe)?:') { $issues.Add($line); continue }
        $tokens = @($line.Trim() -split '[ \t]+')
        if (@($tokens | Where-Object { $_ -cne '[' -and $_ -notmatch '^[a-zA-Z0-9_][a-zA-Z0-9_.+-]*$' }).Count -gt 0) { $issues.Add($line); continue }
        foreach ($token in $tokens) { [void]$names.Add($token) }
    }
    $localError = [string](Get-GenerationValue $Capture 'localError' '')
    if ($localError.Length -gt 0) { $issues.Add($localError) }
    $usable = $names.Count -gt 0 -and -not [bool](Get-GenerationValue $Capture 'timedOut' $false) -and -not [bool](Get-GenerationValue $Capture 'incomplete' $false)
    [pscustomobject]@{ names = @($names | Sort-Object -CaseSensitive); usable = $usable;
        complete = $usable -and $issues.Count -eq 0 -and (Get-GenerationValue $Capture 'exitCode') -eq 0;
        issues = @($issues.ToArray()) }
}

function Find-AdbGenerationSubcommands {
    [CmdletBinding()]
    param([AllowEmptyString()][string]$Text, [Parameter(Mandatory)][string]$Parent,
          [string]$ApiLevel, [ValidateSet('HELP', 'LIST')][string]$Source = 'HELP',
          [ValidateSet('Generic', 'Svc', 'Cmd', 'Toybox', 'Toolbox', 'Dumpsys')][string]$Extractor = 'Generic',
          [string[]]$SourceArguments = @(), [switch]$HasChildHelpMechanism, [switch]$InventoryOnly)
    $findings = New-Object 'System.Collections.Generic.List[object]'
    $lines = @((ConvertTo-GenerationLineEndings $Text) -split "`n")
    $inSection = $Source -eq 'LIST'
    $entryIndent = $null
    $sectionEvidence = $null
    $hasGlobalHelp = [bool]$HasChildHelpMechanism -or ($Source -eq 'HELP' -and $Text -match '(?im)^[ \t]*help[ \t]+.*\b(?:subcommands|sub-commands)\b')
    $legacyServiceList = $Source -ceq 'LIST' -and $Extractor -eq 'Dumpsys' -and
        ($SourceArguments -join ' ') -ceq 'shell service list'
    if ($legacyServiceList -and $lines[0] -cnotmatch '^Found \d+ services:[ \t]*$') { return }
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        $name = $null
        $suggested = $null
        $type = 'CANDIDATE'
        if ($Source -eq 'HELP' -and $line -match '(?i)^[ \t]*(?:(?:available |[a-z0-9_. ()-]+ )?commands|(?:available )?subcommands|sub-commands|SUBCMDs|(?:available )?(?:services|applets|shortcuts)):[ \t]*$') {
            $inSection = $true
            $entryIndent = $null
            $sectionEvidence = [pscustomobject]@{ line = $i + 1; text = $line }
            continue
        }
        if ($Source -eq 'HELP' -and $line -match '(?i)^[ \t]*(?:options|flags|examples|usage|syntax):') {
            $headingIndent = [regex]::Match($line, '^[ \t]*').Length
            if ($Extractor -ne 'Generic' -or $null -eq $entryIndent -or $headingIndent -le $entryIndent) { $inSection = $false }
        }
        if ($Source -eq 'HELP' -and $hasGlobalHelp -and $line -match '(?i)^[ \t]*(?<Switch>--?[a-z][a-z0-9-]*):?[ \t]+.*\blist\b.*\b(?:commands|subcommands|services|applets)\b') {
            $type = 'LIST_QUERY_HINT'; $suggested = $Matches.Switch
        } elseif ($inSection -and -not [string]::IsNullOrWhiteSpace($line)) {
            if ($legacyServiceList -and $i -eq 0) { continue }
            if ($Source -eq 'LIST' -and $line -match '(?i)^[ \t]*(?:currently running services|available commands|toybox .*multicall binary)[ :]*') { continue }
            if ($Source -eq 'LIST' -and $Extractor -in @('Toybox', 'Toolbox')) {
                foreach ($token in ($line.Trim() -split '[ \t]+')) {
                    if ($token -in @($Extractor, 'help')) { continue }
                    if ($token -notmatch '^[a-zA-Z0-9_][a-zA-Z0-9_.-]*$') {
                        $findings.Add([pscustomobject]@{ name = $null; kind = 'UNPARSED_SECTION'; line = $i + 1; evidence = $line; suggestedArguments = @() })
                    } elseif ($seen.Add($token)) {
                        $findings.Add([pscustomobject]@{ name = $token; kind = 'CANDIDATE'; line = $i + 1; evidence = $line; suggestedArguments = @() })
                    }
                }
                continue
            }
            if ($legacyServiceList) {
                if ($line -cmatch "^[ \t]*\d+[ \t]+(?<Name>$script:serviceNamePattern):[ \t]+\[[^\]\r\n]*\][ \t]*$") {
                    $name = $Matches.Name
                } else { $type = 'UNPARSED_SECTION' }
            } elseif ($Source -eq 'HELP' -and $Extractor -eq 'Generic') {
                $indent = [regex]::Match($line, '^[ \t]*').Length
                if ($null -ne $entryIndent -and $indent -gt $entryIndent) { continue }
                if ($null -ne $entryIndent -and $indent -lt $entryIndent) { $inSection = $false; continue }
                if ($line -cmatch '^[ \t]+(?<Name>[a-z][a-z0-9_.-]*)(?:[ \t]+.*)?$') {
                    if ($null -eq $entryIndent) { $entryIndent = $indent }
                    $name = $Matches.Name
                    if ($line -match '\[?--help\b') { $suggested = '--help' }
                } else { $type = 'UNPARSED_SECTION' }
            }
            elseif ($Source -eq 'LIST' -and $Extractor -in @('Cmd','Dumpsys') -and $line -cmatch "^[ \t]*(?<Name>$script:serviceNamePattern)[ \t]*$") { $name = $Matches.Name }
            elseif ($Source -eq 'LIST' -and $line -match '^[ \t]*(?<Name>[a-zA-Z0-9_][a-zA-Z0-9_.-]*)[ \t]*$') { $name = $Matches.Name }
            elseif ($Source -eq 'HELP' -and $line -match '^[ \t]{2,}(?<Name>[a-zA-Z][a-zA-Z0-9_-]*)[ \t]{2,}\S') { $name = $Matches.Name }
            elseif ($Source -eq 'HELP' -and $line -match '^[ \t]{2,}(?<Name>[a-zA-Z][a-zA-Z0-9_-]*)[ \t]+\[?--help\b') { $name = $Matches.Name; $suggested = '--help' }
            elseif ($Source -eq 'HELP' -and $line -match '^\S.*:[ \t]*$') { $inSection = $false; continue }
            else { $type = 'UNPARSED_SECTION' }
        } else { continue }
        if (($Source -ne 'LIST' -or $Extractor -ne 'Cmd') -and
            ($name -in @('help', 'usage', 'options', 'flags', 'commands', 'subcommands', 'toybox', 'busybox') -or
             ($null -ne $name -and $name -ceq ($Parent -split ' ')[-1]))) { continue }
        $identity = if ($null -ne $name) { $name } else { "$type|$line" }
        if ($seen.Add($identity)) {
            $findings.Add([pscustomobject]@{ name = $name; kind = $type; line = $i + 1; evidence = $line;
                suggestedArguments = $(if ($null -ne $suggested) { @($suggested) } else { @() }) })
        }
    }
    if ($Source -eq 'HELP' -and $hasGlobalHelp -and $null -ne $sectionEvidence -and $findings.Count -eq 0) {
        $findings.Add([pscustomobject]@{ name = $null; kind = 'UNPARSED_SECTION'; line = $sectionEvidence.line; evidence = $sectionEvidence.text; suggestedArguments = @() })
    }
    foreach ($finding in $findings) {
        $helpEvidence = $null
        if ($Source -eq 'LIST' -and $HasChildHelpMechanism -and $null -ne $finding.name) { $helpEvidence = 'CONFIGURED_CHILD_HELP' }
        elseif ($Source -eq 'HELP' -and $hasGlobalHelp) { $helpEvidence = 'GLOBAL_HELP' }
        elseif ($Source -eq 'HELP' -and $null -ne $finding.name -and $finding.evidence -match '(?<![\w-])--help(?![\w-])') { $helpEvidence = 'INLINE_HELP' }
        $eligible = $null -ne $helpEvidence
        if (-not $InventoryOnly -and -not $eligible) { continue }
        [pscustomobject]@{ id = Get-AdbGenerationHash "$ApiLevel|$Parent|$Source|$($finding.name)|$($finding.kind)|$($finding.evidence)";
            parent = $Parent; apiLevel = $ApiLevel; name = $finding.name; kind = $finding.kind;
            source = $Source; sourceArguments = @($SourceArguments); sourceHash = Get-AdbGenerationHash $Text;
            extractor = $Extractor; line = $finding.line; lineBasis = $(if ($Source -eq 'HELP') { 'NORMALIZED_HELP' } else { 'ORIGINAL_LIST' }); evidence = $finding.evidence;
            suggestedArguments = @($finding.suggestedArguments); helpEligible = $eligible; helpEvidence = $helpEvidence;
            reviewStatus = 'PENDING'; helpStatus = 'UNVERIFIED' }
    }
}

function Invoke-AdbGenerationDiscoveryProbe {
    [CmdletBinding()]
    param([string]$SerialNumber, [string[]]$Arguments, [int]$TimeoutSec = 10, [scriptblock]$Runner,
          [string]$Root, [string]$ApiLevel, [string]$BuildFingerprint, [string]$RulesHash,
          [string]$CommandKey, [string[]]$HelpPatterns = @(), [int]$SampleCharacters = 1000,
          [int]$MaxOutputBytes = 1048576, [switch]$Refresh, [switch]$SplitShellStreams)
    if ($Root -and $ApiLevel -notmatch '^\d+(?:\.\d+)?$') { throw 'Invalid discovery-cache API directory.' }
    $context = [ordered]@{ command = $CommandKey; arguments = @($Arguments); apiLevel = $ApiLevel; buildFingerprint = $BuildFingerprint;
        rulesHash = $RulesHash; helpPatterns = @($HelpPatterns); generatorHash = Get-GenerationImplementationHash; timeoutSec = $TimeoutSec; sampleCharacters = $SampleCharacters; maxOutputBytes = $MaxOutputBytes }
    if ($SplitShellStreams) { $context.splitShellStreams = $true }
    $key = Get-AdbGenerationHash ($context | ConvertTo-Json -Depth 10 -Compress)
    $cachePath = if ($Root) { Join-Path $Root "metadata/discovery-api-$ApiLevel.json" } else { $null }
    $cache = if ($cachePath -and (Test-Path -LiteralPath $cachePath)) { Get-Content -LiteralPath $cachePath -Raw -Encoding UTF8 | ConvertFrom-Json }
        else { [pscustomobject]@{ schemaVersion = 1; entries = [pscustomobject]@{} } }
    $old = Get-GenerationValue $cache.entries $key
    if (-not $Refresh -and $null -ne $old -and $old.reusable) {
        $capturePath = Join-Path $Root $old.capturePath
        if (Test-Path -LiteralPath $capturePath) {
            $content = [IO.File]::ReadAllText($capturePath)
            if ((Get-AdbGenerationHash $content) -eq $old.captureHash) {
                $capture = $content | ConvertFrom-Json
                $capture | Add-Member -NotePropertyName cacheHit -NotePropertyValue $true -Force
                $capture | Add-Member -NotePropertyName cacheKey -NotePropertyValue $key -Force
                return $capture
            }
        }
    }
    $sampleCommand = $CommandKey
    $sampleApi = [int]($ApiLevel -split '\.')[0]
    $samplePatterns = $HelpPatterns
    $evaluator = {
        param($Text)
        $sampleCapture = [pscustomobject]@{ output = $Text; localError = ''; exitCode = 0; timedOut = $false; incomplete = $false }
        $assessment = Get-AdbGenerationAssessment -Capture $sampleCapture -CommandKey $sampleCommand -ApiMajor $sampleApi -HelpPatterns $samplePatterns
        if ($assessment.hasHelp) { return 'CONTINUE' }
        if ($assessment.contentKind -eq 'DATA') {
            if ($sampleCommand -in @('shell sqlite3','shell tcpdump')) { return 'STREAMING_DATA' }
            return 'DATA'
        }
        return 'UNKNOWN'
    }
    $options = @{ SampleCharacters = $SampleCharacters; MaxOutputBytes = $MaxOutputBytes; SampleEvaluator = $evaluator }
    if ($SplitShellStreams) { $options.SplitShellStreams = $true }
    $capture = & $Runner -SerialNumber $SerialNumber -Arguments $Arguments -TimeoutSec $TimeoutSec -CaptureOptions $options
    $capture | Add-Member -NotePropertyName cacheHit -NotePropertyValue $false -Force
    $capture | Add-Member -NotePropertyName cacheKey -NotePropertyValue $key -Force
    if ($cachePath) {
        $relative = ".raw-adb-help/$ApiLevel/discovery-captures/$key/$([guid]::NewGuid().ToString('N')).json"
        Write-AdbGenerationJson -Path (Join-Path $Root $relative) -Value $capture
        $assessment = Get-AdbGenerationAssessment -Capture $capture -CommandKey $CommandKey -ApiMajor $sampleApi -HelpPatterns $HelpPatterns
        $stopReason = Get-GenerationValue $capture 'stopReason' 'COMPLETED'
        $reusable = -not $capture.timedOut -and (($stopReason -in @('SAMPLE_DATA','SAMPLE_UNKNOWN','BINARY_OUTPUT','OUTPUT_LIMIT')) -or
            ($stopReason -eq 'COMPLETED' -and -not $capture.incomplete -and $assessment.status -ne 'EXECUTION_FAILED'))
        $entry = [pscustomobject]@{ context = $context; evaluatedAt = [DateTime]::UtcNow.ToString('o'); reusable = $reusable;
            sample = Get-GenerationValue $capture 'sample' ''; decision = Get-GenerationValue $capture 'sampleDecision' 'COMPLETE';
            stopReason = $stopReason; status = $assessment.status; complete = -not $capture.incomplete;
            capturePath = $relative; captureHash = Get-AdbGenerationHash ([IO.File]::ReadAllText((Join-Path $Root $relative))) }
        $cache.entries | Add-Member -NotePropertyName $key -NotePropertyValue $entry -Force
        Write-AdbGenerationJson -Path $cachePath -Value $cache
    }
    return $capture
}

function Invoke-AdbGenerationCommand {
    [CmdletBinding()]
    param([string]$SerialNumber, [string]$CommandKey, [object[]]$Probes, [int]$ApiMajor,
          [int]$TimeoutSec = 10, [scriptblock]$Runner, [string[]]$HelpPatterns = @(),
          [scriptblock]$BareRunner, [switch]$DiscoverBare, [string]$BareExclusionReason,
          [ValidateRange(0, 10)][int]$HelpReadinessRetries = 0, [string]$RequiredHelpPattern, [switch]$SplitShellStreams)
    if ($null -eq $Runner) { $Runner = { param($SerialNumber, $Arguments, $TimeoutSec, $CaptureOptions = @{}) Invoke-AdbGenerationProbe @PSBoundParameters } }
    $attempts = New-Object 'System.Collections.Generic.List[object]'
    $best = $null
    $bestRank = -1
    $bareArguments = @($CommandKey -split ' ')
    if ($DiscoverBare -and -not $BareExclusionReason) {
        $Probes = @([pscustomobject]@{ arguments = $bareArguments; helpSwitch = '' }) + @($Probes | Where-Object { ($_.arguments -join "`0") -cne ($bareArguments -join "`0") })
    }
    foreach ($probe in $Probes) {
        $isBare = $DiscoverBare -and ($probe.arguments -join "`0") -ceq ($bareArguments -join "`0")
        if ($isBare -and $BareExclusionReason) { continue }
        $activeRunner = if ($DiscoverBare -and $null -ne $BareRunner) { $BareRunner } else { $Runner }
        $helpSwitch = Get-GenerationValue $probe 'helpSwitch'
        $logcatPattern = Get-GenerationValue $probe 'logcatHelpPattern'
        $retries = if (!$DiscoverBare -and $helpSwitch) { $HelpReadinessRetries } else { 0 }
        while ($true) {
            $capture = if ($logcatPattern) {
                Invoke-GenerationLogcatHelpProbe -SerialNumber $SerialNumber -Arguments @($probe.arguments) -TimeoutSec $TimeoutSec -Runner $Runner -Pattern $logcatPattern -Tag (Get-GenerationValue $probe 'logcatHelpTag')
            } elseif ($SplitShellStreams -and !($DiscoverBare -and $null -ne $BareRunner)) {
                & $activeRunner -SerialNumber $SerialNumber -Arguments @($probe.arguments) -TimeoutSec $TimeoutSec -CaptureOptions @{ SplitShellStreams = $true }
            } else {
                & $activeRunner -SerialNumber $SerialNumber -Arguments @($probe.arguments) -TimeoutSec $TimeoutSec
            }
            $assessment = Get-AdbGenerationAssessment -Capture $capture -CommandKey $CommandKey -ApiMajor $ApiMajor -HelpPatterns $HelpPatterns -RequiredHelpPattern $RequiredHelpPattern
            $permissionExit = Get-GenerationValue $probe 'silentPermissionFailureExitCode'
            if ($null -ne $permissionExit -and $capture.exitCode -eq $permissionExit -and
                !$capture.timedOut -and !$capture.incomplete -and (Get-GenerationValue $capture 'stopReason' 'COMPLETED') -ceq 'COMPLETED' -and
                [string]::IsNullOrWhiteSpace($capture.output) -and [string]::IsNullOrWhiteSpace($capture.localError)) {
                $assessment.status = 'EXECUTION_FAILED'
                $assessment.diagnostics = @([pscustomobject]@{ kind='PERMISSION_DENIED'; line=0;
                    text='The configured service returned its verified silent permission failure.'; removed=$false })
            }
            $attempt = [pscustomobject]@{ arguments = @($probe.arguments); helpSwitch = $helpSwitch; capture = $capture; assessment = $assessment }
            if ($assessment.status -in 'VALID','VALID_WITH_DIAGNOSTICS') {
                $channel = Get-GenerationValue $capture 'capturedHelpChannel'
                if (!$channel -and (Get-GenerationValue $capture 'splitShellStreams' $false)) {
                    if ([string]::IsNullOrWhiteSpace($capture.output)) { $channel = 'STDERR' }
                    elseif ([string]::IsNullOrWhiteSpace($capture.localError)) { $channel = 'STDOUT' }
                    elseif ((ConvertTo-GenerationLineEndings $capture.output).Trim() -ceq $assessment.normalizedText.Trim()) { $channel = 'STDOUT' }
                }
                if ($channel) { $attempt | Add-Member -NotePropertyName helpChannel -NotePropertyValue $channel }
            }
            $attempts.Add($attempt)
            $rank = switch ($assessment.status) { VALID { 100 } VALID_WITH_DIAGNOSTICS { if ($assessment.switchAccepted -eq $false -or @($assessment.diagnostics | Where-Object { $_.kind -in @('ARGUMENT_REQUIRED','ARGUMENT_ERROR') }).Count -gt 0) { 80 } else { 90 } }
                VALID_NO_HELP { 40 } MISSING_IMPLEMENTATION { 30 } NOT_FOUND { 30 } EXECUTION_FAILED { 10 } default { if ($assessment.hasHelp) { 20 } else { 0 } } }
            if ($rank -gt $bestRank) { $best = $attempt; $bestRank = $rank }
            if ($retries -le 0 -or $capture.exitCode -ne 0 -or $capture.timedOut -or $capture.incomplete -or
                (Get-GenerationValue $capture 'stopReason' 'COMPLETED') -ne 'COMPLETED' -or $capture.localError -or
                $assessment.status -ne 'UNRESOLVED' -or $assessment.diagnostics.Count -gt 0 -or
                ($capture.output -and !$RequiredHelpPattern)) { break }
            $retries--
            Start-Sleep -Seconds 3
        }
        if ($rank -ge 90 -or $assessment.status -in @('NOT_FOUND', 'MISSING_IMPLEMENTATION')) { break }
    }
    [pscustomobject]@{ command = $CommandKey; serialNumber = $SerialNumber; status = $(if ($null -ne $best) { $best.assessment.status } else { 'SKIPPED' });
        hasHelp = $(if ($null -ne $best -and ($best.assessment.hasHelp -or $best.assessment.status -in @('VALID_NO_HELP', 'NOT_FOUND', 'MISSING_IMPLEMENTATION'))) { $best.assessment.hasHelp } else { $null });
        helpSwitch = $(if ($null -ne $best -and $best.assessment.hasHelp) { $best.helpSwitch } else { $null });
        switchAccepted = $(if ($null -ne $best) { $best.assessment.switchAccepted } else { $null });
        selectedAttempt = $(if ($null -ne $best) { $attempts.IndexOf($best) } else { $null });
        attempts = @($attempts.ToArray()); candidates = @(); discovery = $null;
        bareDiscovery = [pscustomobject]@{ enabled = [bool]$DiscoverBare; exclusionReason = $BareExclusionReason; cacheHits = @($attempts | Where-Object { [bool](Get-GenerationValue $_.capture 'cacheHit' $false) }).Count };
        normalizedText = $(if ($null -ne $best -and $best.assessment.status -in @('VALID', 'VALID_WITH_DIAGNOSTICS')) { $best.assessment.normalizedText } else { '' }) }
}

function New-AdbGenerationCaptureDirectory {
    param([string]$RawRoot, [string]$PathName, [datetime]$GeneratedAt)

    $name = $PathName -creplace '^shell ', ''
    if ($name -match '^(?:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\.|$)' -or $name.EndsWith('.')) {
        $name = "command $name"
        if ($name.EndsWith('.')) { $name = $name.TrimEnd('.') + ('~2E~' * ($name.Length - $name.TrimEnd('.').Length)) }
    }
    $parent = "captures/$name"
    [void][IO.Directory]::CreateDirectory((Join-Path $RawRoot $parent))
    $stamp = $GeneratedAt.ToString("yyyy-MM-dd'T'HH-mm-ss.fffffff'Z'", [Globalization.CultureInfo]::InvariantCulture)
    for ($run = 1; ; $run++) {
        $leaf = if ($run -eq 1) { $stamp } else { "$stamp-$run" }
        $relative = "$parent/$leaf"
        $absolute = Join-Path $RawRoot $relative
        try {
            New-Item -Path $absolute -ItemType Directory -ErrorAction Stop | Out-Null
            return $relative
        } catch {
            if (!$_.FullyQualifiedErrorId.StartsWith('DirectoryExist,')) { throw }
        }
    }
}

function Save-AdbGenerationResult {
    [CmdletBinding()]
    param([string]$Root, [string]$ApiLevel, [string]$AvdName, [string]$BuildFingerprint,
          [string]$RulesHash, [Parameter(Mandatory)]$Result)
    if ($ApiLevel -notmatch '^\d+(?:\.\d+)?$') { throw 'Invalid API directory.' }
    $pathName = ConvertTo-AdbHelpPathName $Result.command
    $rawRoot = Join-Path $Root ".raw-adb-help/$ApiLevel"
    $generatedAt = [DateTime]::UtcNow
    $captureFolder = New-AdbGenerationCaptureDirectory -RawRoot $rawRoot -PathName $pathName -GeneratedAt $generatedAt
    $captureRefs = @()
    for ($i = 0; $i -lt $Result.attempts.Count; $i++) {
        $relative = "$captureFolder/attempt-$i.json"
        Write-AdbGenerationJson -Path (Join-Path $rawRoot $relative) -Value $Result.attempts[$i]
        $captureRefs += [pscustomobject]@{ path = $relative; hash = Get-AdbGenerationHash ([IO.File]::ReadAllText((Join-Path $rawRoot $relative))) }
    }
    $commandParts = $pathName -split ' '
    $relativeDoc = "$($commandParts[0])/$($commandParts[1])/$($pathName.Substring($commandParts[0].Length + 1)).txt"
    $hasDocumentedHelp = $Result.status -in @('VALID', 'VALID_WITH_DIAGNOSTICS')
    $writeDocument = $hasDocumentedHelp -or $Result.status -in @('VALID_NO_HELP', 'MISSING_IMPLEMENTATION', 'NOT_FOUND', 'LISTED_NOT_FOUND', 'REGISTERED_NO_OUTPUT')
    $documentText = if ($hasDocumentedHelp) { $Result.normalizedText } else { '' }
    if ($writeDocument) { Write-AdbGenerationText -Path (Join-Path $rawRoot $relativeDoc) -Text $documentText }
    elseif (Test-Path -LiteralPath (Join-Path $rawRoot $relativeDoc)) { Remove-Item -LiteralPath (Join-Path $rawRoot $relativeDoc) }
    $metaPath = Join-Path $Root "metadata/api-$ApiLevel.json"
    $metadata = if (Test-Path -LiteralPath $metaPath) { Read-AdbApiMetadata $metaPath }
        else { [pscustomobject]@{ apiLevel = $ApiLevel; commands = [pscustomobject]@{} } }
    $previous = Get-GenerationValue $metadata.commands $Result.command
    $generatorHash = Get-GenerationImplementationHash
    foreach ($candidate in $Result.candidates) {
        $candidate.id = Get-AdbGenerationHash "$ApiLevel|$AvdName|$BuildFingerprint|$($candidate.parent)|$($candidate.source)|$($candidate.name)|$($candidate.kind)|$($candidate.evidence)"
        $candidate | Add-Member -NotePropertyName observedInCurrentCapture -NotePropertyValue $true -Force
        $candidate | Add-Member -NotePropertyName avdName -NotePropertyValue $AvdName -Force
        $candidate | Add-Member -NotePropertyName buildFingerprint -NotePropertyValue $BuildFingerprint -Force
        for ($i = 0; $i -lt $Result.attempts.Count; $i++) {
            $isListAttempt = $null -eq $Result.attempts[$i].helpSwitch
            if (($candidate.source -eq 'LIST') -eq $isListAttempt -and ($Result.attempts[$i].arguments -join "`0") -ceq ($candidate.sourceArguments -join "`0")) {
                $candidate | Add-Member -NotePropertyName capturePath -NotePropertyValue $captureRefs[$i].path -Force
                break
            }
        }
        $old = @(Get-GenerationValue $previous 'candidates' @()) | Where-Object { $_.id -eq $candidate.id }
        if ($null -ne $old) {
            $candidate.reviewStatus = Get-GenerationValue @($old)[0] 'reviewStatus' 'PENDING'
            foreach ($field in @('reviewNotes', 'reviewedAt')) {
                $value = Get-GenerationValue @($old)[0] $field
                if ($null -ne $value) { $candidate | Add-Member -NotePropertyName $field -NotePropertyValue $value -Force }
            }
        }
        if ($null -ne $candidate.name -and $candidate.helpStatus -eq 'UNVERIFIED') {
            $knownChild = Get-GenerationValue $metadata.commands ($candidate.parent + ' ' + $candidate.name)
            if ($null -ne $knownChild -and (Get-GenerationValue $knownChild 'buildFingerprint') -eq $BuildFingerprint -and
                (Get-GenerationValue $knownChild 'rulesHash') -eq $RulesHash -and (Get-GenerationValue $knownChild 'generatorHash') -eq $generatorHash) {
                $candidate.helpStatus = $knownChild.status
            }
        }
        if ($candidate.helpStatus -in @('VALID_NO_HELP', 'MISSING_IMPLEMENTATION', 'NOT_FOUND', 'LISTED_NOT_FOUND', 'REGISTERED_NO_OUTPUT')) {
            $candidate.helpEligible = $false
            $candidate | Add-Member -NotePropertyName exclusionReason -NotePropertyValue 'The recorded child query did not provide independent help.' -Force
        }
    }
    $allCandidates = @($Result.candidates)
    foreach ($oldCandidate in @(Get-GenerationValue $previous 'candidates' @())) {
        if ($oldCandidate.id -notin @($Result.candidates | ForEach-Object { $_.id })) {
            $oldCandidate | Add-Member -NotePropertyName observedInCurrentCapture -NotePropertyValue $false -Force
            if ($null -eq (Get-GenerationValue $oldCandidate 'helpEvidence')) {
                $oldCandidate | Add-Member -NotePropertyName helpEligible -NotePropertyValue $false -Force
                $oldCandidate | Add-Member -NotePropertyName exclusionReason -NotePropertyValue 'Superseded broad discovery without evidence of an independent help mechanism.' -Force
                if ($oldCandidate.reviewStatus -eq 'PENDING') { $oldCandidate.reviewStatus = 'REJECTED' }
            }
            $allCandidates += $oldCandidate
        }
    }
    $entry = [pscustomobject]@{ status = $Result.status; hasHelp = $hasDocumentedHelp; helpSwitch = $Result.helpSwitch;
        switchAccepted = $Result.switchAccepted; selectedAttempt = $Result.selectedAttempt;
        avdName = $AvdName; serialNumber = $Result.serialNumber; buildFingerprint = $BuildFingerprint; rulesHash = $RulesHash; generatorHash = $generatorHash;
        generatedAt = $generatedAt.ToString('o'); captures = $captureRefs;
        document = $(if ($writeDocument) { $relativeDoc } else { $null });
        documentHash = $(if ($writeDocument) { Get-AdbGenerationHash $documentText } else { $null });
        discovery = Get-GenerationValue $Result 'discovery'; bareDiscovery = Get-GenerationValue $Result 'bareDiscovery';
        noHelpEvidence = Get-GenerationValue $Result 'noHelpEvidence'; noOutputEvidence = Get-GenerationValue $Result 'noOutputEvidence'; candidates = $allCandidates }
    $listing = Get-GenerationValue $Result 'listingEvidence'
    if ($null -ne $listing) { $entry | Add-Member -NotePropertyName listingEvidence -NotePropertyValue $listing }
    if ($hasDocumentedHelp) {
        $channel = Get-GenerationValue $Result.attempts[$Result.selectedAttempt] 'helpChannel'
        if ($channel) { $entry | Add-Member -NotePropertyName helpChannel -NotePropertyValue $channel }
    }
    $rootAttempt = Get-GenerationValue $Result 'rootAttempt'
    $rootHelp = $null
    if ($rootAttempt) {
        $rootCapturePath = "$captureFolder/root-help.json"
        $rootCaptureFile = Join-Path $rawRoot $rootCapturePath
        Write-AdbGenerationJson -Path $rootCaptureFile -Value $rootAttempt
        $rootDocument = "privileged/$captureFolder/help.txt"
        $rootText = $rootAttempt.assessment.normalizedText
        Write-AdbGenerationText -Path (Join-Path $rawRoot $rootDocument) -Text $rootText
        $rootHelp = [pscustomobject]@{
            uid = 0; helpSwitch = $rootAttempt.helpSwitch; document = $rootDocument; documentHash = Get-AdbGenerationHash $rootText
            capture = [pscustomobject]@{ path = $rootCapturePath; hash = Get-AdbGenerationHash ([IO.File]::ReadAllText($rootCaptureFile)) }
            deniedCapture = $captureRefs[$Result.rootDeniedAttempt]
        }
        $channel = Get-GenerationValue $rootAttempt 'helpChannel'
        if ($channel) { $rootHelp | Add-Member -NotePropertyName helpChannel -NotePropertyValue $channel }
    } elseif ($Result.status -eq 'EXECUTION_FAILED' -and
        (Get-GenerationValue $previous 'avdName') -ceq $AvdName -and (Get-GenerationValue $previous 'buildFingerprint') -ceq $BuildFingerprint -and
        (Get-GenerationValue $previous 'rulesHash') -ceq $RulesHash -and (Get-GenerationValue $previous 'generatorHash') -ceq $generatorHash) {
        if (Test-GenerationRootCache -Directory $rawRoot -Entry $previous -CommandKey $Result.command) {
            $rootHelp = Get-GenerationValue $previous 'rootHelp'
        }
    }
    if ($rootHelp) {
        $entry | Add-Member -NotePropertyName requiresRoot -NotePropertyValue $true
        $entry | Add-Member -NotePropertyName rootHelp -NotePropertyValue $rootHelp
    }
    $metadata | Add-Member -NotePropertyName schemaVersion -NotePropertyValue 2 -Force
    $metadata.commands | Add-Member -NotePropertyName $Result.command -NotePropertyValue $entry -Force
    Write-AdbApiMetadata -Path $metaPath -Value $metadata
    return $entry
}

function Update-AdbGenerationReviewIndex {
    param([string]$Root)
    $pending = @()
    foreach ($file in @(Get-ChildItem -LiteralPath (Join-Path $Root 'metadata') -Filter 'api-*.json' -File)) {
        $metadata = Read-AdbApiMetadata $file.FullName
        foreach ($property in $metadata.commands.PSObject.Properties) {
            foreach ($candidate in @(Get-GenerationValue $property.Value 'candidates' @())) {
                if ($candidate.reviewStatus -eq 'PENDING' -and [bool](Get-GenerationValue $candidate 'helpEligible' $false)) {
                    $pending += [pscustomobject]@{ metadataFile = $file.Name; command = $property.Name; candidateId = $candidate.id;
                        apiLevel = $metadata.apiLevel; name = $candidate.name; kind = $candidate.kind;
                        source = $candidate.source; evidence = $candidate.evidence;
                        helpEvidence = $candidate.helpEvidence; helpStatus = $candidate.helpStatus }
                }
            }
        }
    }
    Write-AdbGenerationJson -Path (Join-Path $Root 'metadata/subcommand-review.json') -Value ([pscustomobject]@{ schemaVersion = 1; pending = @($pending) })
}

function Get-AdbGenerationAvd {
    [CmdletBinding()]
    param([string]$AvdDirectory, [string]$SdkRoot)
    if ([string]::IsNullOrWhiteSpace($AvdDirectory)) {
        $AvdDirectory = if ($env:ANDROID_AVD_HOME) { $env:ANDROID_AVD_HOME }
            elseif ($env:ANDROID_USER_HOME) { Join-Path $env:ANDROID_USER_HOME 'avd' }
            else { Join-Path $env:USERPROFILE '.android/avd' }
    }
    if ([string]::IsNullOrWhiteSpace($SdkRoot)) {
        $SdkRoot = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT }
            else { Join-Path $env:LOCALAPPDATA 'Android/Sdk' }
    }
    foreach ($file in @(Get-ChildItem -LiteralPath $AvdDirectory -Filter '*.ini' -File -ErrorAction SilentlyContinue)) {
        $properties = @{}
        foreach ($line in @(Get-Content -LiteralPath $file.FullName)) {
            if ($line -match '^([^=]+)=(.*)$') { $properties[$Matches[1]] = $Matches[2] }
        }
        $api = $null
        if ($properties['target'] -match '^android-(\d+(?:\.\d+)?)$') { $api = $Matches[1] }
        $imagePath = $null
        $configPath = if ($properties['path']) { Join-Path $properties['path'] 'config.ini' } else { $null }
        if ($configPath -and (Test-Path -LiteralPath $configPath)) {
            $config = Get-Content -LiteralPath $configPath
            $imageLine = @($config | Where-Object { $_ -match '^image\.sysdir\.1=' })
            if ($imageLine.Count -gt 0) {
                $imagePath = $imageLine[0].Substring('image.sysdir.1='.Length)
                if (-not [IO.Path]::IsPathRooted($imagePath)) { $imagePath = Join-Path $SdkRoot $imagePath }
                $sourceProperties = Join-Path $imagePath 'source.properties'
                if (Test-Path -LiteralPath $sourceProperties) {
                    $source = @{}
                    foreach ($line in @(Get-Content -LiteralPath $sourceProperties)) {
                        if ($line -match '^([^=]+)=(.*)$') { $source[$Matches[1]] = $Matches[2].Trim() }
                    }
                    if ($source['AndroidVersion.ApiLevel']) {
                        $api = $source['AndroidVersion.ApiLevel']
                        if ($source['AndroidVersion.ApiMinorLevel']) { $api += '.' + $source['AndroidVersion.ApiMinorLevel'] }
                    }
                }
            }
        }
        [pscustomobject]@{ avdName = $file.BaseName; apiLevel = $api; configPath = $configPath; imagePath = $imagePath }
    }
}

function Test-GenerationRootCache {
    param([string]$Directory, $Entry, [string]$CommandKey)
    $root = Get-GenerationValue $Entry 'rootHelp'
    if ((Get-GenerationValue $Entry 'requiresRoot') -ne $true -or
        (Get-GenerationValue $Entry 'status') -cne 'EXECUTION_FAILED' -or
        (Get-GenerationValue $root 'uid') -ne 0) { return $false }
    $deniedRef = Get-GenerationValue $root 'deniedCapture'

    $prefix = [IO.Path]::GetFullPath($Directory) + [IO.Path]::DirectorySeparatorChar
    $files = @($deniedRef, (Get-GenerationValue $root 'capture'), [pscustomobject]@{
        path = Get-GenerationValue $root 'document'; hash = Get-GenerationValue $root 'documentHash'
    })
    try {
        $content = @(foreach ($reference in $files) {
            $relative = Get-GenerationValue $reference 'path'
            $hash = Get-GenerationValue $reference 'hash'
            if (!$relative -or [IO.Path]::IsPathRooted($relative) -or $hash -cnotmatch '^[a-f0-9]{64}$') { return $false }
            $path = [IO.Path]::GetFullPath((Join-Path $Directory $relative))
            if (!$path.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { return $false }
            $text = [IO.File]::ReadAllText($path)
            if ((Get-AdbGenerationHash $text) -cne $hash) { return $false }
            $text
        })
        $denied = $content[0] | ConvertFrom-Json -ErrorAction Stop
        $privileged = $content[1] | ConvertFrom-Json -ErrorAction Stop
        $query = $denied.arguments -join ' '
        return ($query -ceq $CommandKey -or $query.StartsWith($CommandKey + ' ', [StringComparison]::Ordinal)) -and
            ($denied.arguments -join [char]0) -ceq ($privileged.arguments -join [char]0) -and
            'PERMISSION_DENIED' -cin $denied.assessment.diagnostics.kind -and
            !$denied.capture.timedOut -and !$denied.capture.incomplete -and
            !$privileged.capture.timedOut -and !$privileged.capture.incomplete -and
            $privileged.assessment.status -cin 'VALID','VALID_WITH_DIAGNOSTICS' -and
            $privileged.helpSwitch -ceq (Get-GenerationValue $root 'helpSwitch') -and
            $content[2].Length -gt 0 -and $privileged.assessment.normalizedText -ceq $content[2]
    } catch { return $false }
}

function Test-AdbGenerationCache {
    param([string]$Root, [string]$ApiLevel, [string]$CommandKey, [string]$AvdName, [string]$BuildFingerprint, [string]$RulesHash,
          [switch]$ExplicitHelpOnly, [switch]$RetryListedAsRoot)
    $path = Join-Path $Root "metadata/api-$ApiLevel.json"
    if (-not (Test-Path -LiteralPath $path)) { return $false }
    $metadata = Read-AdbApiMetadata $path
    $entry = Get-GenerationValue $metadata.commands $CommandKey
    if ($null -eq $entry -or (Get-GenerationValue $entry 'rulesHash') -ne $RulesHash -or
        (Get-GenerationValue $entry 'generatorHash') -ne (Get-GenerationImplementationHash) -or
        (Get-GenerationValue $entry 'buildFingerprint') -ne $BuildFingerprint -or (Get-GenerationValue $entry 'avdName') -ne $AvdName) { return $false }
    $status = Get-GenerationValue $entry 'status'
    if ($ExplicitHelpOnly -and (Get-GenerationValue (Get-GenerationValue $entry 'bareDiscovery') 'enabled' $true)) { return $false }
    if ($RetryListedAsRoot -and $status -eq 'LISTED_NOT_FOUND') { return $false }
    if ($status -eq 'LISTED_NOT_FOUND' -and -not (Test-GenerationListingReference -Root $Root -ApiLevel $ApiLevel -CommandKey $CommandKey -BuildFingerprint $BuildFingerprint -Reference (Get-GenerationValue $entry 'listingEvidence'))) { return $false }
    if ($status -eq 'REGISTERED_NO_OUTPUT' -and $null -eq (Get-GenerationServiceRegistration -Root $Root -ApiLevel $ApiLevel -CommandKey $CommandKey -Reference (Get-GenerationValue $entry 'noOutputEvidence'))) { return $false }
    $rawRoot = Join-Path $Root ".raw-adb-help/$ApiLevel"
    $hasRoot = (Get-GenerationValue $entry 'requiresRoot') -eq $true -or $null -ne (Get-GenerationValue $entry 'rootHelp')
    if ($hasRoot) {
        if (-not (Test-GenerationRootCache -Directory $rawRoot -Entry $entry -CommandKey $CommandKey)) { return $false }
    } elseif ($status -notin @('VALID', 'VALID_WITH_DIAGNOSTICS', 'VALID_NO_HELP', 'NOT_FOUND', 'LISTED_NOT_FOUND', 'MISSING_IMPLEMENTATION', 'REGISTERED_NO_OUTPUT')) { return $false }
    foreach ($reference in @(Get-GenerationValue $entry 'captures' @())) {
        $filePath = Join-Path $rawRoot $reference.path
        if (-not (Test-Path -LiteralPath $filePath) -or (Get-AdbGenerationHash ([IO.File]::ReadAllText($filePath))) -ne $reference.hash) { return $false }
    }
    $document = Get-GenerationValue $entry 'document'
    if ($null -ne $document) {
        $filePath = Join-Path $rawRoot $document
        if (-not (Test-Path -LiteralPath $filePath) -or (Get-AdbGenerationHash ([IO.File]::ReadAllText($filePath))) -ne $entry.documentHash) { return $false }
    }
    return @(Get-GenerationValue $entry 'captures' @()).Count -gt 0
}

function Get-AdbGenerationSummary {
    [CmdletBinding()]
    param([object[]]$Cases)
    $rows = @(foreach ($group in @($Cases | Group-Object apiLevel)) {
        $items = @($group.Group)
        $help = @($items | Where-Object { $_.documentBytes -gt 0 }).Count
        [pscustomobject]@{ apiLevel = $group.Name; selected = $items.Count; helpDocuments = $help;
            helpRate = [Math]::Round(100.0 * $help / $items.Count, 2);
            confirmedNoHelp = @($items | Where-Object status -eq 'VALID_NO_HELP').Count;
            registeredNoOutput = @($items | Where-Object status -eq 'REGISTERED_NO_OUTPUT').Count;
            unavailable = @($items | Where-Object { $_.status -in @('NOT_FOUND','LISTED_NOT_FOUND','MISSING_IMPLEMENTATION') }).Count;
            listedNotFound = @($items | Where-Object status -eq 'LISTED_NOT_FOUND').Count;
            unresolved = @($items | Where-Object { $_.status -in @('UNRESOLVED','SKIPPED') }).Count;
            failed = @($items | Where-Object status -eq 'EXECUTION_FAILED').Count;
            emptyDocuments = @($items | Where-Object { $null -ne $_.document -and $_.documentBytes -eq 0 }).Count;
            cachedCases = @($items | Where-Object source -eq 'CACHE').Count;
            probeCacheHits = [int](($items | Measure-Object probeCacheHits -Sum).Sum);
            probesExecuted = [int](($items | Measure-Object probesExecuted -Sum).Sum);
            knownHelpBefore = @($items | Where-Object knownHelpBefore -eq $true).Count;
            retainedKnownHelp = @($items | Where-Object { $_.knownHelpBefore -and $_.documentBytes -gt 0 }).Count;
            newHelpDocuments = @($items | Where-Object { -not $_.knownHelpBefore -and $_.documentBytes -gt 0 }).Count }
    })
    [pscustomobject]@{ schemaVersion = 1; generatedAt = [DateTime]::UtcNow.ToString('o');
        denominator = 'Selected command/API cases, including unavailable commands. It does not assume all commands provide help.';
        expectedHelpDefinition = 'Known nonempty help before this execution; additional help availability is unknown until observed.';
        byApi = $rows; cases = @($Cases) }
}

function Get-AdbGenerationTypedInventoryArguments {
    param([ValidateSet('/system/bin','/system/xbin')][string]$Directory)
    $query = @'
if [ ! -d DIRECTORY ]; then echo ABSENT; exit 0; fi
if [ ! -r DIRECTORY ] || [ ! -x DIRECTORY ]; then echo UNREADABLE; exit 0; fi
echo PRESENT
for entry in DIRECTORY/* DIRECTORY/.[!.]* DIRECTORY/..?*; do
  case "$entry" in 'DIRECTORY/*'|'DIRECTORY/.[!.]*'|'DIRECTORY/..?*') continue ;; esac
  name=${entry##*/}
  if [ -d "$entry" ]; then echo "D:$name"; else echo "N:$name"; fi
done
'@
    @('shell', 'sh', '-c', $query.Replace('DIRECTORY', $Directory).Replace("`r", ''))
}

function Test-GenerationListingSnapshot {
    param($Snapshot,[string]$ApiLevel,[string]$CommandKey,[string]$BuildFingerprint)
    if ($CommandKey -cnotmatch '^shell ([a-zA-Z0-9_][a-zA-Z0-9_.-]*)$') { return $false }
    $name = $Matches[1]
    if ((Get-GenerationValue $Snapshot 'apiLevel') -cne $ApiLevel -or (Get-GenerationValue $Snapshot 'buildFingerprint') -cne $BuildFingerprint -or
        (Get-GenerationValue $Snapshot 'directory') -notin @('/system/bin','/system/xbin')) { return $false }
    $capture = Get-GenerationValue $Snapshot 'capture'
    if ($null -eq $capture -or $capture.timedOut -or $capture.incomplete -or -not [string]::IsNullOrWhiteSpace($capture.localError) -or
        (Get-GenerationValue $capture 'stopReason' 'COMPLETED') -ne 'COMPLETED') { return $false }
    $invocation = (Get-GenerationValue $capture 'arguments' @()) -join "`0"
    if ($invocation -ceq ((Get-AdbGenerationTypedInventoryArguments $Snapshot.directory) -join "`0")) {
        $lines = @((ConvertTo-GenerationLineEndings $capture.output) -split "`n" | Where-Object { $_ })
        return $capture.exitCode -eq 0 -and $lines.Count -gt 1 -and $lines[0] -ceq 'PRESENT' -and
            @($lines[1..($lines.Count - 1)] -cnotmatch '^(D|N):([a-zA-Z0-9_.+-]+|\[)$').Count -eq 0 -and "N:$name" -cin $lines
    }
    if ($invocation -cne (@('shell','ls',$Snapshot.directory) -join "`0")) { return $false }
    $inventory = Get-AdbGenerationBinaryInventory -Capture $capture
    return $inventory.usable -and $name -cin $inventory.names
}

function Test-GenerationListingReference {
    param([string]$Root,[string]$ApiLevel,[string]$CommandKey,[string]$BuildFingerprint,$Reference)
    if (-not $Root -or $ApiLevel -notmatch '^\d+(?:\.\d+)?$' -or -not (Get-GenerationValue $Reference 'capturePath')) { return $false }
    try {
        $rawRoot = [IO.Path]::GetFullPath((Join-Path $Root ".raw-adb-help/$ApiLevel")) + [IO.Path]::DirectorySeparatorChar
        $path = [IO.Path]::GetFullPath((Join-Path $rawRoot $Reference.capturePath))
        if (-not $path.StartsWith($rawRoot,[StringComparison]::OrdinalIgnoreCase) -or -not (Test-Path -LiteralPath $path)) { return $false }
        $text = [IO.File]::ReadAllText($path)
        if ((Get-AdbGenerationHash $text) -cne (Get-GenerationValue $Reference 'captureHash')) { return $false }
        $snapshot = $text | ConvertFrom-Json
        return (Get-GenerationValue $Reference 'directory') -ceq $snapshot.directory -and
            (Test-GenerationListingSnapshot -Snapshot $snapshot -ApiLevel $ApiLevel -CommandKey $CommandKey -BuildFingerprint $BuildFingerprint)
    } catch { return $false }
}

function Get-GenerationServiceRegistration {
    param([string]$Root, [string]$ApiLevel, [string]$CommandKey, $Reference)
    if (-not $Root -or $ApiLevel -notmatch '^\d+(?:\.\d+)?$' -or $CommandKey -cnotmatch "^shell (?<dispatcher>cmd|dumpsys) (?<name>$script:serviceNamePattern)$") { return $null }
    $dispatcher = $Matches.dispatcher
    $name = $Matches.name
    $parent = "shell $dispatcher"
    if ((Get-GenerationValue $Reference 'parentCommand') -cne $parent -or (Get-GenerationValue $Reference 'name') -cne $name) { return $null }
    $relative = Get-GenerationValue $Reference 'capturePath'
    if (-not $relative) { return $null }
    try {
        $rawRoot = [IO.Path]::GetFullPath((Join-Path $Root ".raw-adb-help/$ApiLevel")) + [IO.Path]::DirectorySeparatorChar
        $path = [IO.Path]::GetFullPath((Join-Path $rawRoot $relative))
        if (-not $path.StartsWith($rawRoot, [StringComparison]::OrdinalIgnoreCase) -or -not (Test-Path -LiteralPath $path)) { return $null }
        $text = [IO.File]::ReadAllText($path)
        if ((Get-AdbGenerationHash $text) -cne (Get-GenerationValue $Reference 'captureHash')) { return $null }
        $attempt = $text | ConvertFrom-Json
        if ($null -ne $attempt.helpSwitch -or -not (Test-GenerationDispatcherList $dispatcher $attempt.arguments $ApiLevel)) { return $null }
        $capture = $attempt.capture
        if ($capture.timedOut -or $capture.incomplete -or $capture.exitCode -ne 0 -or
            (Get-GenerationValue $capture 'stopReason' 'COMPLETED') -ne 'COMPLETED' -or -not [string]::IsNullOrWhiteSpace($capture.localError)) { return $null }
        $assessment = Get-AdbGenerationAssessment -Capture $capture -CommandKey $parent -ApiMajor ([int]($ApiLevel -split '\.')[0])
        if ($assessment.diagnostics.Count -gt 0) { return $null }
        $found = @(Find-AdbGenerationSubcommands -Text $capture.output -Parent $parent -ApiLevel $ApiLevel -Source LIST -Extractor $dispatcher -SourceArguments $attempt.arguments -HasChildHelpMechanism -InventoryOnly |
            Where-Object { $_.kind -eq 'CANDIDATE' -and $_.name -ceq $name })
        if ($found.Count -ne 1) { return $null }
        return [pscustomobject]@{ parentCommand = $parent; name = $name; capturePath = $relative; captureHash = $Reference.captureHash;
            sourceArguments = @($attempt.arguments); sourceHash = $found[0].sourceHash; line = $found[0].line; evidence = $found[0].evidence }
    } catch { return $null }
}

function Test-GenerationRuntimeResponse {
    param($Attempt, [string]$Format)
    $capture = $Attempt.capture
    $flag = $Attempt.helpSwitch
    $reason = Get-GenerationValue $capture 'stopReason' 'COMPLETED'
    $table = $Format -in @('OPEN_FILES','SOCKETS')
    $sample = $table -and -not $flag -and $capture.incomplete -and $reason -in @('SAMPLE_UNKNOWN','SAMPLE_DATA')
    if ($capture.timedOut -or $Attempt.assessment.hasHelp -or $Attempt.assessment.diagnostics.Count -or
        -not [string]::IsNullOrWhiteSpace($capture.localError) -or
        (-not $sample -and ($capture.incomplete -or $reason -ne 'COMPLETED'))) { return $false }
    $text = ConvertTo-GenerationLineEndings $capture.output
    if ($Format -eq 'PATH_OPERAND' -and -not $flag) {
        return $text.TrimEnd([char]10) -ceq '/system/bin/sh: realpath: syntax error'
    }
    if (-not $sample -and $capture.exitCode -ne 0) { return $false }
    if ($sample) {
        # Drop the last, potentially partial row. Require at least one complete record.
        $end = $text.LastIndexOf([char]10)
        if ($end -lt 0) { return $false }
        $text = $text.Substring(0, $end)
    }
    $body = $text.TrimEnd([char]10)
    switch ($Format) {
        SELINUX { return $body -cmatch '^(Disabled|Permissive|Enforcing)$' }
        UPTIME { return $body -cmatch '^up time: \d+:\d{2}:\d{2}, idle time: \d+:\d{2}:\d{2}, sleep time: \d+:\d{2}:\d{2}$' }
        COUNTERS { return $body -cmatch '^\d+(?:[ \t]+\d+){3}$' }
        ECHO_OPERAND { if ($flag) { return $body -ceq $flag }; return $text -ceq "`n" }
        PATH_OPERAND { return $body -ceq "//$flag" }
        ENVIRONMENT {
            if ($flag) { return $text.Length -eq 0 }
            $rows = @($body -split "`n")
            return $rows.Count -ge 2 -and @($rows -cnotmatch '^[A-Za-z_][A-Za-z_0-9]*=').Count -eq 0
        }
        OPEN_FILES { $header = 'COMMAND PID USER FD TYPE DEVICE SIZE/OFF NODE NAME'; $row = '^\s*\S+\s+\d+\s+\S+\s+\S+\s+\S+' }
        SOCKETS { $header = 'Proto Recv-Q Send-Q Local Address Foreign Address State'; $row = '^\s*(?:tcp6?|udp6?)\s+\d+\s+\d+\s+\S+:\S+\s+\S+:\S+' }
        default { return $false }
    }
    $rows = @($body -split "`n")
    return $rows.Count -ge 2 -and ($rows[0].Trim() -replace '[ \t]+',' ') -ceq $header -and
        @($rows[1..($rows.Count - 1)] -cnotmatch $row).Count -eq 0
}

function Invoke-AdbGenerationEntry {
    [CmdletBinding()]
    param([string]$SerialNumber, [string]$ApiLevel, [Parameter(Mandatory)]$Rule,
          [int]$TimeoutSec = 10, [scriptblock]$Runner, $DiscoveryOptions,
          [string]$Root, [string]$BuildFingerprint, [string]$RulesHash, [switch]$RefreshDiscovery, $RegistrationEvidence, [object[]]$BinaryInventories = @(),
          [switch]$ExplicitHelpOnly, [switch]$Replay)
    if ($Replay -and $null -eq $Runner) { throw 'Replay requires an offline capture runner.' }
    if ($null -eq $Runner) { $Runner = { param($SerialNumber, $Arguments, $TimeoutSec, $CaptureOptions = @{}) Invoke-AdbGenerationProbe @PSBoundParameters } }
    $major = [int]($ApiLevel -split '\.')[0]
    $splitShellStreams = $major -ge 24 -and (Get-GenerationValue $Rule 'trackHelpChannel' $false)
    $hasChildHelp = @(Get-GenerationValue $Rule 'childHelpTemplate' @()).Count -gt 0
    $discover = [bool](Get-GenerationValue $DiscoveryOptions 'enabled' $false) -and -not $ExplicitHelpOnly
    $leafCommand = 'shell ' + @($Rule.key -split ' ')[-1]
    $exclusion = @(Get-GenerationValue $DiscoveryOptions 'exclusions' @()) | Where-Object { $_.command -eq $Rule.key -or $_.command -eq $leafCommand } | Select-Object -First 1
    $bareParameters = @{ Root = $(if (!$Replay) { $Root }); ApiLevel = $ApiLevel; BuildFingerprint = $BuildFingerprint; RulesHash = $RulesHash; CommandKey = $Rule.key;
        HelpPatterns = @(Get-GenerationValue $Rule 'helpPatterns' @()); SampleCharacters = [int](Get-GenerationValue $DiscoveryOptions 'sampleCharacters' 1000);
        MaxOutputBytes = [int](Get-GenerationValue $DiscoveryOptions 'maxOutputBytes' 1048576); Refresh = [bool]$RefreshDiscovery; SplitShellStreams = $splitShellStreams }
    $originalRunner = $Runner
    $bareRunner = {
        param($SerialNumber,$Arguments,$TimeoutSec)
        $queryParameters = $bareParameters.Clone()
        if (($Arguments -join "`0") -cne (($Rule.key -split ' ') -join "`0")) { $queryParameters.SampleCharacters = 0 }
        Invoke-AdbGenerationDiscoveryProbe -SerialNumber $SerialNumber -Arguments $Arguments -TimeoutSec $TimeoutSec -Runner $originalRunner @queryParameters
    }
    $serviceOutput = Get-GenerationValue $Rule 'serviceOutputRule'
    $fallbackHelp = Get-GenerationValue $serviceOutput 'fallbackHelpPattern'
    $helpPatterns = @(Get-GenerationValue $Rule 'helpPatterns' @())
    $serviceHelp = Get-GenerationValue $serviceOutput 'helpPattern'
    if ($serviceHelp) { $helpPatterns += $serviceHelp }
    if ($fallbackHelp) { $helpPatterns += $fallbackHelp }
    $retries = if ($Replay) { 0 } else { Get-GenerationValue $Rule 'helpReadinessRetries' 0 }
    $result = Invoke-AdbGenerationCommand -SerialNumber $SerialNumber -CommandKey $Rule.key -Probes @($Rule.helpProbes) -ApiMajor $major -TimeoutSec $TimeoutSec -Runner $Runner -HelpPatterns $helpPatterns -DiscoverBare:$discover -BareRunner $bareRunner -BareExclusionReason (Get-GenerationValue $exclusion 'reason' '') -HelpReadinessRetries $retries -RequiredHelpPattern (Get-GenerationValue $Rule 'requiredHelpPattern' '') -SplitShellStreams:$splitShellStreams
    if ($fallbackHelp -and $result.hasHelp -and
        $fallbackHelp -cin $result.attempts[$result.selectedAttempt].assessment.matchedHelpPatterns) {
        $result.attempts[$result.selectedAttempt].assessment.switchAccepted = $false
        $result.switchAccepted = $false
    }
    $statePattern = Get-GenerationValue $serviceOutput 'statePattern'
    if ($statePattern -and -not $result.hasHelp -and $result.status -in @('UNRESOLVED','VALID_NO_HELP')) {
        $unsupportedHelp = Get-GenerationValue $serviceOutput 'unsupportedHelpPattern'
        $expected = if ($unsupportedHelp) {
            [ordered]@{'-h'=$unsupportedHelp; '--help'=$unsupportedHelp; ''=$statePattern}
        } else {
            [ordered]@{'-h'=$statePattern; '--help'=$statePattern}
        }
        $checked = @(foreach ($switch in $expected.Keys) {
            $arguments = if ($switch) { "$($Rule.key) $switch" } else { $Rule.key }
            $attempt = $result.attempts | Where-Object {
                $_.helpSwitch -ceq $switch -and ($_.arguments -join ' ') -ceq $arguments
            } | Select-Object -First 1
            if (!$attempt -or $attempt.assessment.hasHelp -or $attempt.assessment.diagnostics.Count -gt 0) { continue }
            $capture = $attempt.capture
            if (!$capture.timedOut -and !$capture.incomplete -and $capture.exitCode -eq 0 -and
                (Get-GenerationValue $capture 'stopReason' 'COMPLETED') -ceq 'COMPLETED' -and
                [string]::IsNullOrWhiteSpace($capture.localError) -and
                [regex]::IsMatch((ConvertTo-GenerationLineEndings $capture.output), $expected[$switch],
                    [Text.RegularExpressions.RegexOptions]::None, [TimeSpan]::FromMilliseconds(250))) { $switch }
        })
        if ($checked.Count -eq $expected.Count) {
            $result.status = 'VALID_NO_HELP'
            $result.hasHelp = $false
            $result.switchAccepted = $null
            $evidence = [ordered]@{policy = 'VERIFIED_SERVICE_STATE'; checkedSwitches = @($checked | Where-Object { $_ })}
            if ($unsupportedHelp) { $evidence.bareStateVerified = $true }
            $result | Add-Member -NotePropertyName noHelpEvidence -NotePropertyValue ([pscustomobject]$evidence)
        } else {
            $result.status = 'UNRESOLVED'
            $result.hasHelp = $null
        }
    }
    if ($result.status -eq 'NOT_FOUND' -and $Root) {
        foreach ($snapshot in $BinaryInventories) {
            if (-not (Test-GenerationListingSnapshot -Snapshot $snapshot -ApiLevel $ApiLevel -CommandKey $Rule.key -BuildFingerprint $BuildFingerprint)) { continue }
            $proof = [pscustomobject]@{apiLevel=$snapshot.apiLevel;buildFingerprint=$snapshot.buildFingerprint;directory=$snapshot.directory;
                capture=($snapshot.capture | Select-Object output,localError,exitCode,timedOut,incomplete,durationMs,stopReason,arguments)}
            $text = ($proof | ConvertTo-Json -Depth 40) + "`n"
            $hash = Get-AdbGenerationHash $text
            $relative = "inventories/$hash.json"
            $path = Join-Path $Root ".raw-adb-help/$ApiLevel/$relative"
            if (-not (Test-Path -LiteralPath $path)) { Write-AdbGenerationText -Path $path -Text $text }
            $result.status = 'LISTED_NOT_FOUND'
            $result | Add-Member -NotePropertyName listingEvidence -NotePropertyValue ([pscustomobject]@{directory=$snapshot.directory;capturePath=$relative;captureHash=$hash})
            break
        }
    }
    if ((!$ExplicitHelpOnly -or $Rule.key -clike 'shell dumpsys *' -or (Get-GenerationValue $Rule 'allowExplicitSilentProbe' $false)) -and
        (Get-GenerationValue $Rule 'noOutputPolicy') -eq 'REGISTERED_NO_OUTPUT' -and $result.status -eq 'UNRESOLVED' -and -not $result.hasHelp) {
        $registration = Get-GenerationServiceRegistration -Root $Root -ApiLevel $ApiLevel -CommandKey $Rule.key -Reference $RegistrationEvidence
        $required = @(@(($Rule.key -split ' ') -join "`0") + @($Rule.helpProbes | ForEach-Object { $_.arguments -join "`0" }) | Select-Object -Unique)
        $checked = @()
        $onlySilent = $result.attempts.Count -ge 2 -and $required.Count -ge 2
        foreach ($attempt in $result.attempts) {
            $capture = $attempt.capture
            if ($capture.timedOut -or $capture.incomplete -or $capture.exitCode -ne 0 -or
                (Get-GenerationValue $capture 'stopReason' 'COMPLETED') -ne 'COMPLETED' -or $attempt.assessment.diagnostics.Count -gt 0 -or
                -not [string]::IsNullOrWhiteSpace($capture.output) -or -not [string]::IsNullOrWhiteSpace($capture.localError)) { $onlySilent = $false }
            $checked += ($attempt.arguments -join "`0")
        }
        if ($null -ne $registration -and $onlySilent -and @($required | Where-Object { $_ -cnotin $checked }).Count -eq 0) {
            $result.status = 'REGISTERED_NO_OUTPUT'; $result.hasHelp = $false; $result.helpSwitch = $null; $result.switchAccepted = $null
            $result | Add-Member -NotePropertyName noOutputEvidence -NotePropertyValue ([pscustomobject]@{
                policy = 'REGISTERED_NO_OUTPUT'; parentCommand = $registration.parentCommand; name = $registration.name;
                capturePath = $registration.capturePath; captureHash = $registration.captureHash; sourceArguments = $registration.sourceArguments;
                sourceHash = $registration.sourceHash; line = $registration.line; evidence = $registration.evidence;
                checkedInvocations = @($result.attempts | ForEach-Object { ,@($_.arguments) }) })
        }
    }
    $requiredSwitches = @(Get-GenerationValue $Rule 'noHelpWhenSwitchesExhausted' @())
    if ($requiredSwitches.Count -gt 0 -and -not $result.hasHelp) {
        if ($result.status -eq 'VALID_NO_HELP') { $result.status = 'UNRESOLVED'; $result.hasHelp = $null }
        $evidenceType = Get-GenerationValue $Rule 'functionalityEvidence' $(if ($Rule.key -eq 'shell getprop') { 'PROPERTIES' } else { $null })
        $processHeader = '(?m)^[ \t]*(?:USER[ \t]+PID[ \t]+PPID|PID[ \t]+USER)[^\n]*(?:\n|$)'
        $filesystemHeader = '^Filesystem[ \t]+Size[ \t]+Used[ \t]+Free[ \t]+Blksize[ \t]*$'
        $functionality = @($result.attempts | Where-Object {
            $capture = $_.capture
            $text = ConvertTo-GenerationLineEndings $capture.output
            $complete = -not $capture.incomplete -and $capture.exitCode -eq 0 -and (Get-GenerationValue $capture 'stopReason' 'COMPLETED') -eq 'COMPLETED'
            $sampled = $capture.incomplete -and (Get-GenerationValue $capture 'stopReason' '') -eq 'SAMPLE_DATA'
            $recognized = switch ($evidenceType) {
                PROPERTIES { $Rule.key -eq 'shell getprop' -and $text -match '(?m)^\[[\w.-]+\]:[ \t]*\[' }
                PROCESS_TABLE { $Rule.key -eq 'shell ps' -and $text -match $processHeader -and $text -match '(?m)^[ \t]*\S+[ \t]+\d+[ \t]+\d+[ \t]+\d+' }
                FILE_LIST { $Rule.key -eq 'shell ls' -and (Test-GenerationFileList $text) }
                FILESYSTEM_TABLE { $Rule.key -eq 'shell df' -and
                    ($text -split "`n", 2)[0] -match $filesystemHeader -and
                    $text -match '(?m)^\S+[ \t]+\d+(?:\.\d+)?[KMGTPE]?[ \t]+\d' }
                WORKING_DIRECTORY { $Rule.key -eq 'shell pwd' -and $text -match '\A/[^\r\n]*\n?\z' }
                default { $false }
            }
            ($_.arguments -join ' ') -ceq $Rule.key -and $_.assessment.contentKind -eq 'DATA' -and
                $_.assessment.diagnostics.Count -eq 0 -and -not $capture.timedOut -and ($complete -or $sampled) -and
                [string]::IsNullOrWhiteSpace($capture.localError) -and $text -notmatch '(?im)^[ \t]*(?:Error:|\[ERROR\]|ps:|ls:)' -and $recognized
        })
        $checked = @()
        $outcomes = @()
        foreach ($switch in $requiredSwitches) {
            $attempt = @($result.attempts | Where-Object { $_.helpSwitch -ceq $switch -and ($_.arguments -join ' ') -ceq "$($Rule.key) $switch" }) | Select-Object -First 1
            if ($null -eq $attempt -or $attempt.capture.timedOut -or $attempt.capture.incomplete -or $attempt.assessment.hasHelp) { continue }
            if ((Get-GenerationValue $attempt.capture 'stopReason' 'COMPLETED') -ne 'COMPLETED') { continue }
            $diagnostics = @($attempt.assessment.diagnostics)
            $rejectionKinds = @('SWITCH_REJECTED')
            if ($Rule.key -eq 'shell ps') { $rejectionKinds += 'HELP_ARGUMENT_OPERAND' }
            $onlyRejection = $diagnostics.Count -gt 0 -and @($diagnostics | Where-Object { $_.kind -notin $rejectionKinds }).Count -eq 0
            $text = ConvertTo-GenerationLineEndings ((@($attempt.capture.output,$attempt.capture.localError) | Where-Object { $_.Length -gt 0 }) -join "`n")
            $lines = @($text -split "`n" | Where-Object { $_ -match '\S' })
            if ($onlyRejection) {
                $onlyRejection = $lines.Count -eq $diagnostics.Count
            }
            $headerOnly = $evidenceType -eq 'PROCESS_TABLE' -and $Rule.key -eq 'shell ps' -and $lines.Count -eq 1 -and $text -match $processHeader -and
                $attempt.capture.exitCode -eq 0 -and $diagnostics.Count -eq 0 -and [string]::IsNullOrWhiteSpace($attempt.capture.localError)
            $filesystemOperandRejected = $evidenceType -eq 'FILESYSTEM_TABLE' -and $Rule.key -eq 'shell df' -and
                $lines.Count -eq 2 -and $lines[0] -match $filesystemHeader -and $lines[1] -ceq "${switch}: No such file or directory" -and
                $diagnostics.Count -eq 1 -and $diagnostics[0].kind -eq 'HELP_ARGUMENT_OPERAND' -and -not $attempt.capture.localError
            if (($attempt.assessment.contentKind -eq 'EMPTY' -and $attempt.capture.exitCode -eq 0 -and $diagnostics.Count -eq 0) -or
                $onlyRejection -or $headerOnly -or $filesystemOperandRejected -or $attempt.assessment.status -eq 'VALID_NO_HELP') {
                $checked += $switch
                $outcomes += [pscustomobject]@{ helpSwitch = $switch; attempt = [array]::IndexOf($result.attempts,$attempt);
                    evidence = $(if ($onlyRejection -or $filesystemOperandRejected) { 'ARGUMENT_REJECTED' } elseif ($headerOnly) { 'HEADER_WITHOUT_RECORDS' } else { $attempt.assessment.contentKind }) }
            }
        }
        if ($functionality.Count -gt 0 -and $checked.Count -eq $requiredSwitches.Count) {
            $result.status = 'VALID_NO_HELP'; $result.hasHelp = $false; $result.helpSwitch = $null; $result.switchAccepted = $null; $result.normalizedText = ''
            $result | Add-Member -NotePropertyName noHelpEvidence -NotePropertyValue ([pscustomobject]@{
                policy = $(if ($Rule.key -eq 'shell getprop') { 'GETPROP_SWITCHES_EXHAUSTED' } else { 'FUNCTIONING_COMMAND_HELP_EXHAUSTED' });
                functioningEvidence = $evidenceType; functioningAttempt = [array]::IndexOf($result.attempts,$functionality[0]); checkedSwitches = $checked; probeOutcomes = $outcomes;
                sampleMayBePartial = [bool]$functionality[0].capture.incomplete })
        }
    }
    $format = Get-GenerationValue $Rule 'noHelpFormat'
    if ($format -and $result.status -in @('VALID_NO_HELP','UNRESOLVED') -and -not $result.hasHelp) {
        $result.status = 'UNRESOLVED'; $result.hasHelp = $null
        $matchesFormat = $true
        foreach ($flag in @('','--help','-h')) {
            $arguments = if ($flag) { "$($Rule.key) $flag" } else { $Rule.key }
            $matching = @($result.attempts | Where-Object { ($_.arguments -join ' ') -ceq $arguments -and $_.helpSwitch -ceq $flag })
            if ($matching.Count -ne 1 -or -not (Test-GenerationRuntimeResponse $matching[0] $format)) {
                $matchesFormat = $false
                break
            }
        }
        if ($matchesFormat) {
            $result.status = 'VALID_NO_HELP'; $result.hasHelp = $false; $result.switchAccepted = $null
            $result | Add-Member -NotePropertyName noHelpEvidence -NotePropertyValue ([pscustomobject]@{
                policy = 'MATCHED_RUNTIME_RESPONSES'; functioningEvidence = $format; checkedSwitches = @('--help','-h') })
        }
    }
    $control = Get-GenerationValue $Rule 'silentRuntimeControl'
    if ($control -and $result.status -eq 'UNRESOLVED' -and -not $result.hasHelp) {
        $observed = @($result.attempts | ForEach-Object { $_.helpSwitch })
        $invalid = @($result.attempts | Where-Object {
            # Some Android shells report 255 for the silent false --help invocation.
            $allowedExit = $_.capture.exitCode -in @(0,1) -or
                ($Rule.key -ceq 'shell false' -and $_.helpSwitch -ceq '--help' -and $_.capture.exitCode -eq 255)
            $_.capture.timedOut -or $_.capture.incomplete -or $_.capture.stopReason -ne 'COMPLETED' -or
            -not $allowedExit -or $_.assessment.diagnostics.Count -gt 0 -or
            $_.capture.output.Length -gt 0 -or $_.capture.localError.Length -gt 0
        })
        if (($observed -join '|') -ceq '|--help|-h' -and $invalid.Count -eq 0) {
            $arguments = @('shell','sh','-c',$control.script)
            $capture = & $Runner -SerialNumber $SerialNumber -Arguments $arguments -TimeoutSec $TimeoutSec
            $assessment = Get-AdbGenerationAssessment -Capture $capture -CommandKey $Rule.key -ApiMajor $major
            $result.attempts += [pscustomobject]@{arguments=$arguments;helpSwitch=$null;capture=$capture;assessment=$assessment}
            $output = (ConvertTo-GenerationLineEndings $capture.output).TrimEnd([char]10)
            if (-not $capture.timedOut -and -not $capture.incomplete -and $capture.stopReason -eq 'COMPLETED' -and
                $capture.exitCode -eq 0 -and $capture.localError.Length -eq 0 -and $output -ceq $control.expected) {
                $result.status = 'VALID_NO_HELP'
                $result.hasHelp = $false
                $result | Add-Member -NotePropertyName noHelpEvidence -NotePropertyValue ([pscustomobject]@{
                    policy = 'VERIFIED_SILENT_RUNTIME'; checkedSwitches = @('--help','-h'); functioningAttempt = $result.attempts.Count - 1 })
            }
        }
    }
    $executionControl = Get-GenerationValue $Rule 'executionControl'
    if ($executionControl -and $major -le $executionControl.maxApi -and $result.status -eq 'UNRESOLVED' -and -not $result.hasHelp) {
        $helpAttempt = $result.attempts | Where-Object { ($_.arguments -join ' ') -ceq "$($Rule.key) --help" } | Select-Object -First 1
        if ($helpAttempt -and -not $helpAttempt.capture.timedOut -and -not $helpAttempt.capture.incomplete -and
            -not $helpAttempt.capture.localError -and $helpAttempt.capture.stopReason -eq 'COMPLETED' -and
            (ConvertTo-GenerationLineEndings $helpAttempt.capture.output).TrimEnd([char]10) -cmatch $executionControl.helpOutputPattern) {
            $arguments = @($executionControl.arguments)
            $capture = & $Runner -SerialNumber $SerialNumber -Arguments $arguments -TimeoutSec $TimeoutSec
            $assessment = Get-AdbGenerationAssessment -Capture $capture -CommandKey $Rule.key -ApiMajor $major
            $result.attempts += [pscustomobject]@{ arguments = $arguments; helpSwitch = $null; capture = $capture; assessment = $assessment }
            if (-not $capture.timedOut -and -not $capture.incomplete -and -not $capture.localError -and
                $capture.stopReason -eq 'COMPLETED' -and $capture.exitCode -eq 0 -and
                (ConvertTo-GenerationLineEndings $capture.output).TrimEnd([char]10) -cmatch $executionControl.outputPattern) {
                $result.status = 'VALID_NO_HELP'; $result.hasHelp = $false; $result.helpSwitch = $null; $result.switchAccepted = $null
                $result | Add-Member -NotePropertyName noHelpEvidence -NotePropertyValue ([pscustomobject]@{
                    policy = 'VERIFIED_RUNTIME_CONTROL'; checkedSwitches = @('--help'); functioningAttempt = $result.attempts.Count - 1 })
            }
        }
    }
    $result.discovery = [pscustomobject]@{ listedNameCount = 0; unparsedCount = 0 }
    if ($result.hasHelp -and $null -ne $result.selectedAttempt) {
        $attempt = $result.attempts[$result.selectedAttempt]
        $result.candidates = @(Find-AdbGenerationSubcommands -Text $attempt.assessment.normalizedText -Parent $Rule.key -ApiLevel $ApiLevel -Source HELP -Extractor $Rule.extractor -SourceArguments $attempt.arguments -HasChildHelpMechanism:$hasChildHelp)
    }
    $listArguments = @(Get-GenerationValue $Rule 'listArguments' @())
    $minimumText = [string](Get-GenerationValue $Rule 'listMinApi' $Rule.minApi)
    if ($minimumText -notmatch '\.') { $minimumText += '.0' }
    $minimum = [version]$minimumText
    if ($Rule.key -ceq 'shell dumpsys' -and $ApiLevel -cin '16', '17', '18' -and ($listArguments -join ' ') -ceq 'shell dumpsys -l') {
        $listArguments = @('shell', 'service', 'list')
        $minimum = [version]'16.0'
    }
    if ($listArguments.Count -gt 0 -and [version]($ApiLevel + $(if ($ApiLevel -notmatch '\.') { '.0' } else { '' })) -ge $minimum) {
        $capture = & $Runner -SerialNumber $SerialNumber -Arguments $listArguments -TimeoutSec $TimeoutSec
        $assessment = Get-AdbGenerationAssessment -Capture $capture -CommandKey $Rule.key -ApiMajor $major
        $result.attempts += [pscustomobject]@{ arguments = $listArguments; helpSwitch = $null; capture = $capture; assessment = $assessment }
        $found = @()
        if (-not $capture.timedOut -and -not $capture.incomplete -and $capture.exitCode -eq 0 -and $assessment.diagnostics.Count -eq 0 -and
            ($Rule.extractor -notin @('Cmd','Dumpsys','Toolbox') -or ([string]::IsNullOrWhiteSpace($capture.localError) -and (Get-GenerationValue $capture 'stopReason' 'COMPLETED') -eq 'COMPLETED')) -and
            ($Rule.extractor -ne 'Toolbox' -or $capture.output -cmatch '(?:^|[ \t\r\n])toolbox(?:$|[ \t\r\n])') -and
            -not [string]::IsNullOrWhiteSpace($capture.output)) {
            $found = @(Find-AdbGenerationSubcommands -Text $capture.output -Parent $Rule.key -ApiLevel $ApiLevel -Source LIST -Extractor $Rule.extractor -SourceArguments $listArguments -HasChildHelpMechanism:$hasChildHelp -InventoryOnly)
        }
        if ($found.Count -eq 0) {
            $evidence = (@($capture.output, $capture.localError) | Where-Object { $_.Length -gt 0 }) -join "`n"
            $found = @([pscustomobject]@{ id = Get-AdbGenerationHash "$ApiLevel|$($Rule.key)|LIST|$evidence";
                parent = $Rule.key; apiLevel = $ApiLevel; name = $null; kind = 'UNPARSED_SECTION';
                source = 'LIST'; sourceArguments = $listArguments; sourceHash = Get-AdbGenerationHash $evidence;
                extractor = $Rule.extractor; line = 0; lineBasis = 'ORIGINAL_LIST'; evidence = $evidence; suggestedArguments = @();
                helpEligible = $false; helpEvidence = $null; reviewStatus = 'PENDING'; helpStatus = 'UNVERIFIED' })
        }
        $result.discovery.listedNameCount = @($found | Where-Object kind -eq 'CANDIDATE').Count
        $result.discovery.unparsedCount = @($found | Where-Object kind -eq 'UNPARSED_SECTION').Count
        $result.candidates = @($result.candidates | Where-Object kind -ne 'LIST_QUERY_HINT')
        $result.candidates += @($found | Where-Object { $_.helpEligible -or ($Rule.extractor -eq 'Dumpsys' -and $_.kind -eq 'CANDIDATE') })
        if ($result.status -eq 'SKIPPED') {
            $result.selectedAttempt = $result.attempts.Count - 1
            $result.status = if ($assessment.status -in @('NOT_FOUND', 'MISSING_IMPLEMENTATION', 'EXECUTION_FAILED')) { $assessment.status } else { 'UNRESOLVED' }
            if ($result.status -in @('NOT_FOUND', 'MISSING_IMPLEMENTATION')) { $result.hasHelp = $false }
        }
        if (-not $result.hasHelp -and $result.status -eq 'UNRESOLVED' -and $result.discovery.listedNameCount -gt 0 -and
            ($Rule.extractor -ne 'Toolbox' -or $result.discovery.unparsedCount -eq 0)) {
            $result.status = 'VALID_NO_HELP'; $result.hasHelp = $false
        }
    } elseif ($Rule.key -ceq 'shell dumpsys' -and $major -lt 19 -and $result.status -eq 'UNRESOLVED' -and -not $result.hasHelp) {
        $bare = $result.attempts | Where-Object { ($_.arguments -join ' ') -ceq 'shell dumpsys' } | Select-Object -First 1
        $helpProbe = $result.attempts | Where-Object { ($_.arguments -join ' ') -ceq 'shell dumpsys --help' } | Select-Object -First 1
        if ($bare -and $helpProbe -and -not $bare.capture.timedOut -and -not $bare.capture.localError -and
            ($bare.capture.stopReason -eq 'SAMPLE_DATA' -or ($bare.capture.stopReason -eq 'COMPLETED' -and
                -not $bare.capture.incomplete -and $bare.capture.exitCode -eq 0)) -and
            -not $helpProbe.capture.incomplete -and -not $helpProbe.capture.timedOut -and -not $helpProbe.capture.localError -and
            $helpProbe.capture.stopReason -eq 'COMPLETED' -and
            $helpProbe.capture.output.Trim() -ceq "Can't find service: --help") {
            $inventoryPrefix = ConvertTo-GenerationLineEndings $bare.capture.output
            if ($inventoryPrefix -cmatch '^Currently running services:[ \t]*\n(?:[ \t]+[a-zA-Z0-9_][a-zA-Z0-9_.-]*[ \t]*\n){2}') {
                $result.status = 'VALID_NO_HELP'
                $result.hasHelp = $false
                $result.helpSwitch = $null
                $result.switchAccepted = $null
                $result | Add-Member -NotePropertyName noHelpEvidence -NotePropertyValue ([pscustomobject]@{
                    policy = 'LEGACY_SERVICE_LIST'; checkedSwitches = @('--help'); functioningAttempt = [array]::IndexOf($result.attempts,$bare) })
            }
        }
    }
    return $result
}

function Add-AdbGenerationListedPathDenial {
    param($Result, $Rule, [string]$SerialNumber, [int]$ApiMajor, [int]$TimeoutSec, [scriptblock]$Runner)
    if ($Result.status -cne 'LISTED_NOT_FOUND' -or !(Get-GenerationValue $Rule 'explicitHelpOnly' $false) -or
        $Result.command -cnotmatch '^shell (?<Name>[a-zA-Z0-9_][a-zA-Z0-9_.-]*)$') { return }
    $name = $Matches.Name
    $directory = Get-GenerationValue (Get-GenerationValue $Result 'listingEvidence') 'directory'
    if ($directory -cnotin '/system/bin', '/system/xbin' -or $null -eq $Result.selectedAttempt) { return }
    $attempt = $Result.attempts[$Result.selectedAttempt]
    $capture = $attempt.capture
    if (($attempt.arguments[0..1] -join ' ') -cne $Result.command -or
        $attempt.assessment.status -cne 'NOT_FOUND' -or $capture.exitCode -ne 127 -or $capture.timedOut -or $capture.incomplete -or
        (Get-GenerationValue $capture 'stopReason' 'COMPLETED') -cne 'COMPLETED') { return }
    $configured = $Rule.helpProbes | Where-Object {
        ($_.arguments -join [char]0) -ceq ($attempt.arguments -join [char]0) -and $_.helpSwitch -ceq $attempt.helpSwitch
    } | Select-Object -First 1
    if (!$configured) { return }
    $path = "$directory/$name"
    $access = & $Runner -SerialNumber $SerialNumber -Arguments @('shell','ls','-ld',$path) -TimeoutSec $TimeoutSec
    if ($access.timedOut -or $access.incomplete -or $access.exitCode -ne 1 -or
        (Get-GenerationValue $access 'stopReason' 'COMPLETED') -cne 'COMPLETED' -or
        ($access.output + $access.localError).Trim() -cne "ls: ${path}: Permission denied") { return }
    $capture | Add-Member -NotePropertyName pathAccessCapture -NotePropertyValue $access
    $assessmentInput = $capture | Select-Object *
    $assessmentInput.localError += "`nls: ${path}: Permission denied"
    $attempt.assessment = Get-AdbGenerationAssessment -Capture $assessmentInput -CommandKey $Result.command -ApiMajor $ApiMajor
    $Result.status = $attempt.assessment.status
}

Export-ModuleMember -Function Add-AdbGenerationListedPathDenial
Export-ModuleMember -Function Read-AdbApiMetadata, Write-AdbApiMetadata, Get-AdbGenerationHash, Write-AdbGenerationText, Write-AdbGenerationJson,
    Invoke-AdbGenerationProbe, Get-AdbGenerationAssessment, Find-AdbGenerationSubcommands,
    Invoke-AdbGenerationCommand, Save-AdbGenerationResult, Update-AdbGenerationReviewIndex,
    Get-AdbGenerationAvd, Test-AdbGenerationCache, Invoke-AdbGenerationEntry
Export-ModuleMember -Function Get-AdbGenerationBinaryInventory, Get-AdbGenerationTypedInventoryArguments
Export-ModuleMember -Function Write-AdbGenerationEvent
Export-ModuleMember -Function Invoke-AdbGenerationDiscoveryProbe
Export-ModuleMember -Function Get-AdbGenerationSummary
Export-ModuleMember -Function ConvertTo-AdbHelpPathName, Get-AdbCmdServiceHelpCandidates
Export-ModuleMember -Function Get-AdbGenerationRuleHash, New-AdbGenerationChildRule
