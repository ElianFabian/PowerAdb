#Requires -Version 5.1
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$scripts = Join-Path $PSScriptRoot '../scripts'
Import-Module (Join-Path $scripts 'AdbHelp.Generation.psm1') -WarningAction SilentlyContinue
$workspace = Join-Path ([IO.Path]::GetTempPath()) "poweradb-api-ranges-$([guid]::NewGuid().ToString('N'))"
[void][IO.Directory]::CreateDirectory($workspace)
try {
    $helpText = "Usage: requestsync --help`n"
    $page = Join-Path $workspace 'help.txt'
    Write-AdbGenerationText -Path $page -Text $helpText
    Write-AdbGenerationJson -Path (Join-Path $workspace 'diffs.json') -Value @{ schemaVersion = 2; diffs = @() }
    $cases = @(
        @{ apis = @('36', '37.0'); groups = @('36', '37.0') },
        @{ apis = @('36', '36.1', '37.0'); groups = @('36,36.1,37.0') },
        @{ apis = @('19', '21'); groups = @('19,21') },
        @{ apis = @('37.0', '37.1', '38'); groups = @('37.0,37.1,38') },
        @{ apis = @('37.0', '38'); groups = @('37.0', '38') }
    )
    foreach ($case in $cases) {
        $observations = @(foreach ($api in $case.apis) {
            @{
                command = 'shell requestsync'; apiLevel = $api; access = 'shell'; status = 'VALID'
                hasHelp = $true; document = $page; documentHash = Get-AdbGenerationHash $helpText
            }
        })
        Write-AdbGenerationJson -Path (Join-Path $workspace 'index.json') -Value @{ schemaVersion = 1; observations = $observations }
        $stage = & (Join-Path $scripts 'Publish-AdbHelpPilot.ps1') -PreviewDirectory $workspace -Command 'shell requestsync' -OutputDirectory (Join-Path $workspace 'staged')
        $manifest = Get-Content -LiteralPath $stage.manifest -Raw -Encoding UTF8 | ConvertFrom-Json
        $actual = @($manifest.groups | ForEach-Object { $_.observations.apiLevel -join ',' })
        if (($actual -join '|') -cne ($case.groups -join '|')) {
            throw "Incorrect grouping for $($case.apis -join ', '): $($actual -join ' | ')"
        }
    }
    "$($cases.Count) API range checks passed."
} finally {
    $resolved = (Resolve-Path -LiteralPath $workspace).Path
    if ($resolved -ceq [IO.Path]::GetFullPath($workspace)) {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
