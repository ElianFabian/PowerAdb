function Get-AdbPackageInfo {

    [OutputType([PSCustomObject])]
    [CmdletBinding()]
    param (
        [string] $SerialNumber,

        [string[]] $PackageName,

        [switch] $Raw,

        # Retrieves the packages to check if the current PackageName exist at the before processing the command.
        [switch] $ExhaustivePackageExistenceCheck
    )

    if (-not $PackageName) {
        $noPackage = $true
        $PackageName = @('*') # Arbitrary value to ensure we enter the loop exactly once
    }
    elseif (-not $ExhaustivePackageExistenceCheck) {
        $allInitialPackages = Get-AdbPackage -SerialNumber $SerialNumber -Verbose:$false
    }

    foreach ($package in $PackageName) {
        if (-not $noPackage) {
            $allPackages = if ($ExhaustivePackageExistenceCheck) {
                Get-AdbPackage -SerialNumber $SerialNumber -Verbose:$false
            }
            else {
                $allInitialPackages
            }

            $foundPackage = $allPackages `
            | Where-Object { $_ -eq $package } `
            | Select-Object -First 1

            if (-not $foundPackage) {
                $null
                continue
            }
        }

        $rawData = if ($noPackage) {
            Get-AdbServiceDump -SerialNumber $SerialNumber -Name 'package' -Verbose:$VerbosePreference
        }
        else {
            Get-AdbServiceDump -SerialNumber $SerialNumber -Name 'package' -ArgumentList $package -Verbose:$VerbosePreference
        }

        if ($Raw) {
            $rawData
            continue
        }

        $output = [PSCustomObject] @{}

        if (-not $noPackage) {
            $output | Add-Member -MemberType NoteProperty -Name 'PackageName' -Value $package
        }

        foreach ($section in @(Get-AdbPackageDumpSections -Lines $rawData)) {
            $heading = $section[0]
            if ($script:PackageDiagnosticSections.ContainsKey($heading)) {
                $name = $script:PackageDiagnosticSections[$heading]
                $entries = @(ConvertTo-AdbPackageTree -Section $section)
                $value = switch ($name) {
                    'DomainVerification' { ,@(ConvertFrom-AdbDomainVerification $entries) }
                    'Queries' { ConvertFrom-AdbPackageQueries $entries }
                    'SharedUsers' { ,@(ConvertFrom-AdbSharedUsers $entries) }
                    'PackageChanges' { ConvertFrom-AdbPackageChanges $entries }
                    'ApexSessionState' { ,@(ConvertFrom-AdbApexSessionState $entries) }
                    'ServicePermissions' {
                        ,@(foreach ($entry in $entries) {
                            if ($entry.Text -match '^(?<component>\S+):\s+(?<permission>\S+)$') {
                                [PSCustomObject]@{ Component = $Matches['component']; Permission = $Matches['permission'] }
                            }
                            else { $entry }
                        })
                    }
                    'ProtectedBroadcastActions' { ,@($entries | ForEach-Object Text) }
                    { $_ -in 'DexoptState', 'CompilerStats' } {
                        ,@(foreach ($entry in $entries) {
                            [PSCustomObject]@{ PackageName = $entry.Text.Trim('[', ']'); Details = $entry.Children }
                        })
                    }
                    { $_ -in 'ActiveApexPackages', 'InactiveApexPackages', 'FactoryApexPackages' } {
                        ,@(foreach ($entry in $entries) {
                            $package = [ordered]@{ PackageName = $entry.Text; Details = $entry.Children }
                            foreach ($field in $entry.Children) {
                                if ($field.Text -match '^Version:\s+(\d+)$') { $package.Version = [long] $Matches[1] }
                                elseif ($field.Text -match '^Path:\s+(.+)$') { $package.Path = $Matches[1] }
                                elseif ($field.Text -match '^(IsActive|IsFactory):\s+(true|false)$') {
                                    $package[$Matches[1]] = $Matches[2] -eq 'true'
                                }
                            }
                            [PSCustomObject] $package
                        })
                    }
                    { $_ -in 'ActiveInstallSessions', 'FinalizedInstallSessions', 'HistoricalInstallSessions' } {
                        ,@(foreach ($entry in $entries) {
                            if ($entry.Text -match '^(?:Active |Finalized )?Session (\d+):$') {
                                [PSCustomObject]@{ SessionId = [int] $Matches[1]; Details = $entry.Children }
                            }
                            else { $entry }
                        })
                    }
                    default { ,$entries }
                }
                $output | Add-Member -MemberType NoteProperty -Name $name -Value $value
                continue
            }
            $lineEnumerator = ConvertToLineEnumerator $section.GetEnumerator()
            $lineEnumerator.MoveNextIgnoringBlank() > $null

            if ($LineEnumerator.Current -ceq 'Libraries:') {
                $output | Add-Member -MemberType NoteProperty -Name 'Libraries' -Value @()
                while ($LineEnumerator.MoveNextIgnoringBlank()) {
                    $libraryMatch = $script:LibraryRegex.Match($LineEnumerator.Current)
                    if ($libraryMatch.Success) {
                        $library = [PSCustomObject]@{
                            PackageName = $libraryMatch.Groups['libraryName'].Value
                            Type        = $libraryMatch.Groups['libraryType'].Value
                            Path        = $libraryMatch.Groups['libraryPath'].Value
                        }
                        if ($libraryMatch.Groups['version'].Success) {
                            $library | Add-Member -MemberType NoteProperty -Name 'Version' -Value ([long] $libraryMatch.Groups['version'].Value)
                        }
                        $output.Libraries += $library
                    }
                }
            }
            if ($LineEnumerator.Current -ceq 'Features:') {
                $output | Add-Member -MemberType NoteProperty -Name 'Features' -Value @()
                while ($LineEnumerator.MoveNextIgnoringBlank()) {
                    $output.Features += $LineEnumerator.Current.Trim()
                }
            }
            if ($lineEnumerator.Current -ceq 'Activity Resolver Table:') {
                ParseResolverTable -LineEnumerator $lineEnumerator -ResolverTableName 'ActivityResolverTable' -InputObject $output -ComponentType 'Activity'
            }
            if ($lineEnumerator.Current -ceq 'Receiver Resolver Table:') {
                ParseResolverTable -LineEnumerator $lineEnumerator -ResolverTableName 'ReceiverResolverTable' -InputObject $output -ComponentType 'Receiver'
            }
            if ($lineEnumerator.Current -ceq 'Service Resolver Table:') {
                ParseResolverTable -LineEnumerator $lineEnumerator -ResolverTableName 'ServiceResolverTable' -InputObject $output -ComponentType 'Service'
            }
            if ($lineEnumerator.Current -ceq 'Provider Resolver Table:') {
                ParseResolverTable -LineEnumerator $lineEnumerator -ResolverTableName 'ProviderResolverTable' -InputObject $output -ComponentType 'Provider'
            }
            if ($lineEnumerator.Current -match 'Preferred Activities User \d+:') {
                if ($null -eq $output.PSObject.Properties['PreferredActivities']) {
                    $output | Add-Member -MemberType NoteProperty -Name 'PreferredActivities' -Value @()
                }

                while ($lineEnumerator.Current -match 'Preferred Activities User (?<userId>\d+):') {
                    $userId = $Matches['userId']

                    $userActivity = [PSCustomObject]@{
                        UserId = $userId
                    }
                    ParseResolverTable -LineEnumerator $lineEnumerator -ResolverTableName 'Table' -InputObject $userActivity -ComponentType 'Activity'

                    $output.PreferredActivities += $userActivity
                }
            }
            if ($lineEnumerator.Current -ceq 'App verification status:') {
                $output | Add-Member -MemberType NoteProperty -Name 'AppVerificationStatus' -Value @()

                $lineEnumerator.MoveNextIgnoringBlank() > $null

                while ($lineEnumerator.Current[0] -ceq ' ' -and $LineEnumerator.Current[$LineEnumerator.Current.Length - 1] -cne ':') {
                    $package = $lineEnumerator.Current.Trim().SubString('Package: '.Length)

                    $lineEnumerator.MoveNextIgnoringBlank() > $null
                    $domains = $lineEnumerator.Current.Trim().SubString('Domains: '.Length) -split ' '

                    $lineEnumerator.MoveNextIgnoringBlank() > $null
                    $status = $lineEnumerator.Current.Trim().SubString('Status: '.Length)

                    $linkage = [PSCustomObject]@{
                        Package = $package
                        Domains = $domains
                        Status  = $status
                    }

                    $output.AppVerificationStatus += $linkage

                    $lineEnumerator.MoveNextIgnoringBlank() > $null
                }
            }
            while ($lineEnumerator.Current -match 'App linkages for user (?<userId>\d+):') {
                if ($output.PSObject.Properties.Name -notcontains 'AppLinkagesForUser') {
                    $output | Add-Member -MemberType NoteProperty -Name 'AppLinkagesForUser' -Value @()
                }

                $user = [PSCUstomObject]@{
                    UserId      = [int] $Matches['userId']
                    AppLinkages = @()
                }

                $output.AppLinkagesForUser += $user

                $lineEnumerator.MoveNextIgnoringBlank() > $null
                while ($lineEnumerator.Current[0] -ceq ' ' -and $LineEnumerator.Current[$LineEnumerator.Current.Length - 1] -cne ':') {
                    #  Package: com.google.android.calendar
                    $package = $lineEnumerator.Current.Trim().SubString('Package: '.Length)

                    #  Domains: www.google.com calendar.google.com client-side-encryption.google.com krahsc.google.com
                    $lineEnumerator.MoveNextIgnoringBlank() > $null
                    $domains = $lineEnumerator.Current.Trim().SubString('Domains: '.Length) -split ' '

                    #  Status:  always : 200000005
                    $lineEnumerator.MoveNextIgnoringBlank() > $null
                    $status = $lineEnumerator.Current.Trim().SubString('Status: '.Length)

                    $linkage = [PSCustomObject]@{
                        Package = $package
                        Domains = $domains
                        Status  = $status
                    }

                    $user.AppLinkages += $linkage

                    $lineEnumerator.MoveNextIgnoringBlank() > $null
                }
            }

            while ($lineEnumerator.Current -ceq 'Permissions:') {
                ParsePermissions -LineEnumerator $lineEnumerator -InputObject $output
            }
            if ($lineEnumerator.Current -ceq 'AppOp Permissions:') {
                $output | Add-Member -MemberType NoteProperty -Name 'AppOpPermissions' -Value @()

                $lineEnumerator.MoveNextIgnoringBlank() > $null

                while ($lineEnumerator.Current -match "AppOp Permission (?<permissionName>$script:PackagePattern):") {
                    $permissionName = $Matches['permissionName']

                    $lineEnumerator.MoveNextIgnoringBlank() > $null
                    $permission = [PSCustomObject]@{
                        PermissionName = $permissionName
                        Packages       = @()
                    }
                    while ($lineEnumerator.Current[0] -ceq ' ' -and $lineEnumerator.Current[$lineEnumerator.Current.Length - 1] -cne ':') {
                        $packageName = $lineEnumerator.Current.Trim()
                        $permission.Packages += $packageName

                        $lineEnumerator.MoveNextIgnoringBlank() > $null
                    }

                    $output.AppOpPermissions += $permission
                }
            }
            if ($lineEnumerator.Current -ceq 'Registered ContentProviders:') {
                ParseRegisteredContentProvider -LineEnumerator $lineEnumerator -InputObject $output
            }
            if ($lineEnumerator.Current -ceq 'ContentProvider Authorities:') {
                ParseContentProviderAuthorities -LineEnumerator $lineEnumerator -InputObject $output
            }
            if ($lineEnumerator.Current -ceq 'Key Set Manager:') {
                $output | Add-Member -MemberType NoteProperty -Name 'KeySetManager' -Value @()

                $lineEnumerator.MoveNextIgnoringBlank() > $null
                while ($lineEnumerator.Current[$lineEnumerator.Current.Length - 1] -ceq ']') {

                    $package = $lineEnumerator.Current.Trim(' ', '[', ']')

                    $packageObject = [PSCustomObject]@{
                        PackageName = $package
                        KeySets     = [PSCustomObject]@{}
                    }

                    $lineEnumerator.MoveNextIgnoringBlank() > $null
                    while ($lineEnumerator.Current -match '(?<name>\w+ \w+): (?<value>.+)') {
                        $rawName = $Matches['name']
                        $rawValue = $Matches['value']

                        $name = ConvertTo-PascalCase $rawName

                        if ($rawValue.Contains('=')) {
                            $keyValuePairs = $rawValue -split ',' | ForEach-Object { $_.Trim() }

                            $object = [PSCustomObject]@{}

                            $keyValuePairs | ForEach-Object {
                                $keyValuePair = $_ -split '='
                                $keyName = $keyValuePair[0].Trim()
                                $keyValue = [int] $keyValuePair[1].Trim()

                                $object | Add-Member -MemberType NoteProperty -Name $keyName -Value $keyValue
                            }

                            $packageObject.KeySets | Add-Member -MemberType NoteProperty -Name $name -Value $object
                        }
                        else {
                            if ($rawValue.Contains(',')) {
                                $value = $rawValue -split ',' | ForEach-Object { [int] $_.Trim() }

                                $packageObject.KeySets | Add-Member -MemberType NoteProperty -Name $name -Value $value
                            }
                            else {
                                $packageObject.KeySets | Add-Member -MemberType NoteProperty -Name $name -Value ([int] $rawValue)
                            }
                        }

                        $lineEnumerator.MoveNextIgnoringBlank() > $null
                    }

                    $output.KeySetManager += $packageObject
                }
            }
            if ($lineEnumerator.Current -ceq 'Packages:') {
                ParsePackages -LineEnumerator $lineEnumerator -Name 'Packages' -InputObject $output
            }
            if ($lineEnumerator.Current -ceq 'Hidden system packages:') {
                ParsePackages -LineEnumerator $lineEnumerator -Name 'HiddenSystemPackages' -InputObject $output
            }
        }

        $output
    }
}



