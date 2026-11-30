function New-PowerAdbJobName {

    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string] $Tag
    )

    $script:PowerAdbHasNamedJobs = $true
    return "PowerAdb:$Tag`:$PowerAdbJobNameSuffix"
}
