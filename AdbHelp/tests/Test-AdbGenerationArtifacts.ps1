#Requires -Version 5.1
# Validate saved artifacts and provenance without invoking device tools.
[CmdletBinding()]
param([string]$Root,[string[]]$NativeRunId=@(),[string]$ReportPath)
$ErrorActionPreference='Stop'
$helpRoot = Split-Path -Parent $PSScriptRoot
if(-not $Root){$Root=$helpRoot}
Import-Module (Join-Path $helpRoot 'scripts/AdbHelp.Generation.psm1') -Force
$rulesHash=Get-AdbGenerationHash ([IO.File]::ReadAllText((Join-Path $helpRoot 'config/AdbGenerationRules.json')))
$module=Get-Module AdbHelp.Generation
$generatorHash=& $module { Get-GenerationImplementationHash }
$baseline=Get-Content (Join-Path $Root 'metadata/sampling-baseline-2026-11-12.json') -Raw -Encoding UTF8|ConvertFrom-Json
$previous=@{}
foreach($item in $baseline.cases){$previous["$($item.apiLevel)|$($item.command)"]=$item}
$events=New-Object 'System.Collections.Generic.List[object]'
foreach($run in $NativeRunId){
    $api=$null
    foreach($line in [IO.File]::ReadAllLines((Join-Path $Root ".raw-adb-help/runs/$run/events.jsonl"))){
        $event=$line|ConvertFrom-Json
        if($event.event -in @('AVD_STARTING','AVD_ATTACHED')){$api=[string]$event.data.api}
        if($event.event -eq 'PROBE_COMPLETED'){$events.Add([pscustomobject]@{api=$api;run=$run;data=$event.data})}
    }
}
$cases=@();$captureCount=0;$documentCount=0;$matched=0;$metadata=@{}
foreach($api in @('19','24','35')){
    $meta = Read-AdbApiMetadata (Join-Path $Root "metadata/api-$api.json")
    $metadata[$api]=$meta
    foreach($property in $meta.commands.PSObject.Properties){
        $key=$property.Name;$entry=$property.Value;$attempts=@()
        foreach($ref in $entry.captures){
            $path=Join-Path $Root ".raw-adb-help/$api/$($ref.path)"
            $text=[IO.File]::ReadAllText($path)
            if((Get-AdbGenerationHash $text) -ne $ref.hash){throw "Capture hash mismatch: $api $key"}
            $attempt=$text|ConvertFrom-Json;$attempts+=$attempt;$captureCount++
            if($NativeRunId.Count){
                $source=@($events|Where-Object {$_.api -eq $api -and ($_.data.arguments -join [char]0) -ceq ($attempt.arguments -join [char]0) -and $_.data.output -ceq $attempt.capture.output -and $_.data.localError -ceq $attempt.capture.localError -and $_.data.durationMs -eq $attempt.capture.durationMs})
                if(-not $source.Count){throw "No logged native source: $api $key"};$matched++
            }
        }
        $terminal=$entry.status -in @('VALID','VALID_WITH_DIAGNOSTICS','VALID_NO_HELP','NOT_FOUND','LISTED_NOT_FOUND','MISSING_IMPLEMENTATION','REGISTERED_NO_OUTPUT')
        $cached=Test-AdbGenerationCache -Root $Root -ApiLevel $api -CommandKey $key -AvdName $entry.avdName -BuildFingerprint $entry.buildFingerprint -RulesHash $rulesHash
        $currentCache=$terminal -and $entry.rulesHash -ceq $rulesHash -and $entry.generatorHash -ceq $generatorHash
        if($cached -ne $currentCache){throw "Unexpected complete-cache validity: $api $key"}
        if($entry.status -eq 'LISTED_NOT_FOUND' -and $NativeRunId.Count){
            $proof=Get-Content (Join-Path $Root ".raw-adb-help/$api/$($entry.listingEvidence.capturePath)") -Raw -Encoding UTF8|ConvertFrom-Json
            $capture=$proof.capture
            $matches=@($events|Where-Object {$_.api -eq $api -and ($_.data.arguments -join [char]0) -ceq ($capture.arguments -join [char]0) -and $_.data.output -ceq $capture.output -and $_.data.localError -ceq $capture.localError -and $_.data.durationMs -eq $capture.durationMs -and $_.data.exitCode -eq $capture.exitCode})
            if(-not $matches.Count){throw "No logged native inventory source: $api $key"}
        }
        $bytes=@()
        if($null -ne $entry.document){
            $path=Join-Path $Root ".raw-adb-help/$api/$($entry.document)"
            $bytes=[IO.File]::ReadAllBytes($path);$text=[IO.File]::ReadAllText($path);$documentCount++
            if((Get-AdbGenerationHash $text) -ne $entry.documentHash){throw "Document hash mismatch: $api $key"}
            if($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191){throw "Unexpected BOM: $api $key"}
            if($entry.status -in @('VALID','VALID_WITH_DIAGNOSTICS')){
                if(-not $text.Length -or $text.Contains([char]13) -or $text.Contains([char]27) -or -not $text.EndsWith("`n") -or $text.EndsWith("`n`n")){throw "Document format: $api $key"}
                $selected=$attempts[$entry.selectedAttempt]
                if($selected.capture.incomplete -or $selected.capture.timedOut){throw "Accepted incomplete help: $api $key"}
                $original=(@($selected.capture.output,$selected.capture.localError)|Where-Object {$_.Length -gt 0})-join "`n"
                $original=($original -replace '\r+\n',"`n").Replace("`r","`n")
                $lines=@($original -split "`n")
                if($key -in @('shell dexdump','shell dexlist')){
                    $lines=@($lines|ForEach-Object {$_ -replace '^\d{2}-\d{2}[ \t]+\d{2}:\d{2}:\d{2}\.\d+[ \t]+\d+[ \t]+\d+[ \t]+[VDIWEF][ \t]+(?:dexdump|dexlist)[ \t]*:[ \t]+\w+\.(?:cc|cpp|c):\d+[ \t]?',''})
                }
                $removed=@{}
                foreach($d in $selected.assessment.diagnostics){
                    if($d.line -gt 0 -and $lines[$d.line-1] -cne $d.text){throw "Diagnostic source mismatch: $api $key"}
                    if($d.removed){$removed[[int]$d.line-1]=$true}
                }
                $expected=@(for($i=0;$i -lt $lines.Count;$i++){if(-not $removed.ContainsKey($i) -and $lines[$i] -match '\S'){$lines[$i].TrimEnd()}})
                $actual=@($text -split "`n"|Where-Object {$_ -match '\S'})
                if(($expected -join "`n") -cne ($actual -join "`n")){throw "Unexplained content change: $api $key"}
            }elseif($bytes.Length){throw "Nonempty terminal no-help document: $api $key"}
        }elseif($terminal){throw "Missing terminal document: $api $key"}
        $old=$previous["$api|$key"]
        $wasHelp=$null -ne $old -and $old.documentBytes -gt 0
        $hits=@($attempts|Where-Object {$_.capture.PSObject.Properties['cacheHit'] -and $_.capture.cacheHit}).Count
        $cases+=[pscustomobject]@{apiLevel=$api;command=$key;status=$entry.status;document=$entry.document;documentBytes=$bytes.Length;documentHash=$entry.documentHash;
            helpSwitch=$entry.helpSwitch;knownHelpBefore=$wasHelp;source='VALIDATED';probeCacheHits=$hits;probesExecuted=$attempts.Count-$hits;cacheReusable=$cached;
            captureCount=$attempts.Count;captureReferences=$entry.captures;existedBefore=$null -ne $old}
    }
}
$lost=@($cases|Where-Object {$_.knownHelpBefore -and $_.documentBytes -eq 0})
if($lost.Count){throw ('Previously known help lost: '+($lost.command -join ', '))}
$index=Get-Content (Join-Path $Root 'metadata/subcommand-review.json') -Raw -Encoding UTF8|ConvertFrom-Json
foreach($pending in $index.pending){
    $entry=$metadata[[string]$pending.apiLevel].commands.($pending.command)
    $candidate=@($entry.candidates|Where-Object id -eq $pending.candidateId)
    if($candidate.Count -ne 1 -or -not $candidate[0].helpEligible -or $candidate[0].reviewStatus -ne 'PENDING'){throw 'Invalid pending observation.'}
    $candidate=$candidate[0]
    $capture=Get-Content (Join-Path $Root ".raw-adb-help/$($pending.apiLevel)/$($candidate.capturePath)") -Raw -Encoding UTF8|ConvertFrom-Json
    if(($candidate.source -eq 'LIST') -ne ($null -eq $capture.helpSwitch)){throw "Wrong capture role: $($candidate.id)"}
    $source=if($candidate.source -eq 'HELP'){$capture.assessment.normalizedText}else{$capture.capture.output}
    if((Get-AdbGenerationHash $source) -ne $candidate.sourceHash){throw "Candidate source hash: $($candidate.id)"}
    $lines=@(($source -replace '\r+\n',"`n").Replace("`r","`n") -split "`n")
    if($lines[[int]$candidate.line-1] -cne $candidate.evidence){throw "Candidate evidence line: $($candidate.id)"}
}
$summary=Get-AdbGenerationSummary -Cases $cases
$summary|Add-Member -NotePropertyName validation -NotePropertyValue ([pscustomobject]@{caseCount=$cases.Count;captureCount=$captureCount;documentCount=$documentCount;loggedCaptureMatches=$matched;pendingCandidatesChecked=$index.pending.Count;baselineHelp=$baseline.helpDocuments;lostKnownHelp=$lost.Count;newHelp=@($cases|Where-Object {-not $_.knownHelpBefore -and $_.documentBytes -gt 0});nativeRuns=$NativeRunId})
if($ReportPath){Write-AdbGenerationJson -Path $ReportPath -Value $summary}
$summary
