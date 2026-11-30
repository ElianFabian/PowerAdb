#Requires -Version 5.1
[CmdletBinding()]
param(
    [string] $DataDirectory
)

$ErrorActionPreference = 'Stop'
if (!$DataDirectory) { $DataDirectory = Join-Path $PSScriptRoot '../device-data' }
$modulePath = Join-Path $PSScriptRoot '../../PowerAdb.psm1'
$module = Import-Module -Name $modulePath -Force -PassThru -DisableNameChecking -ArgumentList PowerAdb.UseSource

& $module {
    function script:Get-AdbServiceDump {
        [CmdletBinding()]
        param([string] $SerialNumber, [string] $Name, [string[]] $ArgumentList)
        if ($Name -ne 'package') { throw "Unexpected service: $Name" }
        $script:packageInfoFixture
    }
    function script:Get-AdbPackage {
        [CmdletBinding()]
        param([string] $SerialNumber)
        'com.example.app'
    }
}

function Assert-Sequence {
    param([string] $Description, [string[]] $Expected, [string[]] $Actual)
    if ($Expected.Count -ne $Actual.Count -or ($Expected -join "`n") -cne ($Actual -join "`n")) {
        throw "$Description differs from the dump (expected $($Expected.Count), got $($Actual.Count))."
    }
}

$files = @(Get-ChildItem -LiteralPath $DataDirectory -Recurse -File -Filter 'dumpsys package.txt')
if (-not $files.Count) { throw "No package dumps in $DataDirectory." }
foreach ($file in $files) {
    $lines = [IO.File]::ReadAllLines($file.FullName)
    & $module { param($Lines) $script:packageInfoFixture = $Lines } $lines
    $result = Get-AdbPackageInfo
    $packages = [System.Collections.Generic.List[string]]::new()
    $hiddenPackages = [System.Collections.Generic.List[string]]::new()
    $features = [System.Collections.Generic.List[string]]::new()
    $permissions = [System.Collections.Generic.List[string]]::new()
    $users = [System.Collections.Generic.List[string]]::new()
    $domains = [System.Collections.Generic.List[string]]::new()
    $sharedUsers = [System.Collections.Generic.List[string]]::new()
    $broadcasts = [System.Collections.Generic.List[string]]::new()
    $libraryCount = 0
    $runtimePermissionCount = 0
    $section = ''
    $packageName = ''
    $inRuntimePermissions = $false
    foreach ($line in $lines) {
        if ($line -match '^\S.*:$') { $section = $line; continue }
        switch ($section) {
            'Packages:' {
                if ($line -match '^ {0,7}\S') { $inRuntimePermissions = $line -ceq '      runtime permissions:' }
                if ($line -match '^  Package \[(.+?)\]') {
                    $packageName = $Matches[1]
                    $packages.Add($packageName)
                }
                elseif ($line -match '^    User (\d+):') { $users.Add("${packageName}:$($Matches[1])") }
                elseif ($inRuntimePermissions -and $line -match '^        [\w.-]+: granted=(true|false)') { $runtimePermissionCount++ }
            }
            'Hidden system packages:' { if ($line -match '^  Package \[(.+?)\]') { $hiddenPackages.Add($Matches[1]) } }
            'Features:' { if ($line.Trim()) { $features.Add($line.Trim()) } }
            'Permissions:' { if ($line -match '^\s+Permission \[(.+?)\]') { $permissions.Add($Matches[1]) } }
            'Libraries:' { if ($line -match '^\s+\S.* -> ') { $libraryCount++ } }
            'Domain verification status:' {
                if ($line -match '^ {2}(\S+)(?: [a-f0-9-]{36})?:$') { $domains.Add($Matches[1]) }
            }
            'Shared users:' { if ($line -match '^ {2}SharedUser \[(.+?)\]') { $sharedUsers.Add($Matches[1]) } }
            'Protected broadcast actions:' { if ($line.Trim()) { $broadcasts.Add($line.Trim()) } }
        }
    }

    $parsedUsers = @(
        foreach ($package in $result.Packages) {
            foreach ($user in $package.Properties.Users) { "$($package.Name):$($user.UserId)" }
        }
    )
    $parsedRuntimePermissions = @(
        foreach ($package in $result.Packages) {
            foreach ($user in $package.Properties.Users) { $user.Properties.runtimePermissions }
        }
    ) | Where-Object { $null -ne $_ }
    $label = $file.Directory.Parent.Name + '/' + $file.Directory.Name
    Assert-Sequence "$label packages" $packages $result.Packages.Name
    Assert-Sequence "$label hidden packages" $hiddenPackages $result.HiddenSystemPackages.Name
    Assert-Sequence "$label features" $features $result.Features
    Assert-Sequence "$label permissions" $permissions $result.Permissions.Name
    Assert-Sequence "$label users" $users $parsedUsers
    Assert-Sequence "$label verified packages" $domains @($result.DomainVerification | ForEach-Object { $_.PackageName } | Where-Object { $_ })
    Assert-Sequence "$label shared users" $sharedUsers @($result.SharedUsers | ForEach-Object { $_.Name } | Where-Object { $_ })
    Assert-Sequence "$label protected broadcasts" $broadcasts $result.ProtectedBroadcastActions
    if (@($parsedRuntimePermissions | Where-Object { $_.Name -and $_.Granted -is [bool] }).Count -ne $runtimePermissionCount) {
        throw "$label runtime permissions differ from the dump."
    }
    if ($result.Libraries.Count -ne $libraryCount) { throw "$label libraries differ from the dump." }
    Write-Output "$label passed"
}

