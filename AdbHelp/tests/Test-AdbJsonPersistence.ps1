#Requires -Version 5.1
# Exercise transient/permanent Windows sharing locks without any device calls.
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
Import-Module (Join-Path $PSScriptRoot '../scripts/AdbHelp.Generation.psm1') -Force -WarningAction SilentlyContinue
Add-Type -TypeDefinition 'public static class AdbJsonLockRelease { public static void Later(System.IDisposable value) { var thread = new System.Threading.Thread(() => { System.Threading.Thread.Sleep(250); value.Dispose(); }); thread.IsBackground = true; thread.Start(); } }'
$root=Join-Path $PSScriptRoot ('PowerAdb-json-test-'+[guid]::NewGuid().ToString('N'))
$path=Join-Path $root 'record.json'
$checks=0
function Assert-Persistence {param([bool]$Value,[string]$Message) if(-not $Value){throw $Message};$script:checks++}
try {
    Write-AdbGenerationJson -Path $path -Value ([pscustomobject]@{value='before'})
    $lock=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    [AdbJsonLockRelease]::Later($lock)
    $watch=[Diagnostics.Stopwatch]::StartNew()
    Write-AdbGenerationJson -Path $path -Value ([pscustomobject]@{value='after'})
    Assert-Persistence ((Get-Content $path -Raw|ConvertFrom-Json).value -eq 'after') 'A transient sharing lock must permit atomic replacement after release.'
    Assert-Persistence ($watch.Elapsed.TotalSeconds -lt 5) 'Retries must remain bounded.'
    $lock=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    $failed=$false
    try {Write-AdbGenerationJson -Path $path -Value ([pscustomobject]@{value='must-not-publish'})} catch {$failed=$true} finally {$lock.Dispose()}
    Assert-Persistence $failed 'A persistent lock must fail rather than overwrite unsafely.'
    Assert-Persistence ((Get-Content $path -Raw|ConvertFrom-Json).value -eq 'after') 'A failed replacement must preserve the original valid JSON.'
    Assert-Persistence (@(Get-ChildItem $root -Filter '*.tmp').Count -eq 0) 'Temporary files must be cleaned after success and failure.'
} finally {
    $resolved=[IO.Path]::GetFullPath($root)
    $workspace=[IO.Path]::GetFullPath($PSScriptRoot)+[IO.Path]::DirectorySeparatorChar
    if($resolved.StartsWith($workspace,[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $resolved -Leaf) -like 'PowerAdb-json-test-*' -and (Test-Path -LiteralPath $resolved)){Remove-Item -LiteralPath $resolved -Recurse -Force}
}
"$checks JSON persistence checks passed. No adb or emulator was invoked."
