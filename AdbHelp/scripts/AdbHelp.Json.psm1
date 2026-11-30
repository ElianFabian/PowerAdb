#Requires -Version 5.1

function ConvertTo-AdbJsonDictionary($Value) {
    if ($Value -is [pscustomobject]) {
        $map = [Collections.Specialized.OrderedDictionary]::new([StringComparer]::Ordinal)
        foreach ($property in $Value.PSObject.Properties) {
            $map.Add($property.Name, (ConvertTo-AdbJsonDictionary $property.Value))
        }
        return $map
    }
    if ($Value -is [array]) {
        return ,@(foreach ($item in $Value) { ConvertTo-AdbJsonDictionary $item })
    }
    return $Value
}

function ConvertFrom-AdbJson {
    param([Parameter(Mandatory, ValueFromPipeline)][string]$Json)
    process {
        if ($PSVersionTable.PSVersion -ge [version]'7.3') {
            return ,(ConvertFrom-Json -InputObject $Json -AsHashtable -NoEnumerate)
        }
        # Parse a wrapper so Windows PowerShell preserves empty and singleton arrays.
        $wrapper = ConvertFrom-Json -InputObject ('{"value":' + $Json + '}')
        return ,(ConvertTo-AdbJsonDictionary $wrapper.value)
    }
}

function ConvertTo-AdbCompactJson {
    param($InputObject, [int]$Depth = 30)
    $json = ConvertTo-Json -InputObject $InputObject -Depth $Depth -Compress
    if ($PSVersionTable.PSVersion.Major -eq 5) {
        # Match whole escapes so an escaped backslash cannot turn into markup.
        $json = [regex]::Replace($json, '\\(?:u[0-9a-fA-F]{4}|.)', {
            param($escape)
            switch -CaseSensitive ($escape.Value) {
                '\u0026' { '&' }
                '\u0027' { "'" }
                '\u003c' { '<' }
                '\u003e' { '>' }
                default { $escape.Value }
            }
        })
    }
    return $json
}

function Assert-AdbUniqueJsonProperties([System.Text.Json.JsonElement]$Element) {
    if ($Element.ValueKind -eq 'Object') {
        $names = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($property in $Element.EnumerateObject()) {
            if (!$names.Add($property.Name)) { throw "Duplicate response property: $($property.Name)" }
            Assert-AdbUniqueJsonProperties $property.Value
        }
    } elseif ($Element.ValueKind -eq 'Array') {
        foreach ($item in $Element.EnumerateArray()) { Assert-AdbUniqueJsonProperties $item }
    }
}

function Assert-AdbClassifierSchema {
    param([string]$RequestPath, [string]$ResponsePath, [System.Collections.IDictionary]$Schema)
    if ($PSVersionTable.PSVersion -ge [version]'7.4') {
        $text = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $ResponsePath).Path)
        $document = [System.Text.Json.JsonDocument]::Parse($text)
        try { Assert-AdbUniqueJsonProperties $document.RootElement }
        finally { $document.Dispose() }
        if (!(Test-Json -Json $text -Schema (ConvertTo-Json -InputObject $Schema -Depth 30 -Compress))) {
            throw 'Invalid classifier response.'
        }
        return
    }

    $python = Get-Command python -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (!$python) { throw 'Classifier validation on this PowerShell version requires Python with jsonschema installed.' }
    $request = (Resolve-Path -LiteralPath $RequestPath).Path
    $reply = (Resolve-Path -LiteralPath $ResponsePath).Path
    $errorMessage = & $python.Source (Join-Path $PSScriptRoot 'Test-AdbClassifierSchema.py') $request $reply
    if ($LASTEXITCODE -ne 0) { throw "Invalid classifier response. $errorMessage" }
}

Export-ModuleMember -Function ConvertFrom-AdbJson, ConvertTo-AdbCompactJson, Assert-AdbClassifierSchema
