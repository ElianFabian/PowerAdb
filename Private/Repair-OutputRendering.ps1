function Repair-OutputRendering {
    param([Parameter(ValueFromPipeline)][object]$InputObject)

    begin { $fixApplied = $false }

    process {
        if (!$fixApplied -and $IsWindows -and $IsCoreCLR) {
            $fixApplied = $true
            [PowerAdbConsole.NativeMethods]::EnsureAnsiOutput()
        }
        $InputObject
    }
}
