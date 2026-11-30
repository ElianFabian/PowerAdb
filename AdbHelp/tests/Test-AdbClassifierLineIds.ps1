#Requires -Version 5.1
[CmdletBinding()]
param([switch]$FormatOnly)

$ErrorActionPreference = 'Stop'
$scripts = Join-Path $PSScriptRoot '../scripts'
Import-Module (Join-Path $scripts 'AdbHelp.ClassifierLineIds.psm1')
Import-Module (Join-Path $scripts 'AdbHelp.Json.psm1')

$schema = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '../schemas/AdbHelpClassifierResponse.schema.json')) | ConvertFrom-AdbJson
$prompt = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '../docs/AdbHelpClassifierPrompt.md'))
$diffId = 'b' * 64
$originalId = 'a' * 64
$hunk = "@@ -1,2 +1,3 @@`n-old option`n+--new-option`n child --help`n+--new-option`n"
$request = [ordered]@{
    requestId = $originalId
    instructions = $prompt
    responseSchema = $schema
    diffs = @([ordered]@{ diffId = $diffId; hunks = $hunk })
}
$numberedJson = ConvertTo-AdbNumberedRequest (ConvertTo-AdbCompactJson $request)
$numbered = ConvertFrom-AdbJson $numberedJson
$expected = "1|H|@@ -1,2 +1,3 @@`n2|D|-old option`n3|A|+--new-option`n4|C| child --help`n5|A|+--new-option`n6|H|"
if ($numbered.diffs[0].hunks -cne $expected) { throw 'The hunk markers did not preserve the original lines and positions.' }
if ($FormatOnly) { $numbered.requestId; return }

$root = Join-Path ([IO.Path]::GetTempPath()) ('PowerAdb-line-ids-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($root)
$requestPath = Join-Path $root 'request.json'
$replyPath = Join-Path $root 'reply.json'
$reply = [ordered]@{
    requestId = $numbered.requestId
    classifications = @([ordered]@{
        diffId = $diffId; label = 'DIFFERENT-FEATURE_UPDATED'; needsReview = $false
        evidence = 'The documented switch changed.'; evidenceLineIds = @(2, 3, 5)
    })
    subcommandsWithHelp = @([ordered]@{
        diffId = $diffId; apiLevel = '34'; name = 'child'; helpArguments = @('child', '--help'); evidenceLineId = 4
    })
}
try {
    [IO.File]::WriteAllText($requestPath, $numberedJson)
    [IO.File]::WriteAllText($replyPath, (ConvertTo-AdbCompactJson $reply))
    $resolved = ConvertFrom-AdbNumberedReply $requestPath $replyPath $originalId | ConvertFrom-AdbJson
    if ($resolved.requestId -cne $originalId -or
        ($resolved.classifications[0].evidenceLines -join "`n") -cne "-old option`n+--new-option" -or
        $resolved.subcommandsWithHelp[0].evidenceLine -cne ' child --help') {
        throw 'A valid reply did not resolve to the exact original lines.'
    }

    foreach ($id in @(1, 4)) {
        $reply.classifications[0].evidenceLineIds = @($id)
        [IO.File]::WriteAllText($replyPath, (ConvertTo-AdbCompactJson $reply))
        try {
            ConvertFrom-AdbNumberedReply $requestPath $replyPath $originalId | Out-Null
            throw "Classification accepted ineligible line $id."
        } catch {
            if ($_.Exception.Message -notlike "Line ID $id does not cite a changed line*") { throw }
        }
    }

    $numbered.diffs[0].hunks = $expected -creplace '(?m)^(\d+\|)[ADCH]\|', '$1'
    [IO.File]::WriteAllText($requestPath, (ConvertTo-AdbCompactJson $numbered))
    $reply.classifications[0].evidenceLineIds = @(3)
    [IO.File]::WriteAllText($replyPath, (ConvertTo-AdbCompactJson $reply))
    $legacy = ConvertFrom-AdbNumberedReply $requestPath $replyPath $originalId | ConvertFrom-AdbJson
    if ($legacy.classifications[0].evidenceLines[0] -cne '+--new-option') { throw 'A legacy numeric citation no longer resolves.' }
} finally {
    [IO.File]::Delete($requestPath)
    [IO.File]::Delete($replyPath)
    [IO.Directory]::Delete($root)
}
'Five numbered citation checks passed.'