$script:PackageDiagnosticSections = @{
    'Database versions:'                    = 'DatabaseVersions'
    'Known Packages:'                       = 'KnownPackages'
    'Verifiers:'                            = 'Verifiers'
    'Domain Verifier:'                      = 'DomainVerifier'
    'Intent Filter Verifier:'               = 'IntentFilterVerifier'
    'Domain verification status:'           = 'DomainVerification'
    'Queries:'                              = 'Queries'
    'Shared users:'                         = 'SharedUsers'
    'Package Changes:'                      = 'PackageChanges'
    'Frozen packages:'                      = 'FrozenPackages'
    'Loaded volumes:'                       = 'LoadedVolumes'
    'Service permissions:'                  = 'ServicePermissions'
    'Dexopt state:'                          = 'DexoptState'
    'Compiler stats:'                        = 'CompilerStats'
    'Settings parse messages:'              = 'SettingsParseMessages'
    'Package warning messages:'             = 'PackageWarningMessages'
    'Active install sessions:'              = 'ActiveInstallSessions'
    'Finalized install sessions:'           = 'FinalizedInstallSessions'
    'Historical install sessions:'          = 'HistoricalInstallSessions'
    'Legacy install sessions:'              = 'LegacyInstallSessions'
    'Gentle update with constraints info:'  = 'GentleUpdateWithConstraints'
    'APEX session state:'                   = 'ApexSessionState'
    'Active APEX packages:'                  = 'ActiveApexPackages'
    'Inactive APEX packages:'                = 'InactiveApexPackages'
    'Factory APEX packages:'                 = 'FactoryApexPackages'
    'Per UID read timeouts:'                = 'PerUidReadTimeouts'
    'Snapshot statistics:'                  = 'SnapshotStatistics'
    'Protected broadcast actions:'          = 'ProtectedBroadcastActions'
}

