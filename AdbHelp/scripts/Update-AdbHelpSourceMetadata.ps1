#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Root,
    [switch]$Library
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.ExternalEvidence.psm1')
$sources = Read-AdbCommandSources
$directory = if ($Library) { $Root } else { Join-Path $Root 'metadata' }
$files = @(Get-ChildItem -LiteralPath $directory -Filter 'api-*.json' -File -Recurse:$Library |
    Where-Object Name -Match '^api-\d+(?:\.\d+)?\.json$')
if (!$files.Count) { throw "No per-API metadata found in $directory." }
foreach ($file in $files) {
    Update-AdbCommandSourceMetadata -Path $file.FullName -Sources $sources
}
