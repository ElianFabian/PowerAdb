#Requires -Version 5.1
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Json.psm1')

function Test-AdbReplayDiffMatch($Submitted, $Original) {
    if (!$Submitted -or !$Original) { return $false }
    $submittedPairs = ($Submitted.comparisons | ForEach-Object { "$($_.fromApi):$($_.toApi)" } | Sort-Object) -join ','
    $originalPairs = ($Original.comparisons | ForEach-Object { "$($_.fromApi):$($_.toApi)" } | Sort-Object) -join ','
    return ($Submitted.command -ceq $Original.command -and $Submitted.access -ceq $Original.access -and
        $Submitted.hunks -ceq $Original.hunks -and $submittedPairs -ceq $originalPairs)
}

function Get-AdbSharedReplay {
    param($Diffs, [string[]]$Command, [string]$Library = (Join-Path $PSScriptRoot '../cache/classifier'))
    $matching = @{}
    foreach ($diff in $Diffs) {
        if ($diff.command -cin $Command) { $matching[$diff.id] = $diff }
    }
    $decisions = @{}
    $conflicts = @{}
    $directories = [Collections.Generic.List[string]]::new()
    if ($matching.Count -and (Test-Path -LiteralPath $Library -PathType Container)) {
        $schema = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../schemas/AdbHelpClassifierResponse.schema.json') -Raw -Encoding UTF8 | ConvertFrom-AdbJson
        $labels = $schema.properties.classifications.items.properties.label.enum
        foreach ($dir in Get-ChildItem -LiteralPath $Library -Directory) {
            $requestPath = Join-Path $dir.FullName 'request.json'
            $responsePath = Join-Path $dir.FullName 'response.json'
            $request = Get-Content -LiteralPath $requestPath -Raw -Encoding UTF8 | ConvertFrom-AdbJson
            if ($request.role -ceq 'reviewer') { continue }
            $response = Get-Content -LiteralPath $responsePath -Raw -Encoding UTF8 | ConvertFrom-AdbJson
            $usedIds = @(@($response.classifications) + @($response.subcommandsWithHelp) |
                ForEach-Object diffId | Where-Object { $_ -and $matching.ContainsKey($_) } | Sort-Object -Unique)
            if (!$usedIds.Count) { continue }
            $submitted = @{}
            foreach ($diff in $request.diffs) { $submitted[$diff.diffId] = $diff }
            if (@($usedIds | Where-Object { !(Test-AdbReplayDiffMatch $submitted[$_] $matching[$_]) }).Count) { continue }
            if (@($response.classifications | Where-Object { $matching.ContainsKey($_.diffId) -and
                !$_.needsReview -and $_.label -cnotin $labels }).Count) { continue }
            & (Join-Path $PSScriptRoot 'Invoke-AdbHelpClassifier.ps1') -RequestPath $requestPath -ResponsePath $responsePath | Out-Null
            $directories.Add($dir.FullName)
            foreach ($decision in $response.classifications) {
                $id = $decision.diffId
                if (!$matching.ContainsKey($id) -or $decision.needsReview) { continue }
                if ($decisions.ContainsKey($id) -and $decisions[$id].label -cne $decision.label) { $conflicts[$id] = $true }
                $decisions[$id] = [pscustomobject]@{ label=$decision.label; evidence=$decision.evidence; source='replay' }
            }
        }
    }
    foreach ($id in $conflicts.Keys) { $decisions.Remove($id) }
    [pscustomobject]@{ directories=$directories.ToArray(); decisions=$decisions }
}

Export-ModuleMember -Function Test-AdbReplayDiffMatch, Get-AdbSharedReplay
