#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[a-zA-Z0-9][a-zA-Z0-9_.-]*(?::[0-9]+)?$')][string]$SerialNumber,
    [string]$OutputDirectory,
    [switch]$Catalog,
    [string]$AdbPath = 'adb'
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
if ($Catalog -and $OutputDirectory) { throw 'Catalog uses the repository device-data directory. Omit OutputDirectory.' }
if ($Catalog -and $SerialNumber -cnotmatch '^emulator-\d+$') { throw 'Catalog exports require an Android emulator.' }
if (!$OutputDirectory) {
    $OutputDirectory = if ($Catalog) { Join-Path $PSScriptRoot '../device-data' }
        else { Join-Path $PSScriptRoot '../.raw-adb-help/device-data' }
}
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Generation.psm1') -WarningAction SilentlyContinue
$adb = (Get-Command -Name $AdbPath -CommandType Application -ErrorAction Stop).Source
$configuration = Join-Path $PSScriptRoot '../config/AdbDeviceDataQueries.json'
$queries = (Get-Content -LiteralPath $configuration -Raw -Encoding UTF8 | ConvertFrom-Json).queries
$features = @(& $adb -s $SerialNumber features)
if ($LASTEXITCODE -ne 0) { throw "Could not identify ADB transport features for $SerialNumber." }
$shellArguments = @('-s', $SerialNumber, 'shell')
if ($features -contains 'shell_v2') { $shellArguments += '-T' }
$api = (& $adb @shellArguments getprop ro.build.version.sdk | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $api -notmatch '^\d+$') { throw "Could not identify the API level of $SerialNumber." }
$level = [version]"$api.0"
if ($level.Major -ge 36) {
    $fullApi = (& $adb @shellArguments getprop ro.build.version.sdk_full | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or ($fullApi -and ($fullApi -notmatch '^\d+\.\d+$' -or ([version]$fullApi).Major -ne $level.Major))) {
        throw "Could not verify the full API level of $SerialNumber."
    }
    if ($fullApi) { $level = [version]$fullApi; $api = $fullApi }
}

$fingerprint = (& $adb @shellArguments getprop ro.build.fingerprint | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or !$fingerprint -or $fingerprint -match '\s') {
    throw "Could not verify the build fingerprint of $SerialNumber."
}

$selected = @(foreach ($query in $queries) {
    if ($query.command -cnotmatch '^shell [a-zA-Z0-9][a-zA-Z0-9_-]*( [a-zA-Z0-9][a-zA-Z0-9_-]*)*$' -or
        $query.minApi -notmatch '^\d+(\.\d+)?$' -or $query.maxApi -notmatch '^(latest|\d+(\.\d+)?)$') {
        throw "Invalid device-data query: $($query.command)"
    }
    $min = [version]([string]$query.minApi -replace '^(\d+)$', '$1.0')
    $max = if ($query.maxApi -eq 'latest') { [version]'2147483647.0' } else { [version]([string]$query.maxApi -replace '^(\d+)$', '$1.0') }
    if ($level -ge $min -and $level -le $max) { $query.command }
})
if ($selected.Count -ne @($selected | Sort-Object -Unique).Count) { throw 'Device-data query filenames must be unique.' }

$output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
$avdName = $null
if ($Catalog) {
    $avdReply = @(& $adb -s $SerialNumber emu avd name)
    if ($LASTEXITCODE -ne 0 -or $avdReply.Count -lt 1 -or $avdReply[0].Trim() -cnotmatch '^[a-zA-Z0-9][a-zA-Z0-9_.-]*$') {
        throw "Could not verify the AVD name of $SerialNumber."
    }
    $avdName = $avdReply[0].Trim()
}
$profile = if ($avdName) { $avdName } else { $SerialNumber.Replace(':', '~3A~') }
$directory = Join-Path $output "metadata/$api/$profile"
$reference = $null
if ($level.Major -ge 29 -and $level.Major -lt 35) {
    $references = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../references/AdbDeviceConfigNamespaces.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $reference = $references.PSObject.Properties[[string]$level.Major].Value
}

$failed = [Collections.Generic.List[string]]::new()
$captures = [Collections.Generic.List[object]]::new()
[void][IO.Directory]::CreateDirectory($directory)
$lockKey = Get-AdbGenerationHash $directory.ToUpperInvariant()
$lock = [Threading.Mutex]::new($false, "PowerAdb.DeviceData.$lockKey")
$locked = $false
try {
    try { $locked = $lock.WaitOne(0) }
    catch [Threading.AbandonedMutexException] { $locked = $true }
    if (!$locked) { throw "A device-data export is already running for $directory." }

    foreach ($command in $selected) {
        $name = $command.Substring(6)
        $arguments = $name.Split(' ')
        $relativeDirectory = ($arguments -join '/') + "/$api/$profile"
        $captureDirectory = Join-Path $output $relativeDirectory
        [void][IO.Directory]::CreateDirectory($captureDirectory)
        $fileName = "$name.txt"
        $partialName = "$name.partial.txt"
        $path = Join-Path $captureDirectory $fileName
        $temporary = "$path.$([guid]::NewGuid().ToString('N')).tmp"
        try {
            $info = [Diagnostics.ProcessStartInfo]::new($adb)
            $info.Arguments = ($shellArguments + $arguments) -join ' '
            $info.UseShellExecute = $false
            $info.RedirectStandardOutput = $true
            $process = [Diagnostics.Process]::Start($info)
            try {
                $file = [IO.File]::Open($temporary, 'CreateNew')
                try { $process.StandardOutput.BaseStream.CopyTo($file) }
                finally { $file.Dispose() }
                $process.WaitForExit()
                $exitCode = $process.ExitCode
            } finally {
                $process.Dispose()
            }
            if ($exitCode -ne 0) {
                $failed.Add($command)
                if ((Get-Item -LiteralPath $temporary).Length -eq 0) { continue }
                $fileName = $partialName
                $path = Join-Path $captureDirectory $fileName
            }
            if ([IO.File]::Exists($path)) {
                [IO.File]::Replace($temporary, $path, [NullString]::Value)
            } else {
                [IO.File]::Move($temporary, $path)
            }
            if ($exitCode -eq 0) { [IO.File]::Delete((Join-Path $captureDirectory $partialName)) }
            $capture = [ordered]@{
                command = $command
                file = "$relativeDirectory/$fileName"
                sha256 = (Get-FileHash -LiteralPath $path).Hash.ToLowerInvariant()
            }
            if ($exitCode -ne 0) { $capture.exitCode = $exitCode }
            $captures.Add($capture)
            [pscustomobject]@{ command = $command; apiLevel = $api; path = $path }
        } finally {
            if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary }
        }
    }
    $metadata = [ordered]@{
        schemaVersion = 2
        apiLevel = $api
        buildFingerprint = $fingerprint
        captures = $captures.ToArray()
        failedQueries = $failed.ToArray()
    }
    if ($avdName) { $metadata.avdName = $avdName }
    if ($reference) { $metadata.deviceConfigAospReference = $reference }
    Write-AdbGenerationJson -Path (Join-Path $directory 'metadata.json') -Value $metadata
} finally {
    if ($locked) { $lock.ReleaseMutex() }
    $lock.Dispose()
}
if ($failed.Count) { throw "ADB failed for these device-data queries: $($failed -join ', ')" }
