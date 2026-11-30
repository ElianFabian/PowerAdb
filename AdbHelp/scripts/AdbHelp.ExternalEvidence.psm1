function Get-AdbHelpExternalEvidenceKey {
    param([string]$Command, [string]$ApiLevel)

    if ($ApiLevel -notmatch '^\d+(\.\d+)?$') { throw "Invalid external evidence API level: $ApiLevel" }
    if (!$ApiLevel.Contains('.')) { $ApiLevel += '.0' }
    "$Command|$([version]$ApiLevel)"
}

function Read-AdbHelpExternalEvidence {
    param([string]$Path = (Join-Path $PSScriptRoot '../references/AdbHelpExternalEvidence.json'))

    $registry = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($registry.schemaVersion -ne 1 -or $registry.entries -isnot [array]) {
        throw 'Invalid external evidence registry.'
    }
    $index = [Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
    foreach ($entry in $registry.entries) {
        $source = $null
        if ($entry.command -isnot [string] -or $entry.command -cnotmatch '^shell \S+( \S+)*$' -or
            $entry.purpose -cnotin @('HELP_PROBE', 'FUNCTIONALITY_PROBE') -or
            $entry.apiLevels -isnot [array] -or !$entry.apiLevels.Count -or
            ![uri]::TryCreate($entry.sourceUrl, [UriKind]::Absolute, [ref]$source) -or $source.Scheme -ne 'https') {
            throw "Invalid external evidence entry for $($entry.command)."
        }
        $evidence = [pscustomobject]@{ purpose = $entry.purpose; sourceUrl = $entry.sourceUrl }
        foreach ($api in $entry.apiLevels) {
            $key = Get-AdbHelpExternalEvidenceKey $entry.command $api
            if ($index.ContainsKey($key)) { throw "Duplicate external evidence entry for $key." }
            $index.Add($key, $evidence)
        }
    }
    return ,$index
}

function Test-AdbPinnedSourceUrl($Url) {
    $Url -is [string] -and
        $Url -cmatch '^https://android\.googlesource\.com/platform/[^?#]+/\+/(?:refs/tags/[^/?#]+|[0-9a-f]{40})/[^?#]+(?:#[1-9][0-9]*)?$'
}

function Read-AdbCommandSources {
    param([string]$Path = (Join-Path $PSScriptRoot '../references/AdbCommandSources.json'))

    $registry = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($registry.schemaVersion -ne 1 -or $registry.commands -isnot [pscustomobject]) {
        throw 'Invalid command source registry.'
    }
    $index = [Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
    foreach ($command in $registry.commands.PSObject.Properties) {
        foreach ($api in $command.Value.PSObject.Properties) {
            if (!(Test-AdbPinnedSourceUrl $api.Value)) {
                throw "Expected a release-tag or commit URL for $($command.Name) API $($api.Name)."
            }
            $key = Get-AdbHelpExternalEvidenceKey $command.Name $api.Name
            $index.Add($key, $api.Value)
        }
    }
    $additional = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    if ($registry.additionalSources) {
        foreach ($command in $registry.additionalSources.PSObject.Properties) {
            foreach ($api in $command.Value.PSObject.Properties) {
                if ($api.Value -isnot [array] -or !$api.Value.Count) {
                    throw "Expected additional source files for $($command.Name) API $($api.Name)."
                }
                foreach ($entry in $api.Value) {
                    if ($entry.role -cnotin @('ENTRY_POINT','DISPATCHER','HANDLER','IMPLEMENTATION') -or
                        !(Test-AdbPinnedSourceUrl $entry.url)) {
                        throw "Invalid additional source for $($command.Name) API $($api.Name)."
                    }
                }
                $key = Get-AdbHelpExternalEvidenceKey $command.Name $api.Name
                $additional.Add($key, $api.Value)
            }
        }
    }
    [pscustomobject]@{ primary = $index; additional = $additional }
}

function Add-AdbSourceFile($Files, $Seen, [string]$Role, [string]$Url) {
    if (!$Url -or !$Seen.Add(($Url -split '#', 2)[0])) { return }
    $Files.Add([pscustomobject][ordered]@{ role = $Role; url = $Url })
}

function Get-AdbCommandSourceReference {
    param(
        [Parameter(Mandatory)][string]$Command,
        [Parameter(Mandatory)][string]$ApiLevel,
        $Sources = (Read-AdbCommandSources)
    )

    $command = $Command.Trim()
    if ($command -cnotmatch '^(shell|emu) ') { $command = "shell $command" }
    $key = Get-AdbHelpExternalEvidenceKey $command $ApiLevel
    $primary = $Sources.primary[$key]
    $files = [Collections.Generic.List[object]]::new()
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $isChild = $command -cmatch '^shell (cmd|dumpsys|toybox|svc) .+$'
    $dispatcher = if ($isChild) { "shell $($Matches[1])" }
    $role = if ($isChild) { 'HANDLER' } elseif ($command -cmatch '^shell (cmd|dumpsys|toybox|svc)$') { 'DISPATCHER' } else { 'IMPLEMENTATION' }
    Add-AdbSourceFile $files $seen $role $primary
    foreach ($entry in $Sources.additional[$key]) {
        if ($null -ne $entry) { Add-AdbSourceFile $files $seen $entry.role $entry.url }
    }
    if ($dispatcher) {
        $dispatcherKey = Get-AdbHelpExternalEvidenceKey $dispatcher $ApiLevel
        Add-AdbSourceFile $files $seen 'DISPATCHER' $Sources.primary[$dispatcherKey]
        foreach ($entry in $Sources.additional[$dispatcherKey]) {
            if ($null -ne $entry -and $entry.role -cin 'DISPATCHER','ENTRY_POINT') {
                Add-AdbSourceFile $files $seen $entry.role $entry.url
            }
        }
    }
    $result = @{}
    # Keep the primary URL available for scripts that call this lookup directly.
    if ($primary) { $result.implementationSourceUrl = $primary }
    if ($files.Count) { $result.implementationSources = $files.ToArray() }
    $result
}

function Update-AdbCommandSourceMetadata {
    param([string]$Path, $Sources)

    $resolved = (Resolve-Path -LiteralPath $Path).ProviderPath
    $jsonOptions = @{}
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $jsonOptions.DateKind = 'String' }
    $metadata = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($resolved)) @jsonOptions
    if ($metadata.schemaVersion -ne 2 -or $metadata.commands -isnot [pscustomobject]) {
        throw "Invalid generation metadata: $Path"
    }
    $direct = 0
    $unmapped = 0
    $changed = $false
    foreach ($property in $metadata.commands.PSObject.Properties) {
        $entry = $property.Value
        $command = if ($property.Name.StartsWith('shell ', [StringComparison]::Ordinal)) { $property.Name } else { 'shell ' + $property.Name }
        $reference = Get-AdbCommandSourceReference $command $metadata.apiLevel $Sources
        foreach ($name in @('implementationSourceUrl','aospSearchUrl')) {
            if ($entry.PSObject.Properties[$name]) {
                $entry.PSObject.Properties.Remove($name)
                $changed = $true
            }
        }
        $old = $entry.PSObject.Properties['implementationSources']
        if ($reference.ContainsKey('implementationSources')) {
            $newFiles = $reference.implementationSources
            $newJson = ConvertTo-Json -InputObject $newFiles -Depth 5 -Compress
            if ($null -eq $old -or (ConvertTo-Json -InputObject $old.Value -Depth 5 -Compress) -cne $newJson) {
                $entry | Add-Member -NotePropertyName implementationSources -NotePropertyValue $newFiles -Force
                $changed = $true
            }
        } elseif ($null -ne $old) {
            $entry.PSObject.Properties.Remove('implementationSources')
            $changed = $true
        }
        if ($reference.ContainsKey('implementationSourceUrl')) { $direct++ } else { $unmapped++ }
    }
    if ($changed) {
        $temporary = "$resolved.$([guid]::NewGuid().ToString('N')).tmp"
        try {
            $text = (ConvertTo-Json -InputObject $metadata -Depth 30) + [Environment]::NewLine
            [IO.File]::WriteAllText($temporary, $text, [Text.UTF8Encoding]::new($false))
            [IO.File]::Replace($temporary, $resolved, [NullString]::Value)
        } finally {
            if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) }
        }
    }
    [pscustomobject]@{ apiLevel = $metadata.apiLevel; direct = $direct; unmapped = $unmapped; updated = $changed }
}

Export-ModuleMember -Function Get-AdbHelpExternalEvidenceKey, Read-AdbHelpExternalEvidence, Read-AdbCommandSources,
    Get-AdbCommandSourceReference, Update-AdbCommandSourceMetadata
