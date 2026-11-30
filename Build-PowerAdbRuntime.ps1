#Requires -Version 5.1
[CmdletBinding()]
param(
    [string] $ModuleDirectory,
    [Parameter(DontShow)][switch] $CompilerProcess
)

$ErrorActionPreference = 'Stop'
if (!$ModuleDirectory) { $ModuleDirectory = $PSScriptRoot }
$ModuleDirectory = (Resolve-Path -LiteralPath $ModuleDirectory).Path

if (!$CompilerProcess) {
    $executable = if ($PSVersionTable.PSEdition -eq 'Desktop') { 'powershell.exe' }
        elseif ($IsWindows) { 'pwsh.exe' }
        else { 'pwsh' }
    & (Join-Path $PSHOME $executable) -NoProfile -File $PSCommandPath -ModuleDirectory $ModuleDirectory -CompilerProcess
    if ($LASTEXITCODE -ne 0) { throw 'PowerAdb runtime compilation failed.' }
    return
}

$engine = "$($PSVersionTable.PSEdition)-$([psobject].Assembly.GetName().Version)"
$destination = Join-Path $ModuleDirectory "bin/$engine"
$temporary = Join-Path $destination ([guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($temporary)
try {
    $sources = @(Join-Path $ModuleDirectory 'Public/Class/Exceptions.cs')
    $runtimeFile = 'PowerAdb.Runtime.dll'
    if ($IsWindows -and $IsCoreCLR) {
        $sources += Join-Path $ModuleDirectory 'Public/Class/ConsoleMode.cs'
        $runtimeFile = 'PowerAdb.Runtime.Windows.dll'
    }
    Add-Type -Path $sources -OutputAssembly (Join-Path $temporary $runtimeFile)

    if ($PSVersionTable.PSEdition -eq 'Desktop' -or !(Get-Command -Name Start-ThreadJob -ErrorAction Ignore)) {
        $jobSource = Get-Content -LiteralPath (Join-Path $ModuleDirectory 'External/ThreadJob/Microsoft.PowerShell.ThreadJob.cs') -Raw
        Add-Type -TypeDefinition $jobSource -OutputAssembly (Join-Path $temporary 'PowerAdb.ThreadJob.dll')
    }

    foreach ($assembly in Get-ChildItem -LiteralPath $temporary -Filter '*.dll' -File) {
        $path = Join-Path $destination $assembly.Name
        Move-Item -LiteralPath $assembly.FullName -Destination $path -Force
        Get-Item -LiteralPath $path
    }
}
finally {
    foreach ($file in Get-ChildItem -LiteralPath $temporary -File) { [IO.File]::Delete($file.FullName) }
    [IO.Directory]::Delete($temporary)
}
