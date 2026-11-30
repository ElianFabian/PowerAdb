#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string[]]$SourceRoot,
    [Parameter(Mandatory)][string]$OutputDirectory,
    [switch]$DataOnly
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Generation.psm1') -WarningAction SilentlyContinue
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.DeterministicDiff.psm1')
Import-Module (Join-Path $PSScriptRoot 'AdbHelp.Categories.psm1')

function Read-VerifiedArtifact {
    param([string]$Directory, [string]$RelativePath, [string]$Hash)
    if (-not $RelativePath -or $Hash -notmatch '^[a-f0-9]{64}$') { throw "Missing file reference or hash in $Directory" }
    $prefix = [IO.Path]::GetFullPath($Directory) + [IO.Path]::DirectorySeparatorChar
    $path = [IO.Path]::GetFullPath((Join-Path $Directory $RelativePath))
    if (-not $path.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { throw "Artifact outside its API directory: $path" }
    $text = [IO.File]::ReadAllText($path)
    if ((Get-AdbGenerationHash $text) -cne $Hash) { throw "Artifact hash mismatch: $path" }
    [pscustomobject]@{ path = $path; text = $text }
}

function Add-Observation {
    param($Observation)
    $key = @($Observation.command,$Observation.apiLevel,$Observation.buildFingerprint,$Observation.access) -join [char]0
    if (-not $observations.ContainsKey($key)) {
        $observations.Add($key, $Observation)
        return
    }
    $previous = $observations[$key]
    foreach ($field in 'status','hasHelp','helpSwitch','documentHash') {
        if ($previous.$field -cne $Observation.$field -or ($null -eq $previous.$field) -ne ($null -eq $Observation.$field)) {
            throw "Conflicting $field for $($Observation.command) on API $($Observation.apiLevel) ($($Observation.access))."
        }
    }
    $previous.sources += $Observation.sources
    if ($Observation.helpChannel -and !$previous.helpChannel) {
        $previous | Add-Member -NotePropertyName helpChannel -NotePropertyValue $Observation.helpChannel
    }
    $script:duplicates++
}

function ConvertTo-PreviewApiVersion {
    param([string]$ApiLevel)
    if (-not $ApiLevel.Contains('.')) { $ApiLevel += '.0' }
    [version]$ApiLevel
}

function Write-HelpCatalogs {
    param($Rows, [string]$Output)
    $categories = Read-AdbHelpCategories

    $specialized = [string[]]@($categories.android | Where-Object { -not $categories.common.Contains($_) })
    [Array]::Sort($specialized, [StringComparer]::Ordinal)
    $specializedListPath = Join-Path $Output 'commands/android/SpecializedAndroidCommands.json'
    $specializedJson = ConvertTo-Json -InputObject $specialized
    Write-AdbGenerationText $specializedListPath ($specializedJson + "`n")

    $commonFamilies = [Collections.Generic.List[object]]::new()
    $catalogs = [ordered]@{
        android = [Collections.Generic.List[object]]::new()
        other = [Collections.Generic.List[object]]::new()
        emulator = [Collections.Generic.List[object]]::new()
    }
    foreach ($family in ($Rows | Group-Object -CaseSensitive command)) {
        if ($family.Name -cmatch '^emu(?: |$)') {
            $catalogs.emulator.Add($family)
            continue
        }
        $identity = [regex]::Match($family.Name, '^shell [^ ]+(?= |$)')
        if (-not $identity.Success) { continue }
        switch (Get-AdbHelpCategory $identity.Value $categories) {
            'android/common' { $commonFamilies.Add($family) }
            'android/specialized' { $catalogs.android.Add($family) }
            'other' { $catalogs.other.Add($family) }
        }
    }

    foreach ($category in $catalogs.Keys) {
        $catalogPath = Join-Path $Output "commands/$category/index.md"
        $catalogUri = [uri]::new($catalogPath)
        $title = switch ($category) {
            android { 'Android shell commands' }
            other { 'Other shell commands' }
            emulator { 'Emulator console commands' }
        }
        $lines = [Collections.Generic.List[string]]::new()
        $lines.AddRange([string[]]@("# $title", '', '[ADB help preview](../../preview.md)', ''))
        if ($category -eq 'emulator' -and $catalogs.emulator.Count -eq 0) {
            $lines.Add('This preview has no verified emulator console help captures.')
        }
        $sections = [ordered]@{ '' = $catalogs[$category] }
        if ($category -eq 'android') {
            $lines.Add('[Full list of specialized Android families](SpecializedAndroidCommands.json)')
            $lines.Add('')
            $sections = [ordered]@{
                'Common Android shell commands' = $commonFamilies
                'Specialized Android platform tools' = $catalogs.android
            }
        }
        foreach ($section in $sections.Keys) {
            $heading = '##'
            if ($section) {
                $lines.Add("## $section")
                $lines.Add('')
                $heading = '###'
            }
            foreach ($family in $sections[$section]) {
                $label = $family.Name -creplace '^shell ', ''
                $lines.Add(('{0} `{1}`' -f $heading, $label))
                $lines.Add('')
                foreach ($item in $family.Group) {
                    $label = "API $($item.apiLevel)"
                    if ($item.access -eq 'root') { $label += ' (root)' }
                    if ($item.hasHelp) {
                        $link = $catalogUri.MakeRelativeUri([uri]::new($item.document)).ToString()
                        $lines.Add("- [$label]($link)")
                    } else {
                        $lines.Add(('- {0} - `{1}`' -f $label, $item.status))
                    }
                }
                $lines.Add('')
            }
        }
        Write-AdbGenerationText $catalogPath (($lines -join "`n") + "`n")
    }
}

function Get-HelpReviewFinding {
    param([string]$Command, [string]$Text, $Attempt)
    if ($Command -cnotmatch '^shell (?<name>[a-zA-Z0-9_.-]+)$') { return }
    $name = $Matches.name
    $heading = [regex]::Match($Text, '(?im)^[ \t]*usage:[ \t]*(?:adb[ \t]+shell[ \t]+)?(?<name>[a-z0-9_?.-]+)(?=[ \t\r]|$)[^\r\n]*')
    if ($heading.Success -and $heading.Groups['name'].Value -cne $name) {
        [pscustomobject]@{ kind='USAGE_HEADING'; signature=$heading.Groups['name'].Value; excerpt=$heading.Value.Trim() }
    }
    $lastLine = ($Text.TrimEnd() -split '\r?\n')[-1]
    if ($Attempt.helpSwitch -ceq '' -and $null -ne $Attempt.helpSwitch -and
        $lastLine -cmatch "^$([regex]::Escape($name)): Needs? [0-9]+ arguments?\s*$") {
        [pscustomobject]@{ kind='ARGUMENT_DIAGNOSTIC'; signature=$lastLine.Trim(); excerpt=$lastLine.Trim()
            invocation=@($Attempt.arguments); clientExitCode=$Attempt.capture.exitCode }
    }
}

$observations = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
$reviewFindings = @{}
$legacyFiles = @()
$duplicates = 0
$captureCount = 0
$commandLists = [Collections.Generic.List[object]]::new()
$terminalEmpty = @('VALID_NO_HELP','REGISTERED_NO_OUTPUT','MISSING_IMPLEMENTATION','NOT_FOUND','LISTED_NOT_FOUND')
$helpStates = @('VALID','VALID_WITH_DIAGNOSTICS')
foreach ($source in @($SourceRoot | ForEach-Object { (Resolve-Path -LiteralPath $_).ProviderPath } | Select-Object -Unique)) {
    foreach ($file in Get-ChildItem -LiteralPath (Join-Path $source 'metadata') -Filter 'api-*.json' -File) {
        $metadata = Read-AdbApiMetadata $file.FullName
        if ($metadata.schemaVersion -ne 2) { $legacyFiles += $file.FullName; continue }
        $api = [string]$metadata.apiLevel
        if ($api -notmatch '^\d+(?:\.\d+)?$' -or $file.BaseName -cne "api-$api") { throw "Invalid API identity in $file" }
        $directory = Join-Path $source ".raw-adb-help/$api"
        foreach ($property in $metadata.commands.PSObject.Properties) {
            $entry = $property.Value
            $command = $property.Name
            $origin = [ordered]@{ metadata = $file.FullName; avd = $entry.avdName }
            if (-not $entry.buildFingerprint -or -not $entry.avdName -or $entry.rulesHash -notmatch '^[a-f0-9]{64}$' -or
                $entry.generatorHash -notmatch '^[a-f0-9]{64}$' -or
                $entry.status -notin ($helpStates + $terminalEmpty + @('EXECUTION_FAILED','UNRESOLVED','SKIPPED'))) { throw "Invalid observation for $api $command" }
            $attempts = @(foreach ($reference in $entry.captures) {
                $captureCount++
                $artifact = Read-VerifiedArtifact $directory $reference.path $reference.hash
                $attempt = $artifact.text | ConvertFrom-Json
                $capture = $attempt.capture
                if ($command -ceq 'shell cmd' -and ($attempt.arguments -join ' ') -ceq 'shell cmd -l' -and
                    !$capture.timedOut -and !$capture.incomplete -and $capture.stopReason -ceq 'COMPLETED' -and
                    $capture.exitCode -eq 0 -and !$capture.localError -and
                    $capture.output -cmatch '\ACurrently running services:[ \t]*[\r\n]+[ \t]+\S') {
                    $commandLists.Add([ordered]@{
                        command=$command; apiLevel=$api; buildFingerprint=$entry.buildFingerprint
                        capturePath=$artifact.path; captureHash=$reference.hash
                    })
                }
                $attempt
            })
            if ($entry.status -ne 'SKIPPED' -and -not $attempts.Count) { throw "Missing captures for $api $command" }
            if ($entry.status -eq 'LISTED_NOT_FOUND') {
                $evidence = $entry.listingEvidence
                $captureCount++
                $listing = (Read-VerifiedArtifact $directory $evidence.capturePath $evidence.captureHash).text | ConvertFrom-Json
                if ($listing.apiLevel -cne $api -or $listing.buildFingerprint -cne $entry.buildFingerprint) { throw "Inventory context mismatch for $api $command" }
            }
            if ($entry.status -eq 'REGISTERED_NO_OUTPUT') {
                $evidence = $entry.noOutputEvidence
                $captureCount++
                [void](Read-VerifiedArtifact $directory $evidence.capturePath $evidence.captureHash)
            }
            $hasHelp = $entry.status -in $helpStates
            $requiresDocument = $hasHelp -or $entry.status -in $terminalEmpty
            if ($requiresDocument -ne [bool]$entry.document -or $hasHelp -ne [bool]$entry.hasHelp) { throw "Document/state mismatch for $api $command" }
            $document = if ($entry.document) { Read-VerifiedArtifact $directory $entry.document $entry.documentHash }
            if ($hasHelp) {
                $selected = $entry.selectedAttempt
                if ($null -eq $selected -or $selected -lt 0 -or $selected -ge $attempts.Count -or -not $document.text.Length -or
                    $attempts[$selected].capture.incomplete -or $attempts[$selected].capture.timedOut -or
                    $attempts[$selected].assessment.normalizedText -cne $document.text -or $attempts[$selected].helpSwitch -cne $entry.helpSwitch) {
                    throw "Help differs from the selected capture for $api $command"
                }
            } elseif ($document -and $document.text.Length) { throw "Expected a zero-byte document for $api $command" }
            $observation = [pscustomobject]@{
                command=$command; apiLevel=$api; buildFingerprint=$entry.buildFingerprint; access='shell'; status=$entry.status
                hasHelp=$entry.hasHelp; helpSwitch=$entry.helpSwitch; document=$document.path; documentHash=$entry.documentHash; sources=@($origin)
            }
            if ($hasHelp -and $attempts[$selected].helpChannel -cin 'STDOUT','STDERR','LOGCAT') {
                $observation | Add-Member -NotePropertyName helpChannel -NotePropertyValue $attempts[$selected].helpChannel
            }
            Add-Observation $observation
            if ($hasHelp) {
                $findingKey = @($command,$api,$entry.buildFingerprint,'shell') -join [char]0
                if (-not $reviewFindings.ContainsKey($findingKey)) {
                    $reviewFindings[$findingKey] = @(Get-HelpReviewFinding $command $document.text $attempts[$selected])
                }
            }
            if ($entry.rootHelp -or $entry.requiresRoot) {
                $root = $entry.rootHelp
                if ($root.uid -ne 0 -or -not $entry.requiresRoot -or $entry.status -ne 'EXECUTION_FAILED') { throw "Invalid root context for $api $command" }
                $rootDoc = Read-VerifiedArtifact $directory $root.document $root.documentHash
                $denied = (Read-VerifiedArtifact $directory $root.deniedCapture.path $root.deniedCapture.hash).text | ConvertFrom-Json
                $privileged = (Read-VerifiedArtifact $directory $root.capture.path $root.capture.hash).text | ConvertFrom-Json
                $captureCount += 2
                if ($denied.assessment.diagnostics.kind -notcontains 'PERMISSION_DENIED' -or
                    ($denied.arguments -join [char]0) -cne ($privileged.arguments -join [char]0) -or
                    $privileged.capture.timedOut -or $privileged.capture.incomplete -or
                    $privileged.assessment.status -notin $helpStates -or -not $rootDoc.text.Length -or
                    $privileged.assessment.normalizedText -cne $rootDoc.text -or $privileged.helpSwitch -cne $root.helpSwitch) {
                    throw "Root evidence mismatch for $api $command"
                }
                $observation = [pscustomobject]@{
                    command=$command; apiLevel=$api; buildFingerprint=$entry.buildFingerprint; access='root'; status=$privileged.assessment.status
                    hasHelp=$true; helpSwitch=$root.helpSwitch; document=$rootDoc.path; documentHash=$root.documentHash; sources=@($origin)
                }
                if ($privileged.helpChannel -cin 'STDOUT','STDERR','LOGCAT') {
                    $observation | Add-Member -NotePropertyName helpChannel -NotePropertyValue $privileged.helpChannel
                }
                Add-Observation $observation
            }
        }
    }
}
if (-not $observations.Count) { throw 'No schema-2 observations were found.' }

$rows = @($observations.Values | Sort-Object -CaseSensitive command,access,@{Expression={ ConvertTo-PreviewApiVersion $_.apiLevel }},buildFingerprint)
$known = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../references/AdbHelpReviewEvidence.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ($known.schemaVersion -ne 1) { throw 'Unsupported review evidence schema.' }
$reviewGroups = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
$reviewIds = @{}
foreach ($row in $rows) {
    $key = @($row.command,$row.apiLevel,$row.buildFingerprint,$row.access) -join [char]0
    foreach ($finding in $reviewFindings[$key]) {
        $id = (Get-AdbGenerationHash "$($finding.kind)|$($finding.signature)").Substring(0,16)
        if (-not $reviewGroups.ContainsKey($id)) {
            $reviewGroups.Add($id,[pscustomobject]@{
                id=$id; kind=$finding.kind; signature=$finding.signature; status='VERIFIED'
                affected=[Collections.Generic.List[object]]::new()
            })
        }
        $group = $reviewGroups[$id]
        $match = $null
        if ($finding.kind -eq 'USAGE_HEADING') {
            $match = $known.usageHeadings | Where-Object {
                $_.command -ceq $row.command -and $_.apiLevel -ceq $row.apiLevel -and
                $_.buildFingerprint -ceq $row.buildFingerprint -and $_.heading -ceq $finding.signature
            } | Select-Object -First 1
        }
        $affected = [ordered]@{
            command=$row.command; apiLevel=$row.apiLevel; buildFingerprint=$row.buildFingerprint
            access=$row.access; excerpt=$finding.excerpt; documentHash=$row.documentHash
        }
        if ($finding.kind -eq 'ARGUMENT_DIAGNOSTIC') {
            $affected.invocation = $finding.invocation
            $affected.clientExitCode = $finding.clientExitCode
        }
        if ($match) {
            $affected.explanation = $match.explanation
            $affected.sourceUrl = $match.sourceUrl
        } else { $group.status = 'PENDING' }
        $group.affected.Add([pscustomobject]$affected)
        $reviewIds[$key] = @($reviewIds[$key] | Where-Object { $_ }) + $id
    }
}
$reviewRows = @($reviewGroups.Values | Sort-Object kind,signature)

$diffs = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
$identical = 0
$repeated = 0
$transitions = 0
$ambiguous = 0
$git = (Get-Command git -CommandType Application -TotalCount 1 -ErrorAction Stop).Source
foreach ($series in $rows | Group-Object -CaseSensitive command,access) {
    $previous = $null
    $slots = $series.Group | Group-Object apiLevel | Sort-Object { ConvertTo-PreviewApiVersion $_.Name }
    foreach ($slot in $slots) {
        if ($slot.Count -ne 1) { $ambiguous++; $previous = $null; continue }
        $current = $slot.Group[0]
        if ($previous) {
            if ($previous.hasHelp -and $current.hasHelp) {
                if ($previous.documentHash -ceq $current.documentHash) {
                    $identical++
                } else {
                    $key = @($current.command,$current.access,$previous.documentHash,$current.documentHash) -join [char]0
                    $previousKey = @($previous.command,$previous.apiLevel,$previous.buildFingerprint,$previous.access) -join [char]0
                    $currentKey = @($current.command,$current.apiLevel,$current.buildFingerprint,$current.access) -join [char]0
                    $pair = [pscustomobject]@{ fromApi=$previous.apiLevel; toApi=$current.apiLevel
                        observationIds=@((@($reviewIds[$previousKey]) + @($reviewIds[$currentKey])) | Where-Object { $_ } | Sort-Object -Unique) }
                    if ($diffs.ContainsKey($key)) {
                        $diffs[$key].comparisons += $pair
                        $repeated++
                    } else {
                        $lines = @(& $git -c core.autocrlf=false --no-pager diff --no-index --no-color --no-ext-diff --no-textconv -U3 -- $previous.document $current.document)
                        if ($LASTEXITCODE -ne 1) { throw "Git diff failed for $($current.command), API $($previous.apiLevel) to $($current.apiLevel)." }
                        $hunkStart = [array]::FindIndex([string[]]$lines, [Predicate[string]]{ param($line) $line.StartsWith('@@ ') })
                        if ($hunkStart -lt 0) { throw "No text hunks for $($current.command)." }
                        $hunks = ($lines[$hunkStart..($lines.Count - 1)] -join "`n") + "`n"
                        $diffs.Add($key,[pscustomobject]@{id=Get-AdbGenerationHash $key;command=$current.command;access=$current.access;comparisons=@($pair);apiHeader='';hunks=$hunks})
                    }
                }
            } elseif ($previous.status -cne $current.status) { $transitions++ }
        }
        $previous = $current
    }
}
$diffRows = @($diffs.Values | Sort-Object -CaseSensitive command,access,@{Expression={ $_.comparisons[0].fromApi }})
foreach ($diff in $diffRows) { $diff.apiHeader = Format-AdbHelpDiffApiHeader $diff.comparisons }
$stats = [ordered]@{
    shellCases=@($rows | Where-Object access -eq 'shell').Count
    shellHelp=@($rows | Where-Object { $_.access -eq 'shell' -and $_.hasHelp }).Count
    rootHelp=@($rows | Where-Object access -eq 'root').Count
    apiLevels=@($rows.apiLevel | Sort-Object -Unique).Count
    duplicateObservations=$duplicates; captureReferencesVerified=$captureCount; identicalComparisonsSkipped=$identical
    repeatedDiffsSkipped=$repeated; changedStatusComparisonsWithoutHelp=$transitions; multipleBuildSlotsSkipped=$ambiguous
    diffCount=$diffRows.Count
    reviewGroups=$reviewRows.Count
    pendingReviewGroups=@($reviewRows | Where-Object status -eq 'PENDING').Count
    diffCharacters=[long](($diffRows | ForEach-Object { $_.hunks.Length } | Measure-Object -Sum).Sum)
    diffUtf8Bytes=[long](($diffRows | ForEach-Object { [Text.Encoding]::UTF8.GetByteCount($_.hunks) } | Measure-Object -Sum).Sum)
}
$output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
Write-AdbGenerationJson (Join-Path $output 'index.json') ([ordered]@{
    schemaVersion=1;summary=$stats;legacyFilesExcluded=$legacyFiles;observations=$rows;commandLists=$commandLists.ToArray()
})
Write-AdbGenerationJson (Join-Path $output 'diffs.json') ([ordered]@{schemaVersion=2;summary=$stats;diffs=$diffRows;reviewObservations=$reviewRows})
if ($DataOnly) {
    [pscustomobject]$stats
    return
}
Write-HelpCatalogs $rows $output

$preview = @(
    '# ADB help preview'
    ''
    '- [Android commands](commands/android/index.md)'
    '- [Other commands](commands/other/index.md)'
    '- [Emulator console commands](commands/emulator/index.md)'
    ''
    'These selected observations show how the reference can represent syntax changes, aliases in native help, and privileged access. The API labels identify the observed images.'
)
foreach ($command in 'shell input','shell realpath','shell cmd wifi') {
    $levels = switch ($command) {
        'shell input' { '22','29','37.1' }
        'shell realpath' { '25','33','35' }
        'shell cmd wifi' { '25','29','37.1' }
    }
    $preview += @('', "## $command", '')
    $selected = $rows | Where-Object { $_.command -ceq $command -and $_.apiLevel -in $levels } |
        Sort-Object @{Expression={ ConvertTo-PreviewApiVersion $_.apiLevel }}, @{Expression={ $_.access -eq 'root' }}
    foreach ($row in $selected) {
        $label = if ($row.access -eq 'root') { 'Root required (UID 0)' } else { 'Standard ADB shell' }
        $preview += @("### API $($row.apiLevel) - $label", '')
        if ($row.hasHelp) {
            $help = [IO.File]::ReadAllText($row.document)
            $preview += @('````text', $help.TrimEnd([char]10), '````', '')
        } else {
            $description = switch ($row.status) {
                VALID_NO_HELP { 'The command ran. The evaluated invocations provided no built-in help.' }
                MISSING_IMPLEMENTATION { 'The service reported that it has no shell command implementation.' }
                EXECUTION_FAILED { if ($command -eq 'shell cmd wifi' -and $row.apiLevel -eq '29') { 'The standard shell was denied access to this command.' } else { 'The help probe failed.' } }
                default { $row.status }
            }
            $preview += @($description, '')
        }
    }
}
Write-AdbGenerationText (Join-Path $output 'preview.md') (($preview -join "`n") + "`n")
[pscustomobject]$stats