$script:PackagePattern = '[a-zA-Z0-9\._\-#]+'
$HashPattern = '[a-f0-9]+'
$ComponentClassNamePattern = '[a-zA-Z0-9\.\/_$]+'
# It seems this is possible: 'text/directory; profile=vcard:'
$MimeTypeHeaderPattern = '\s{6}[a-zA-Z*\d+_.\-/\s;=]+:'

$script:ComponentPattern = (
    "(?<componentHash>$HashPattern)\s(?<package>$PackagePattern)\/(?<componentClassName>$ComponentClassNamePattern)(\sfilter\s(?<filterHash>$HashPattern))?"
)
$script:ComponentRegex = [regex]::new(
    $script:ComponentPattern
)
$script:ActionPattern = '^ {6}\S.*:$'
$script:AttributePattern = (
    '(?<attributeName>\w+)(:\s|=)(?<attributeValue>[^,^\n\r]+)'
)
$script:AttributeRegex = [regex]::new(
    $script:AttributePattern
)
$script:GroupAttributePattern = (
    '(?<attributeName>\w+)(:\s|=)(?<attributeValue>[^,^\s]+)'
)
$script:GroupAttributeRegex = [regex]::new(
    $script:GroupAttributePattern
)
$script:PermissionPattern = (
    " Permission \[(?<permission>$PackagePattern)\] \((?<permissionHash>$HashPattern)\):"
)
$script:PermissionRegex = [regex]::new(
    $script:PermissionPattern
)
$script:PermissionAttributePattern = (
    '(?<attributeName>\w+)=(?<attributeValue>[a-zA-Z]+{.+}|[^\s]+)'
)
$script:PermissionAttributeRegex = [regex]::new(
    $script:PermissionAttributePattern
)
$script:ProviderHeaderPattern = (
    "(?<package>$PackagePattern)\/(?<componentClassName>$ComponentClassNamePattern):"
)
$script:ContentProviderAuthoritiesHeaderPattern = (
    '\[(?<providerName>[a-zA-Z0-9\.\-_:]+)\]:'
)
$script:ContentProviderAuthoritiesHeaderRegex = [regex]::new(
    $script:ContentProviderAuthoritiesHeaderPattern
)
$script:ProviderPattern = (
    "Provider{(?<providerHash>$HashPattern) (?<package>$PackagePattern)(\/(?<componentClassName>$ComponentClassNamePattern))?}"
)
$script:ProviderRegex = [regex]::new(
    $script:ProviderPattern
)
$script:FullMimeTypeHeaderPattern = (
    $script:MimeTypeHeaderPattern
)
$script:BaseMimeTypeHeaderPattern = (
    $script:MimeTypeHeaderPattern
)
$script:WildMimeTypeHeaderPattern = (
    $script:MimeTypeHeaderPattern
)
$script:SchemeHeaderPattern = (
    '\s{6}[\w..\-+?*]*:'
)
$script:PackageHeaderPattern = (
    "\s{2}Package \[(?<package>$PackagePattern)\] \((?<packageHash>$HashPattern)\):"
)
$script:PackageHeaderRegex = [regex]::new(
    $script:PackageHeaderPattern
)
$script:PackageKeyValuePairRegex = [regex]::new(
    '(?<attributeName>\w+)=(?<attributeValue>(\d+|\w+))'
)
$script:LibraryRegex = [regex]::new(
    '^\s+(?<libraryName>[\w.-]+)(?:\s+version=(?<version>\d+))?\s+->\s+(?:\((?<libraryType>\w+)\)\s+)?(?<libraryPath>.+)$'
)

