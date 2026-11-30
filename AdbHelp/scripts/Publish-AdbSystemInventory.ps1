#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string[]]$SourceRoot,
    [Parameter(Mandatory)][string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Generation.psm1') -WarningAction SilentlyContinue

function ConvertTo-InventoryVersion([string]$Api) {
    if ($Api.Contains('.')) { return [version]$Api }
    [version]"$Api.0"
}

function Test-InventoryAdjacent([version]$Before, [version]$After) {
    if ($Before -eq [version]'19.0' -and $After -eq [version]'21.0') { return $true }
    if ($Before.Major -eq $After.Major) { return $After.Minor -eq ($Before.Minor + 1) }
    if ($Before -in @([version]'36.0', [version]'37.0')) { return $false }
    $After.Major -eq ($Before.Major + 1) -and $After.Minor -eq 0
}

$rows = @(foreach ($root in ($SourceRoot | Select-Object -Unique)) {
    $raw = Join-Path $root '.raw-adb-help'
    foreach ($apiDirectory in Get-ChildItem -LiteralPath $raw -Directory) {
        if ($apiDirectory.Name -cnotmatch '^\d+(?:\.\d+)?$') { continue }
        foreach ($name in @('bin', 'xbin')) {
            $path = Join-Path $apiDirectory.FullName "captures/typed-inventory-$name.json"
            if (!(Test-Path -LiteralPath $path -PathType Leaf)) { continue }
            $item = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            $capture = $item.capture
            if ($item.apiLevel -cne $apiDirectory.Name -or $item.directory -cne "/system/$name" -or
                !$item.buildFingerprint -or !$item.avdName -or $capture.stopReason -cne 'COMPLETED' -or
                $capture.exitCode -ne 0 -or $capture.timedOut -or $capture.incomplete -or $capture.localError -or
                !$capture.inventory.complete) { throw "Invalid complete inventory: $path" }
            $lines = @($capture.output -split '\r\n|\n|\r' | Where-Object { $_ })
            if (!$lines.Count -or $lines[0] -cnotin @('PRESENT','ABSENT') -or
                $lines[0] -cne $capture.inventory.state -or
                ($lines[0] -ceq 'ABSENT' -and ($name -ceq 'bin' -or $lines.Count -ne 1))) {
                throw "Invalid inventory directory state: $path"
            }
            $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            $names = @(foreach ($line in ($lines | Select-Object -Skip 1)) {
                if ($line -cnotmatch '^(D|N):([a-zA-Z0-9_.+-]+|\[)$') { throw "Invalid inventory line in $path" }
                $entryType = $Matches[1]
                if ($entryType -ceq 'N' -and $seen.Add($Matches[2])) { $Matches[2] }
            })
            $text = if ($lines[0] -ceq 'ABSENT') { "# /system/$name is absent`n" }
                elseif ($names.Count) { ($names -join "`n") + "`n" } else { '' }
            [pscustomobject]@{ name=$name; api=$item.apiLevel; version=(ConvertTo-InventoryVersion $item.apiLevel); text=$text }
        }
    }
})
if (!$rows.Count) { throw 'No typed inventories found. Collect them with Export-RawAdbData.ps1 -InventoryOnly.' }

$published = @(foreach ($directory in ($rows | Group-Object name)) {
    $group = $null
    foreach ($slot in ($directory.Group | Group-Object version | Sort-Object { [version]$_.Name })) {
        $first = $slot.Group[0]
        if (@($slot.Group | Where-Object { $_.text -cne $first.text }).Count) {
            throw "Conflicting $($directory.Name) inventories for API $($first.api). Select one image per API."
        }
        if ($group -and $first.text -ceq $group.text -and (Test-InventoryAdjacent $group.lastVersion $first.version)) {
            $group.last = $first.api
            $group.lastVersion = $first.version
        } else {
            $group = [pscustomobject]@{ name=$directory.Name; first=$first.api; last=$first.api; lastVersion=$first.version; text=$first.text }
            $group
        }
    }
})
$outputs = @(foreach ($group in $published) {
    $range = if ($group.first -ceq $group.last) { $group.first } else { "$($group.first)-$($group.last)" }
    [pscustomobject]@{ path=(Join-Path $OutputDirectory "!$($group.name) $range.txt"); text=$group.text }
})
$paths = @($outputs.path | ForEach-Object { Split-Path $_ -Leaf })
if (Test-Path -LiteralPath $OutputDirectory) {
    $stale = @(Get-ChildItem -LiteralPath $OutputDirectory -File | Where-Object {
        $_.Name -cmatch '^!(bin|xbin) \d+(?:\.\d+)?(?:-\d+(?:\.\d+)?)?\.txt$' -and $_.Name -cnotin $paths
    })
    if ($stale.Count) { throw 'Use an empty output directory when the selected inventory ranges change.' }
}
foreach ($output in $outputs) {
    Write-AdbGenerationText -Path $output.path -Text $output.text
    $output.path
}
