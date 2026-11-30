#Requires -Version 5.1

function Get-AdbHelpDeterministicDecision([string]$Hunks) {
    $banner = '^Toybox [0-9]+\.[0-9]+\.[0-9]+(?:-android)? multicall binary(?: \(see toybox --help\)|: https://landley\.net/toybox \(see toybox --help\)| \(see https://landley\.net/toybox\))$'
    $seenHunk = $false
    $changed = $false
    $bannerChanged = $false
    foreach ($line in ($Hunks -split '\r?\n')) {
        if ($line -cmatch '^@@ -[0-9]+(?:,[0-9]+)? \+[0-9]+(?:,[0-9]+)? @@(?: .*)?$') {
            $seenHunk = $true
            continue
        }
        if ($line.Length -eq 0) { continue }
        if (!$seenHunk) { return }
        $content = $line.Substring(1)
        if ($line[0] -eq ' ') {
            # Leave potentially helpful child invocation context available for model discovery.
            if ($content -cnotmatch $banner -and $content -match '\bhelp\b|(?<!\S)-h(?![\w-])') { return }
            continue
        }
        if ($line[0] -cnotin @('+', '-')) { return }
        $changed = $true
        if ($content -cmatch '^[ \t]*$') { continue }
        if ($content -cnotmatch $banner) { return }
        $bannerChanged = $true
    }
    if (!$changed) { return }
    if ($bannerChanged) {
        return [ordered]@{ label = 'SAME-MISCELLANEOUS'; evidence = 'Only the recognized Toybox version banner and blank lines change.' }
    }
    [ordered]@{ label = 'SAME-BLANK_SPACE'; evidence = 'The changed lines contain only horizontal whitespace.' }
}

function Format-AdbHelpDiffApiHeader($Comparisons) {
    ($Comparisons | ForEach-Object { "API $($_.fromApi) -> API $($_.toApi)" }) -join "`n"
}

Export-ModuleMember -Function Get-AdbHelpDeterministicDecision, Format-AdbHelpDiffApiHeader