function ConvertToLineEnumerator {

    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [System.Collections.IEnumerator] $InputObject
    )

    process {
        $lineEnumerator = [PSCustomObject]@{
            enumerator = $InputObject
        }

        $lineEnumerator | Add-Member -MemberType NoteProperty -Name AtEnd -Value $false
        $lineEnumerator | Add-Member -MemberType ScriptMethod -Name MoveNextIgnoringBlank -Value {
            while (-not $this.AtEnd -and $this.enumerator.MoveNext()) {
                if ([string]::IsNullOrWhiteSpace($this.enumerator.Current)) {
                    continue
                }
                return $true
            }
            $this.AtEnd = $true
            return $false
        }
        $lineEnumerator | Add-Member -MemberType ScriptProperty -Name Current -Value {
            if ($this.AtEnd) { return '' }
            $this.enumerator.Current
        }

        return $lineEnumerator
    }
}

function Get-AdbPackageDumpSections {
    param([string[]] $Lines)

    $section = $null
    foreach ($line in $Lines) {
        if ($line -match '^\S.*:$') {
            if ($null -ne $section) { ,$section }
            $section = [System.Collections.Generic.List[string]]::new()
        }
        if ($null -ne $section) { $section.Add($line) }
    }
    if ($null -ne $section) { ,$section }
}