$edgeCases = @'
Service Resolver Table:
  Non-Data Actions:
      example.action/extended:
        ba1 com.example.app/.Service
Extra Features:
  Unknown data
Packages:
  Package [com.example.app] (ca1):
    uses-horizonos-supplement=[name=first, min=1]
    uses-horizonos-supplement=[name=second, min=2]
    User 0: installed=true enabled=0
    overlay paths:
      /system/overlay/Example.apk
      runtime permissions:
        example.permission.A: granted=true, flags=[ USER_SET|USER_FIXED]
    User 10: installed=false enabled=1
      disabledComponents:
        com.example.app.Screen
Hidden system packages:
  Package [com.example.app] (ca2):
    codePath=/system/app/Example
Domain verification status:
  com.example.app:
    ID: test-id
    Signatures: [AB:CD, EF:01]
    Domain verification state:
      example.com: verified
    Invalid autoVerify domains:
      invalid.example
    User 10:
      Verification link handling allowed: true
      Selection state:
        Enabled:
          example.com
Queries:
  system apps queryable: false
  forceQueryable:
    [com.example.app,com.example.other]
  queries via package name:
    [com.example.app,com.example.other]:
      com.example.target
  queryable via interaction:
    User 10:
      com.example.app:
        [com.example.other,com.example.target]
Shared users:
  SharedUser [example.uid] (ab1):
    appId=12345
    Packages
      PackageSetting{ba2 com.example.app/12345}
    install permissions:
      example.permission.B: granted=false
Historical install sessions:
  Session 123:
    userId=10
Package Changes:
  Sequence number=30
  User 10:
    seq=29, package=com.example.app
APEX session state:
  Session ID: 456
    State: STAGED
Dexopt state:
  [com.example.app]
    path: /system/app/Example.apk
'@ -split '\r?\n'
& $module { param($Lines) $script:packageInfoFixture = $Lines } $edgeCases
$result = Get-AdbPackageInfo -PackageName 'com.example.app'
$user = $result.Packages[0].Properties.Users[0]
$permission = $user.Properties.runtimePermissions[0]
if ($result.PackageName -cne 'com.example.app' -or
    $null -ne $result.PSObject.Properties['Features'] -or
    $result.ServiceResolverTable.NonDataActions[0].Name -cne 'example.action/extended' -or
    $result.Packages[0].Properties.'uses-horizonos-supplement'[1][0] -cne 'name=second' -or
    $result.HiddenSystemPackages[0].Hash -cne 'ca2' -or
    $user.Properties.installed -isnot [bool] -or -not $user.Properties.installed -or
    $user.Properties.overlayPaths[0] -cne '/system/overlay/Example.apk' -or
    $result.Packages[0].Properties.Users[1].UserId -ne 10 -or
    $result.Packages[0].Properties.Users[1].Properties.disabledComponents[0] -cne 'com.example.app.Screen' -or
    $permission.Name -cne 'example.permission.A' -or $permission.Granted -ne $true -or
    ($permission.Flags -join '|') -cne 'USER_SET|USER_FIXED') {
    throw 'The filtered package fixture did not preserve its expected properties.'
}
$domain = $result.DomainVerification[0]
if ($domain.Domains[0].Status -cne 'verified' -or $domain.Users[0].UserId -ne 10 -or
    $domain.Users[0].EnabledDomains[0] -cne 'example.com' -or
    $domain.InvalidDomains[0] -cne 'invalid.example' -or
    $result.Queries.ForceQueryable[0].Count -ne 2 -or $result.Queries.SystemAppsQueryable -ne $false -or
    $result.Queries.ViaPackageName[0].To[0][0] -cne 'com.example.target' -or
    $result.Queries.ViaInteraction[0].Relationships[0].To[0].Count -ne 2 -or
    $result.SharedUsers[0].AppId -ne 12345 -or $result.SharedUsers[0].Packages[0] -cne 'com.example.app' -or
    $result.SharedUsers[0].InstallPermissions[0].Granted -ne $false -or
    $result.HistoricalInstallSessions[0].SessionId -ne 123 -or $result.DexoptState[0].PackageName -cne 'com.example.app' -or
    $result.PackageChanges.Users[0].Changes[0].SequenceNumber -ne 29 -or
    $result.ApexSessionState[0].State -cne 'STAGED') {
    throw 'The diagnostic fixture did not preserve its expected properties.'
}
Assert-Sequence 'Raw output' $edgeCases (Get-AdbPackageInfo -Raw)

& $module { $script:packageInfoFixture = @('Packages:', '  Package [com.example.app] (ca1):') }
Assert-Sequence 'Single-section package dump' @('com.example.app') (Get-AdbPackageInfo).Packages.Name
Write-Output "Passed $($files.Count) saved package dumps and the focused package fixtures."
