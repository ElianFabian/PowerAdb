#Requires -Version 5.1

Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Generation.psm1') -WarningAction SilentlyContinue
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Json.psm1')

function ConvertTo-AdbNumberedRequest([string]$RequestJson) {
    $request = ConvertFrom-AdbJson $RequestJson
    $request.Remove('requestId')
    $instructions = $request.instructions.Replace(
        'In `evidenceLines`, copy one to four exact changed hunk lines with their leading `+` or `-` and original whitespace.',
        'In `evidenceLineIds`, give one to four integer IDs of lines marked A (added) or D (deleted). Read the integer before the first `|` within that diff. Lines marked C (unchanged context) or H (headers and other metadata) are ineligible for classifications. IDs restart at 1 for each diff.').Replace(
        'and one exact `evidenceLine` with its Git hunk prefix and whitespace.',
        'and one integer `evidenceLineId` from a line marked A, D, or C in that diff. A supports the newer API, D the older API, and C either API. H is ineligible.')
    if ($instructions -ceq $request.instructions -or $instructions -match '`evidenceLines?`') {
        throw 'Unable to adapt the classifier prompt for numbered citations.'
    }
    $request.instructions = $instructions
    $classifications = $request.responseSchema.properties.classifications.items
    $classifications.required = @($classifications.required -creplace '^evidenceLines$', 'evidenceLineIds')
    $classifications.properties.evidenceLineIds = $classifications.properties.evidenceLines
    $classifications.properties.evidenceLineIds.items = [ordered]@{ type = 'integer'; minimum = 1 }
    $classifications.properties.Remove('evidenceLines')
    $children = $request.responseSchema.properties.subcommandsWithHelp.items
    $children.required = @($children.required -creplace '^evidenceLine$', 'evidenceLineId')
    $children.properties.evidenceLineId = [ordered]@{ type = 'integer'; minimum = 1 }
    $children.properties.Remove('evidenceLine')
    foreach ($diff in $request.diffs) {
        $lines = $diff.hunks -split '\r?\n'
        $diff.hunks = $(for ($i = 0; $i -lt $lines.Count; $i++) {
            $line = $lines[$i]
            $kind = switch -Regex ($line) {
                '^\+' { 'A'; break }
                '^-' { 'D'; break }
                '^ ' { 'C'; break }
                default { 'H' }
            }
            "$($i + 1)|$kind|$line"
        }) -join "`n"
    }
    $id = Get-AdbGenerationHash (ConvertTo-AdbCompactJson $request)
    ConvertTo-AdbCompactJson ([ordered]@{ requestId = $id } + $request)
}

function Resolve-AdbHunkLine($LinesByDiff, [string]$DiffId, [long]$LineId) {
    $lines = $LinesByDiff[$DiffId]
    if ($LineId -lt 1 -or $LineId -gt $lines.Count) { throw "Unknown line ID $LineId in diff $DiffId." }
    $line = $lines[$LineId - 1]
    $prefix = "$LineId|"
    if (!$line.StartsWith($prefix, [StringComparison]::Ordinal)) { throw "Malformed line ID $LineId in diff $DiffId." }
    # Stored numbered replays can still use the earlier ID-only format.
    $line.Substring($prefix.Length) -creplace '^[ADCH]\|', ''
}

function ConvertFrom-AdbNumberedReply([string]$NumberedRequestPath, [string]$NumberedReplyPath, [string]$RequestId) {
    $request = [IO.File]::ReadAllText($NumberedRequestPath) | ConvertFrom-AdbJson
    Assert-AdbClassifierSchema -RequestPath $NumberedRequestPath -ResponsePath $NumberedReplyPath -Schema $request.responseSchema
    $reply = [IO.File]::ReadAllText($NumberedReplyPath) | ConvertFrom-AdbJson
    if ($reply.requestId -cne $request.requestId) { throw 'Numbered reply request ID does not match.' }
    $linesByDiff = @{}
    foreach ($diff in $request.diffs) { $linesByDiff[$diff.diffId] = $diff.hunks -split '\r?\n' }

    foreach ($decision in $reply.classifications) {
        $citedLines = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $decision.evidenceLines = @(foreach ($id in $decision.evidenceLineIds) {
            $line = Resolve-AdbHunkLine $linesByDiff $decision.diffId $id
            if ($line -cnotmatch '^[+-]') { throw "Line ID $id does not cite a changed line in $($decision.diffId)." }
            # Distinct numbered positions can resolve to the same text in the replay schema.
            if ($citedLines.Add($line)) { $line }
        })
        $decision.Remove('evidenceLineIds')
    }
    foreach ($candidate in $reply.subcommandsWithHelp) {
        $candidate.evidenceLine = Resolve-AdbHunkLine $linesByDiff $candidate.diffId $candidate.evidenceLineId
        $candidate.Remove('evidenceLineId')
    }
    $reply.requestId = $RequestId
    ConvertTo-AdbCompactJson $reply
}

Export-ModuleMember -Function ConvertTo-AdbNumberedRequest, ConvertFrom-AdbNumberedReply