function ParseResolverTable {

    param (
        [Parameter(Mandatory)]
        [PSCustomObject] $LineEnumerator,

        [Parameter(Mandatory)]
        [string] $ResolverTableName,

        [Parameter(Mandatory)]
        [PSCustomObject] $InputObject,

        [Parameter(Mandatory)]
        [string] $ComponentType
    )

    $InputObject | Add-Member -MemberType NoteProperty -Name $ResolverTableName -Value ([PSCustomOBject] @{})
    $LineEnumerator.MoveNextIgnoringBlank() > $null

    if ($LineEnumerator.Current.Contains('  Full MIME Types:')) {
        $LineEnumerator.MoveNextIgnoringBlank() > $null
        $InputObject.$ResolverTableName | Add-Member -MemberType NoteProperty -Name 'FullMimeTypes' -Value @()

        ParseComponentContainer -LineEnumerator $LineEnumerator -InputObject $InputObject.$ResolverTableName -Name 'FullMimeTypes' -ComponentType $ComponentType -Pattern $script:FullMimeTypeHeaderPattern
    }
    if ($LineEnumerator.Current.Contains('  Base MIME Types:')) {
        $LineEnumerator.MoveNextIgnoringBlank() > $null
        $InputObject.$ResolverTableName | Add-Member -MemberType NoteProperty -Name 'BaseMimeTypes' -Value @()

        ParseComponentContainer -LineEnumerator $LineEnumerator -InputObject $InputObject.$ResolverTableName -Name 'BaseMimeTypes' -ComponentType $ComponentType -Pattern $script:BaseMimeTypeHeaderPattern
    }
    if ($LineEnumerator.Current.Contains('  Wild MIME Types:')) {
        $LineEnumerator.MoveNextIgnoringBlank() > $null
        $InputObject.$ResolverTableName | Add-Member -MemberType NoteProperty -Name 'WildMimeTypes' -Value @()

        ParseComponentContainer -LineEnumerator $LineEnumerator -InputObject $InputObject.$ResolverTableName -Name 'WildMimeTypes' -ComponentType $ComponentType -Pattern $script:WildMimeTypeHeaderPattern
    }
    if ($LineEnumerator.Current.Contains('  Schemes:')) {
        $LineEnumerator.MoveNextIgnoringBlank() > $null
        $InputObject.$ResolverTableName | Add-Member -MemberType NoteProperty -Name 'Schemes' -Value @()

        ParseComponentContainer -LineEnumerator $LineEnumerator -InputObject $InputObject.$ResolverTableName -Name 'Schemes' -ComponentType $ComponentType -Pattern $script:SchemeHeaderPattern
    }
    if ($LineEnumerator.Current.Contains('  Non-Data Actions:')) {
        $LineEnumerator.MoveNextIgnoringBlank() > $null
        $InputObject.$ResolverTableName | Add-Member -MemberType NoteProperty -Name 'NonDataActions' -Value @()

        ParseComponentContainer -LineEnumerator $LineEnumerator -InputObject $InputObject.$ResolverTableName -Name 'NonDataActions' -ComponentType $ComponentType -Pattern $script:ActionPattern
    }
    if ($LineEnumerator.Current.Contains('  MIME Typed Actions:')) {
        $LineEnumerator.MoveNextIgnoringBlank() > $null
        $InputObject.$ResolverTableName | Add-Member -MemberType NoteProperty -Name 'MimeTypedActions' -Value @()

        ParseComponentContainer -LineEnumerator $LineEnumerator -InputObject $InputObject.$ResolverTableName -Name 'MimeTypedActions' -ComponentType $ComponentType -Pattern $script:ActionPattern
    }
}

function ParseComponentContainer {

    param (
        [Parameter(Mandatory)]
        [PSCustomObject] $LineEnumerator,

        [Parameter(Mandatory)]
        [PSCustomObject] $InputObject,

        [string] $Name,

        [Parameter(Mandatory)]
        [string] $ComponentType,

        [Parameter(Mandatory)]
        [string] $Pattern
    )

    while ($LineEnumerator.Current -match $Pattern) {
        $heading = $LineEnumerator.Current.Trim()
        $componentContainerName = $heading.Substring(0, $heading.Length - 1)
        $container = [PSCustomObject]@{
            Name = if ($componentContainerName) {
                $componentContainerName
            }
            else {
                ""
            }
        }
        $LineEnumerator.MoveNextIgnoringBlank() > $null

        ParseComponent -LineEnumerator $LineEnumerator -InputObject $container -ComponentType $ComponentType

        $InputObject.$Name += $container
    }
}

