#Requires -Version 5.1

$useSource = 'PowerAdb.UseSource' -in $args
$compiled = $null
if (!$useSource) {
    $engine = "$($PSVersionTable.PSEdition)-$([psobject].Assembly.GetName().Version)"
    $compiled = Join-Path $PSScriptRoot "bin/$engine"
}
$windowsConsole = $IsWindows -and $IsCoreCLR
$loadExceptions = -not ('AdbCommandException' -as [type])
$loadConsole = $windowsConsole -and -not ('PowerAdbConsole.NativeMethods' -as [type])
$typeSources = @(
    if ($loadExceptions) {
        "$PSScriptRoot/Public/Class/Exceptions.cs"
    }
    if ($loadConsole) {
        "$PSScriptRoot/Public/Class/ConsoleMode.cs"
    }
)
if ($typeSources.Count) {
    $runtimeFile = if ($windowsConsole) { 'PowerAdb.Runtime.Windows.dll' } else { 'PowerAdb.Runtime.dll' }
    $runtimeAssembly = if ($compiled -and $loadExceptions -and (!$windowsConsole -or $loadConsole)) {
        Join-Path $compiled $runtimeFile
    }
    if ($runtimeAssembly -and (Test-Path -LiteralPath $runtimeAssembly -PathType Leaf)) {
        Add-Type -LiteralPath $runtimeAssembly -ErrorAction Stop
    }
    else {
        Add-Type -Path $typeSources -ErrorAction Stop
    }
}

$bundleNames = @('Public/PowerAdb.Functions.ps1', 'Private/PowerAdb.Functions.ps1')
$bundles = @($bundleNames | ForEach-Object { Join-Path $PSScriptRoot $_ })
$bundleHeaders = @(if (!$useSource) {
    foreach ($bundle in $bundles) {
        if (!(Test-Path -LiteralPath $bundle -PathType Leaf)) { break }
        $reader = [IO.File]::OpenText($bundle)
        try { $reader.ReadLine() }
        finally { $reader.Dispose() }
    }
})
if ($bundleHeaders.Count -eq 2 -and $bundleHeaders[0] -cmatch '^# PowerAdb bundle [a-f0-9]{64}$' -and
    $bundleHeaders[0] -ceq $bundleHeaders[1]) {
    . $bundles[0]
    . $bundles[1]
    . "$PSScriptRoot/Private/Repair-OutputRendering.ps1"
    $completerNames = $powerAdbPublicNames
}
else {
    $publicFiles = @(Get-ChildItem -LiteralPath "$PSScriptRoot/Public" -Filter '*.ps1' -File |
            Where-Object Name -ne 'PowerAdb.Functions.ps1')
    $privateFiles = @(Get-ChildItem -LiteralPath "$PSScriptRoot/Private" -Filter '*.ps1' -File |
            Where-Object Name -ne 'PowerAdb.Functions.ps1')
    foreach ($import in $publicFiles + $privateFiles) {
        try {
            . $import.FullName
        }
        catch {
            Write-Error "Failed to import preloaded script '$($import.FullName)': $_"
        }
    }

    $powerAdbPublicNames = @($publicFiles.BaseName)
    $loadedFunctions = @{}
    foreach ($function in Get-Command -Name $powerAdbPublicNames -CommandType Function -ListImported -ErrorAction SilentlyContinue) {
        $loadedFunctions[$function.Name] = $function.ScriptBlock.File
    }
    $incorrectFiles = @($publicFiles | Where-Object { $loadedFunctions[$_.BaseName] -ne $_.FullName })
    if ($incorrectFiles.Count) {
        $formattedOutput = $incorrectFiles -join "`n"
        Write-Error "There are functions whose name doesn't match its filename: `n$formattedOutput"
    }
    $completerNames = @($publicFiles | Where-Object FullName -notin $incorrectFiles.FullName | ForEach-Object BaseName)
}

. "$PSScriptRoot/ArgumentCompleter.ps1" -FunctionNames $completerNames

if (-not (Get-Command -Name Start-ThreadJob -ErrorAction Ignore)) {
    $jobAssembly = if ($compiled) { Join-Path $compiled 'PowerAdb.ThreadJob.dll' }
    if ($jobAssembly -and (Test-Path -LiteralPath $jobAssembly -PathType Leaf)) {
        Add-Type -LiteralPath $jobAssembly -ErrorAction Stop
    }
    else {
        $startThreadJobContent = Get-Content -LiteralPath "$PSScriptRoot/External/ThreadJob/Microsoft.PowerShell.ThreadJob.cs" -Raw
        Add-Type -TypeDefinition $startThreadJobContent -Language CSharp
    }
}



$DisableCache = 'PowerAdb.DisableCache' -in $args

if (-not $DisableCache) {
    # Used to store immutable values
    New-Variable -Name PowerAdbCache -Value @{} -Scope Script -Force -Option ReadOnly
}

# Used to create jobs with unique names that we can remove when needed
New-Variable -Name PowerAdbJobNameSuffix -Value ([guid]::NewGuid().ToString()) -Scope Script -Force -Option ReadOnly
$script:PowerAdbHasNamedJobs = $false

$MyInvocation.MyCommand.ScriptBlock.Module.OnRemove = {
    Remove-Variable -Name PowerAdbCache -Scope Script -Force -ErrorAction Ignore
    if ($script:PowerAdbHasNamedJobs) {
        Get-Job | Where-Object { $_.Name.EndsWith($PowerAdbJobNameSuffix) } | Stop-Job -PassThru | Remove-Job -Force
    }
}

Export-ModuleMember -Function $powerAdbPublicNames
