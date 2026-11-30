#Requires -Version 5.1
<#
.SYNOPSIS
    Relocates processed shell command families after a command list change.
.DESCRIPTION
    Pass the commands directory, either in the reference library or inside a
    published snapshot. The default invocation only returns a move plan.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$CommandsDirectory,
    [string]$AndroidListPath,
    [string]$CommonListPath,
    [switch]$Execute
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Generation.psm1') -WarningAction SilentlyContinue
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Json.psm1')
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Categories.psm1')
$root = Get-Item -LiteralPath (Resolve-Path -LiteralPath $CommandsDirectory).Path -Force
if (!$root.PSIsContainer -or ($root.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw 'CommandsDirectory must be a real directory.'
}
if ($root.Name -ceq 'commands' -and (Test-Path -LiteralPath (Join-Path $root.Parent.FullName 'diffs.json'))) {
    throw 'Rebuild preview catalogs with Build-AdbHelpPreview.ps1. This mover accepts published command folders.'
}
if (!$AndroidListPath) { $AndroidListPath = Join-Path $PSScriptRoot '../config/AndroidCommands.json' }
if (!$CommonListPath) { $CommonListPath = Join-Path $PSScriptRoot '../config/CommonAndroidCommands.json' }
$categories = Read-AdbHelpCategories -AndroidListPath $AndroidListPath -CommonListPath $CommonListPath

$prefix = $root.FullName + [IO.Path]::DirectorySeparatorChar
$locations = 'android', 'android/common', 'android/specialized', 'other'
foreach ($category in $locations) {
    $directory = Join-Path $root.FullName $category
    if (!(Test-Path -LiteralPath $directory)) { continue }
    $item = Get-Item -LiteralPath $directory -Force
    if (!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Invalid category directory: $directory"
    }
}
$families = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$moves = @(foreach ($category in $locations) {
    $directory = Join-Path $root.FullName $category
    if (!(Test-Path -LiteralPath $directory)) { continue }
    foreach ($family in (Get-ChildItem -LiteralPath $directory -Directory -Force | Sort-Object Name -CaseSensitive)) {
        if ($category -ceq 'android' -and $family.Name -cin @('common','specialized')) { continue }
        $name = ($family.Name -creplace '^shell ', '') -creplace '~2E~$', '.'
        if ($name.StartsWith('~') -and $family.Name -ceq (ConvertTo-AdbHelpCatalogFolder $name.Substring(1))) {
            $name = $name.Substring(1)
        }
        if ($name -cnotmatch '^[A-Za-z0-9_][A-Za-z0-9_.-]*$') { continue }
        $command = "shell $name"
        if (!$families.Add($command)) { throw "Duplicate command family: $command" }
        $target = Get-AdbHelpCategory $command $categories
        if ($target -ceq $category) { continue }
        $destination = [IO.Path]::GetFullPath((Join-Path $root.FullName "$target/$($family.Name)"))
        if (!$family.FullName.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -or
            !$destination.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -or
            ($family.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Unsafe family path: $($family.FullName)"
        }
        if (Test-Path -LiteralPath $destination) { throw "Destination already exists: $destination" }
        [pscustomobject]@{ command=$command; folder=$family.Name; from=$category; to=$target; source=$family.FullName; destination=$destination }
    }
})
if (!$moves.Count) { return }

$manifestPath = Join-Path $root.Parent.FullName 'manifest.json'
$receiptPath = Join-Path $root.Parent.FullName 'completed.json'
$managed = $root.Name -ceq 'commands' -and (Test-Path -LiteralPath $manifestPath)
if ($managed) {
    foreach ($file in @($manifestPath, $receiptPath)) {
        $item = Get-Item -LiteralPath $file -Force
        if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Invalid publication metadata file: $file"
        }
    }
    $manifestText = [IO.File]::ReadAllText($manifestPath)
    $manifest = $manifestText | ConvertFrom-AdbJson
    $receiptText = [IO.File]::ReadAllText($receiptPath)
    $receipt = $receiptText | ConvertFrom-AdbJson
    if ($manifest.schemaVersion -ne 1 -or $receipt.cacheKey -cne $manifest.cacheKey -or
        $receipt.manifestHash -ine (Get-FileHash -LiteralPath $manifestPath).Hash) {
        throw 'The publication manifest or completion receipt failed verification.'
    }
    foreach ($move in $moves) {
        $oldPrefix = "commands/$($move.from)/$($move.folder)/"
        $newPrefix = "commands/$($move.to)/$($move.folder)/"
        $groups = @((@($manifest.groups) + @($manifest.commandLists | Where-Object { $_ })) |
            Where-Object { $_.path.StartsWith($oldPrefix,[StringComparison]::Ordinal) })
        if (!$groups.Count) { throw "Published family is missing from the manifest: $($move.command)" }
        foreach ($group in $groups) {
            $page = [IO.Path]::GetFullPath((Join-Path $root.Parent.FullName $group.path))
            if (!$page.StartsWith($move.source + [IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase) -or
                (Get-FileHash -LiteralPath $page).Hash -ine $group.documentHash) {
                throw "Invalid published page: $page"
            }
            $group.path = $newPrefix + $group.path.Substring($oldPrefix.Length)
        }
    }
}

if (!$Execute -or !$PSCmdlet.ShouldProcess($root.FullName, "Move $($moves.Count) command families")) {
    $moves
    return
}

$completed = [Collections.Generic.List[object]]::new()
$manifestWritten = $false
$receiptWritten = $false
try {
    foreach ($move in $moves) {
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent $move.destination))
        [IO.Directory]::Move($move.source, $move.destination)
        $completed.Add($move)
    }
    if ($managed) {
        Write-AdbGenerationJson -Path $manifestPath -Value $manifest
        $manifestWritten = $true
        $receipt.manifestHash = (Get-FileHash -LiteralPath $manifestPath).Hash
        Write-AdbGenerationJson -Path $receiptPath -Value $receipt
        $receiptWritten = $true
    }
} catch {
    for ($i = $completed.Count - 1; $i -ge 0; $i--) {
        [IO.Directory]::Move($completed[$i].destination, $completed[$i].source)
    }
    if ($manifestWritten) { Write-AdbGenerationText -Path $manifestPath -Text $manifestText }
    if ($receiptWritten) { Write-AdbGenerationText -Path $receiptPath -Text $receiptText }
    throw
}
$moves