function ParsePermissions {

    param (
        [Parameter(Mandatory)]
        [PSCustomObject] $LineEnumerator,

        [Parameter(Mandatory)]
        [PSCustomObject] $InputObject
    )

    if ($InputObject.PSObject.Properties.Name -notcontains 'Permissions') {
        $InputObject | Add-Member -MemberType NoteProperty -Name 'Permissions' -Value @()
    }

    $LineEnumerator.MoveNextIgnoringBlank() > $null
    while ($LineEnumerator.Current -match $script:PermissionPattern) {
        $permission = [PSCustomObject]@{
            Name = $Matches['permission']
            Hash = $Matches['permissionHash']
        }

        $properties = [PSCustomObject]@{}
        $repeatedAttributes = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)

        $LineEnumerator.MoveNextIgnoringBlank() > $null
        while ($LineEnumerator.Current -match $script:PermissionAttributePattern) {
            $script:PermissionAttributeRegex.Matches($LineEnumerator.Current) `
            | ForEach-Object {
                $attributeName = $_.Groups['attributeName'].Value
                $attributeValue = $_.Groups['attributeValue'].Value

                Add-PackageInfoAttribute $properties $repeatedAttributes $attributeName $attributeValue
            }

            $LineEnumerator.MoveNextIgnoringBlank() > $null
        }

        $permission | Add-Member -MemberType NoteProperty -Name 'Properties' -Value $properties

        $InputObject.Permissions += $permission
    }
}

function ParseRegisteredContentProvider {

    param (
        [Parameter(Mandatory)]
        [PSCustomObject] $LineEnumerator,

        [Parameter(Mandatory)]
        [PSCustomObject] $InputObject
    )


    if ($InputObject.PSObject.Properties.Name -notcontains 'RegisteredContentProviders') {
        $InputObject | Add-Member -MemberType NoteProperty -Name 'RegisteredContentProviders' -Value @()
    }

    $LineEnumerator.MoveNextIgnoringBlank() > $null
    $LineEnumerator.MoveNextIgnoringBlank() > $null
    while ($LineEnumerator.Current -match $script:ProviderPattern) {
        $provider = [PSCustomObject]@{
            Package            = $Matches['package']
            ComponentClassName = $Matches['componentClassName']
            Hash               = $Matches['providerHash']
        }

        $InputObject.RegisteredContentProviders += $provider

        $LineEnumerator.MoveNextIgnoringBlank() > $null
        if ($LineEnumerator.Current -notmatch $script:ProviderHeaderPattern) {
            break
        }
        $LineEnumerator.MoveNextIgnoringBlank() > $null
    }
}

function ParseContentProviderAuthorities {

    param (
        [Parameter(Mandatory)]
        [PSCustomObject] $LineEnumerator,

        [Parameter(Mandatory)]
        [PSCustomObject] $InputObject
    )


    if ($InputObject.PSObject.Properties.Name -notcontains 'ContentProviderAuthorities') {
        $InputObject | Add-Member -MemberType NoteProperty -Name 'ContentProviderAuthorities' -Value @()
    }

    $LineEnumerator.MoveNextIgnoringBlank() > $null
    while ($LineEnumerator.Current -match $script:ContentProviderAuthoritiesHeaderPattern) {
        $providerName = $Matches['providerName']

        $LineEnumerator.MoveNextIgnoringBlank() > $null

        $providerMatchGroups = $script:ProviderRegex.Match($LineEnumerator.Current).Groups

        $provider = [PSCustomObject]@{
            Name               = $providerName
            Package            = $providerMatchGroups['package'].Value
            ComponentClassName = $providerMatchGroups['componentClassName'].Value
            Hash               = $providerMatchGroups['providerHash'].Value
        }

        $InputObject.ContentProviderAuthorities += $provider

        $LineEnumerator.MoveNextIgnoringBlank() > $null
        $LineEnumerator.MoveNextIgnoringBlank() > $null
        if ($LineEnumerator.Current -notmatch $script:ContentProviderAuthoritiesHeaderPattern) {
            break
        }
    }
}

function ParseComponent {

    param (
        [Parameter(Mandatory)]
        [PSCustomObject] $LineEnumerator,

        [Parameter(Mandatory)]
        [PSCustomObject] $InputObject,

        [string] $ComponentType
    )

    while ($LineEnumerator.Current -match $script:ComponentPattern) {
        $componentInfo = [PSCustomObject] @{
            ComponentHash      = $Matches['componentHash']
            Package            = $Matches['package']
            ComponentClassName = $Matches['componentClassName']
            FilterHash         = $Matches['filterHash']
            Type               = $ComponentType
        }

        if ($InputObject.PSObject.Properties.Name -contains 'Components') {
            $InputObject.Components += $componentInfo
        }
        else {
            $InputObject | Add-Member -MemberType NoteProperty -Name 'Components' -Value @($componentInfo)
        }

        $lineEnumerator.MoveNextIgnoringBlank() > $null

        ParseComponentAttribute -LineEnumerator $lineEnumerator -InputObject $componentInfo
    }
}

function ParseComponentAttribute {

    param (
        [Parameter(Mandatory)]
        [PSCustomObject] $LineEnumerator,

        [Parameter(Mandatory)]
        [PSCustomObject] $InputObject
    )

    $repeatedAttributes = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    while (($LineEnumerator.Current[$LineEnumerator.Current.Length - 1] -ceq ':' -and $LineEnumerator.Current.StartsWith('          ')) -or $LineEnumerator.Current -match $script:AttributePattern) {
        if ($InputObject.PSObject.Properties.Name -notcontains 'Properties') {
            $properties = [PSCustomObject]@{}
            $InputObject | Add-Member -MemberType NoteProperty -Name 'Properties' -Value $properties
        }

        if ($LineEnumerator.Current[$LineEnumerator.Current.Length - 1] -ceq ':') {
            $attributeName = $LineEnumerator.Current.Trim().Replace(':', '')
            if ($attributeName.Contains(' ')) {
                $attributeName = ConvertTo-CamelCase $attributeName
            }
            $LineEnumerator.MoveNextIgnoringBlank() > $null

            $values = @()

            while (-not $LineEnumerator.AtEnd -and $LineEnumerator.Current[$LineEnumerator.Current.Length - 1] -cne ':' -and $LineEnumerator.Current -notmatch $script:AttributePattern) {
                $values += $LineEnumerator.Current.Trim()
                $LineEnumerator.MoveNextIgnoringBlank() > $null
            }

            Add-PackageInfoAttribute $properties $repeatedAttributes $attributeName $values
            continue
        }

        $LineEnumerator.Current | Select-String -Pattern $script:AttributePattern -AllMatches `
        | Select-Object -ExpandProperty Matches `
        | ForEach-Object {
            $attributeName = $_.Groups['attributeName'].Value
            if ($attributeName.Contains(' ')) {
                $attributeName = ConvertTo-CamelCase $attributeName
            }
            $attributeValue = $_.Groups['attributeValue'].Value.Trim('"')

            # [ HAS_CODE ALLOW_CLEAR_USER_DATA ]
            if ($attributeValue -match '^\[\s*(\w+(?:\s+\w+)*)\s*\]$') {
                $attributeValue = $attributeValue.Trim('[', ']', ' ') -split '\s+'
            }
            # [base, chrome, config.en, config.es, config.fr]
            elseif ($attributeValue -match '^\[\s*(.+(?:\s*,\s*[\w.-]+)*)\s*\]$') {
                $attributeValue = $attributeValue.Trim('[', ']', ' ') -split '\s*,\s*'
            }
            elseif ($attributeValue -eq '[]') {
                $attributeValue = @()
            }

            Add-PackageInfoAttribute $properties $repeatedAttributes $attributeName $attributeValue
        }

        $LineEnumerator.MoveNextIgnoringBlank() > $null
    }
}

function Add-PackageInfoAttribute {
    param(
        [PSCustomObject] $Properties,
        [System.Collections.Generic.HashSet[string]] $RepeatedAttributes,
        [string] $Name,
        $Value
    )

    $property = $Properties.PSObject.Properties[$Name]
    if ($null -eq $property) {
        $Properties | Add-Member -MemberType NoteProperty -Name $Name -Value $Value
    }
    elseif ($RepeatedAttributes.Add($Name)) {
        # Each occurrence can itself be a list.
        $property.Value = $property.Value, $Value
    }
    else {
        $property.Value += ,$Value
    }
}

function ParsePackages {

    param (
        [Parameter(Mandatory)]
        [PSCustomObject] $LineEnumerator,

        [string] $Name,

        [Parameter(Mandatory)]
        [PSCustomObject] $InputObject
    )

    $InputObject | Add-Member -MemberType NoteProperty -Name $Name -Value @()

    $LineEnumerator.MoveNextIgnoringBlank() > $null
    while ($LineEnumerator.Current -match $script:PackageHeaderPattern) {
        $package = [PSCustomObject]@{
            Name = $Matches['package']
            Hash = $Matches['packageHash']
        }

        $InputObject.$Name += $package

        $properties = [PSCustomObject]@{}
        $package | Add-Member -MemberType NoteProperty -Name 'Properties' -Value $properties
        $repeatedAttributes = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)


        $LineEnumerator.MoveNextIgnoringBlank() > $null
        while ($LineEnumerator.Current.StartsWith('    ')) {
            if ($LineEnumerator.Current -match '^ {4}User (?<userId>\d+):(?<attributes>.*)$') {
                if ($null -eq $properties.PSObject.Properties['Users']) {
                    $properties | Add-Member -MemberType NoteProperty -Name 'Users' -Value @()
                }
                $user = [PSCustomObject]@{
                    UserId = [int] $Matches['userId']
                    Properties = [PSCustomObject]@{}
                }
                $attributes = $Matches['attributes']
                Parse-AdbPackageUser -LineEnumerator $LineEnumerator -User $user -Attributes $attributes
                $properties.Users += $user
                continue
            }

            if ($LineEnumerator.Current -match '^ {4}(versionCode|userId|(?:installP|p)ermissionsFixed)=') {
                $script:PackageKeyValuePairRegex.Matches($LineEnumerator.Current) `
                | ForEach-Object {
                    $attributeName = $_.Groups['attributeName'].Value
                    $attributeValue = $_.Groups['attributeValue'].Value

                    Add-PackageInfoAttribute $properties $repeatedAttributes $attributeName $attributeValue
                }
                $LineEnumerator.MoveNextIgnoringBlank() > $null
                continue
            }

            if ($LineEnumerator.Current[$LineEnumerator.Current.Length - 1] -ceq ':') {
                $attributeName = $LineEnumerator.Current.Trim().Replace(':', '')
                if ($attributeName.Contains(' ')) {
                    $attributeName = ConvertTo-CamelCase $attributeName
                }
                $LineEnumerator.MoveNextIgnoringBlank() > $null

                $values = @()

                while ($LineEnumerator.Current.StartsWith('      ')) {
                    $values += $LineEnumerator.Current.Trim()
                    $LineEnumerator.MoveNextIgnoringBlank() > $null
                }

                Add-PackageInfoAttribute $properties $repeatedAttributes $attributeName $values
                continue
            }
            elseif ($LineEnumerator.Current.Contains('=')) {
                $attributeNameSb = [System.Text.StringBuilder]::new()
                $valueSb = [System.Text.StringBuilder]::new()
                $equalsCharFound = $false
                foreach ($char in $LineEnumerator.Current.GetEnumerator()) {
                    if ($char -eq '=' -and -not $equalsCharFound) {
                        $equalsCharFound = $true
                        continue
                    }
                    if ($equalsCharFound) {
                        $valueSb.Append($char) > $null
                        continue
                    }
                    $attributeNameSb.Append($char) > $null
                }
                $attributeName = $attributeNameSb.ToString().Trim()
                $attributeValue = $valueSb.ToString().Trim()

                # [ HAS_CODE ALLOW_CLEAR_USER_DATA ]
                if ($attributeValue -match '^\[\s*(\w+(?:\s+\w+)*)\s*\]$') {
                    $attributeValue = $attributeValue.Trim('[', ']', ' ') -split '\s+'
                }
                # [base, chrome, config.en, config.es, config.fr]
                elseif ($attributeValue -match '^\[\s*(.+(?:\s*,\s*[\w.-]+)*)\s*\]$') {
                    $attributeValue = $attributeValue.Trim('[', ']', ' ') -split '\s*,\s*'
                }
                elseif ($attributeValue -eq '[]') {
                    $attributeValue = @()
                }

                Add-PackageInfoAttribute $properties $repeatedAttributes $attributeName $attributeValue
            }
            $LineEnumerator.MoveNextIgnoringBlank() > $null
        }
    }
}


