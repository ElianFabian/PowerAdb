#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$PreviewDirectory,
    [string]$OutputDirectory = (Join-Path $PSScriptRoot '../commands/specs/intent')
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Generation.psm1') -WarningAction SilentlyContinue
$index = Get-Content -LiteralPath (Join-Path $PreviewDirectory 'index.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ($index.schemaVersion -ne 1) { throw 'Unsupported help preview schema.' }

function ConvertTo-IntentApi([string]$ApiLevel) {
    if ($ApiLevel -cnotmatch '^\d+(\.\d+)?$') { throw "Invalid API level: $ApiLevel" }
    [version]($ApiLevel -replace '^(\d+)$', '$1.0')
}

$observedApis = @($index.observations.apiLevel | ForEach-Object { ConvertTo-IntentApi $_ } |
    Where-Object Major -ne 20 | Sort-Object -Unique)
$nextApi = @{}
for ($i = 1; $i -lt $observedApis.Count; $i++) {
    $nextApi[$observedApis[$i - 1]] = $observedApis[$i]
}
$byApi = @{}
$section = '(?ms)^(?<spec>[ \t]*<INTENT> specifications include these flags and arguments:[ \t]*\n.*?^[ \t]*\[<URI> \| <PACKAGE> \| <COMPONENT>\][ \t]*(?=\n|\z))'
foreach ($row in $index.observations) {
    if ($row.command -cne 'shell am' -or $row.access -cne 'shell' -or $row.status -cnotin @('VALID','VALID_WITH_DIAGNOSTICS')) { continue }
    $api = ConvertTo-IntentApi $row.apiLevel
    if ($api.Major -eq 20) { continue }
    $text = [IO.File]::ReadAllText($row.document)
    if ((Get-AdbGenerationHash $text) -cne $row.documentHash) { throw "Invalid help document for API $api." }
    $text = $text -replace '\r+\n|\r', "`n"
    $headings = [regex]::Matches($text, '(?m)^[ \t]*<INTENT> specifications include these flags and arguments:[ \t]*$')
    $sections = [regex]::Matches($text, $section)
    if ($headings.Count -ne 1 -or $sections.Count -ne 1) {
        throw "Expected one complete Intent specification in shell am help for API $api."
    }
    $spec = $sections[0].Groups['spec'].Value + "`n"
    if ($byApi.ContainsKey($api) -and $byApi[$api].text -cne $spec) {
        throw "Conflicting Intent specifications for API $api."
    }
    $byApi[$api] = @{ api = $row.apiLevel; text = $spec }
}
if (!$byApi.Count) { throw 'The verified preview has no standard-shell am help.' }

$groups = [Collections.Generic.List[object]]::new()
$previous = $null
foreach ($api in ($byApi.Keys | Sort-Object)) {
    $row = $byApi[$api]
    $consecutive = $previous -and $nextApi[$previous] -eq $api -and (
        ($api.Major -eq $previous.Major -and $api.Minor -eq ($previous.Minor + 1)) -or
        ($api.Major -eq ($previous.Major + 1) -and $api.Minor -eq 0) -or
        ($previous -eq [version]'19.0' -and $api -eq [version]'21.0')
    )
    if ($consecutive -and $groups[-1].text -ceq $row.text) {
        $groups[-1].last = $row.api
    } else {
        $groups.Add(@{ first = $row.api; last = $row.api; text = $row.text })
    }
    $previous = $api
}

$output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
$pages = [ordered]@{}
foreach ($group in $groups) {
    $range = if ($group.first -ceq $group.last) { $group.first } else { "$($group.first)-$($group.last)" }
    $pages["intent $range.txt"] = $group.text
}
if (Test-Path -LiteralPath $output -PathType Container) {
    $stale = @(Get-ChildItem -LiteralPath $output -File -Filter 'intent *.txt' | Where-Object { !$pages.Contains($_.Name) })
    if ($stale.Count) { throw "The destination contains superseded Intent ranges. Use a fresh directory or move these files: $($stale.Name -join ', ')" }
}
foreach ($page in $pages.GetEnumerator()) {
    $path = Join-Path $output $page.Key
    if (!(Test-Path -LiteralPath $path -PathType Leaf) -or [IO.File]::ReadAllText($path) -cne $page.Value) {
        Write-AdbGenerationText -Path $path -Text $page.Value
    }
}
[pscustomobject]@{ apiLevels = $byApi.Count; pages = $pages.Count; outputDirectory = $output }
