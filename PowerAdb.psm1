#Requires -Version 5.1

$typeSources = @(
    if (-not ('AdbCommandException' -as [type])) {
        "$PSScriptRoot/Public/Class/Exceptions.cs"
    }
    if ($IsWindows -and $IsCoreCLR -and -not ('PowerAdbConsole.NativeMethods' -as [type])) {
        "$PSScriptRoot/Public/Class/ConsoleMode.cs"
    }
)
if ($typeSources.Count) {
    Add-Type -Path $typeSources -ErrorAction Stop
}

$bundleNames = @('Public/PowerAdb.Functions.ps1', 'Private/PowerAdb.Functions.ps1')
$bundles = @($bundleNames | ForEach-Object { Join-Path $PSScriptRoot $_ })
$bundleHeaders = @(if ('PowerAdb.UseSource' -notin $args) {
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
    $startThreadJobContent = Get-Content -LiteralPath "$PSScriptRoot/External/ThreadJob/Microsoft.PowerShell.ThreadJob.cs" -Raw
    Add-Type -TypeDefinition $startThreadJobContent -Language CSharp
}



$DisableCache = 'PowerAdb.DisableCache' -in $args

if (-not $DisableCache) {
    # Used to store immutable values
    New-Variable -Name PowerAdbCache -Value @{} -Scope Script -Force -Option ReadOnly
}

# Used to create jobs with unique names that we can remove when needed
New-Variable -Name PowerAdbJobNameSuffix -Value ([guid]::NewGuid().ToString()) -Scope Script -Force -Option ReadOnly

$MyInvocation.MyCommand.ScriptBlock.Module.OnRemove = {
    Remove-Variable -Name PowerAdbCache -Scope Script -Force -ErrorAction Ignore
    Get-Job | Where-Object { $_.Name.EndsWith($PowerAdbJobNameSuffix) } | Stop-Job -PassThru | Remove-Job -Force
}

Export-ModuleMember -Function $powerAdbPublicNames