function Parse-AdbPackageUser {
    param(
        [PSCustomObject] $LineEnumerator,
        [PSCustomObject] $User,
        [string] $Attributes
    )

    $repeatedAttributes = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($attribute in [regex]::Matches($Attributes, '(?<name>\w+)=(?<value>\S+)')) {
        $value = $attribute.Groups['value'].Value
        $number = 0L
        if ($value -match '^(true|false)$') {
            $value = $value -eq 'true'
        }
        elseif ([long]::TryParse($value, [ref] $number)) {
            $value = $number
        }
        Add-PackageInfoAttribute $User.Properties $repeatedAttributes $attribute.Groups['name'].Value $value
    }

    $LineEnumerator.MoveNextIgnoringBlank() > $null
    while ($LineEnumerator.Current.StartsWith('      ') -or $LineEnumerator.Current -match '^ {4}(?:legacy )?overlay paths:$') {
        if ($LineEnumerator.Current -match '^(?: {4}| {6})(?<name>\S.*):$') {
            $name = $Matches['name']
            if ($name.Contains(' ')) { $name = ConvertTo-CamelCase $name }
            $values = @()
            # Older dumps print the overlay heading at package indentation.
            $contentsPrefix = if ($LineEnumerator.Current.StartsWith('      ')) { '        ' } else { '      /' }
            $LineEnumerator.MoveNextIgnoringBlank() > $null
            while ($LineEnumerator.Current.StartsWith($contentsPrefix)) {
                $line = $LineEnumerator.Current.Trim()
                if ($name -eq 'runtimePermissions') {
                    $values += ConvertFrom-AdbPackagePermissionState $line
                }
                else {
                    $values += $line
                }
                $LineEnumerator.MoveNextIgnoringBlank() > $null
            }
            Add-PackageInfoAttribute $User.Properties $repeatedAttributes $name $values
        }
        else {
            $LineEnumerator.MoveNextIgnoringBlank() > $null
        }
    }
}
