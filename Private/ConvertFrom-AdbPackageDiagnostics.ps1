function ConvertTo-AdbPackageTree {
    <#
    .SYNOPSIS
    Builds a tree from the indentation of one package dump section.

    .DESCRIPTION
    Skips the section heading and blank lines. Each remaining line becomes a node
    under the nearest preceding line with less indentation. Sibling order matches
    the dump. Sections such as dexopt use this tree to retain version-specific details.

    .PARAMETER Section
    Lines from a single adb shell dumpsys package section, including its heading.

    .OUTPUTS
    System.Management.Automation.PSCustomObject. Each root node contains trimmed Text
    and a Children collection of nodes with the same shape.

    .EXAMPLE
    $nodes = @(ConvertTo-AdbPackageTree -Section @('Dexopt state:', '  [com.example.app]', '    path: /system/app/Example.apk'))
    $nodes[0].Children[0].Text
    #>
    param([string[]] $Section)

    $roots = [System.Collections.Generic.List[object]]::new()
    $parents = [System.Collections.Generic.Stack[object]]::new()
    $parents.Push(@{ Indent = -1; Children = $roots })
    for ($i = 1; $i -lt $Section.Count; $i++) {
        $line = $Section[$i]
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $text = $line.TrimStart()
        $indent = $line.Length - $text.Length
        while ($parents.Peek().Indent -ge $indent) { [void] $parents.Pop() }

        $children = [System.Collections.Generic.List[object]]::new()
        $parents.Peek().Children.Add([PSCustomObject]@{ Text = $text.TrimEnd(); Children = $children })
        $parents.Push(@{ Indent = $indent; Children = $children })
    }
    $roots
}

function ConvertFrom-AdbDomainVerification {
    <#
    .SYNOPSIS
    Reads app link verification and user selections from a package dump.

    .PARAMETER Entries
    Root nodes from the Domain verification status section.

    .OUTPUTS
    System.Management.Automation.PSCustomObject. Each recognized record contains
    PackageName, Id, Signatures, Domains, InvalidDomains, and Users. Domains have
    Name and Status fields. Users include link handling and enabled or disabled
    domains. A user ID can be an integer or the string 'all'. Top-level user records
    have a null PackageName. Unrecognized root nodes pass through as tree nodes.
    #>
    param([object[]] $Entries)

    foreach ($entry in $Entries) {
        $package = [ordered]@{
            PackageName    = $null
            Id             = $null
            Signatures     = @()
            Domains        = @()
            InvalidDomains = @()
            Users          = @()
        }
        $fields = $entry.Children
        if ($entry.Text -match '^User (all|\d+):$') {
            $fields = @($entry)
        }
        elseif ($entry.Text -match '^(?<package>[^:\s]+)(?:\s+(?<id>[a-f0-9-]{36}))?:$') {
            $package.PackageName = $Matches['package']
            $package.Id = $Matches['id']
        }
        else { $entry; continue }
        foreach ($field in $fields) {
            if ($field.Text -match '^ID:\s*(.+)$') { $package.Id = $Matches[1] }
            elseif ($field.Text -match '^Signatures:\s*\[(.*)\]$') {
                $package.Signatures = @($Matches[1] -split '\s*,\s*' | Where-Object { $_ })
            }
            elseif ($field.Text -eq 'Domain verification state:') {
                $package.Domains = @(
                    foreach ($domain in $field.Children) {
                        if ($domain.Text -match '^(?<name>.+?):\s+(?<status>.+)$') {
                            [PSCustomObject]@{ Name = $Matches['name']; Status = $Matches['status'] }
                        }
                        else { [PSCustomObject]@{ Name = $domain.Text; Status = $null } }
                    }
                )
            }
            elseif ($field.Text -eq 'Invalid autoVerify domains:') {
                $package.InvalidDomains = @($field.Children | ForEach-Object Text)
            }
            elseif ($field.Text -match '^User (all|\d+):$') {
                $id = $Matches[1]
                $user = [ordered]@{
                    UserId = if ($id -eq 'all') { 'all' } else { [int] $id }
                    LinkHandlingAllowed = $null
                    EnabledDomains = @()
                    DisabledDomains = @()
                }
                foreach ($setting in $field.Children) {
                    if ($setting.Text -match '^Verification link handling allowed:\s*(true|false)$') {
                        $user.LinkHandlingAllowed = $Matches[1] -eq 'true'
                    }
                    elseif ($setting.Text -eq 'Selection state:') {
                        foreach ($state in $setting.Children) {
                            if ($state.Text -eq 'Enabled:') { $user.EnabledDomains = @($state.Children | ForEach-Object Text) }
                            if ($state.Text -eq 'Disabled:') { $user.DisabledDomains = @($state.Children | ForEach-Object Text) }
                        }
                    }
                }
                $package.Users += [PSCustomObject] $user
            }
        }
        [PSCustomObject] $package
    }
}

function ConvertFrom-AdbPackageChanges {
    <#
    .SYNOPSIS
    Reads the Package Manager change sequence and per-user history.

    .PARAMETER Entries
    Root nodes from the Package Changes section.

    .OUTPUTS
    System.Management.Automation.PSCustomObject. The result contains SequenceNumber
    and Users. Each user has a numeric UserId and an ordered Changes collection.
    Recognized changes contain SequenceNumber and PackageName. Other change entries
    retain their original tree node.
    #>
    param([object[]] $Entries)

    $changes = [ordered]@{ SequenceNumber = $null; Users = @() }
    foreach ($entry in $Entries) {
        if ($entry.Text -match '^Sequence number=(\d+)$') {
            $changes.SequenceNumber = [long] $Matches[1]
        }
        elseif ($entry.Text -match '^User (\d+):$') {
            $changes.Users += [PSCustomObject]@{
                UserId = [int] $Matches[1]
                Changes = @(
                    foreach ($change in $entry.Children) {
                        if ($change.Text -match '^seq=(\d+), package=(.+)$') {
                            [PSCustomObject]@{ SequenceNumber = [long] $Matches[1]; PackageName = $Matches[2] }
                        }
                        else { $change }
                    }
                )
            }
        }
    }
    [PSCustomObject] $changes
}

function ConvertFrom-AdbApexSessionState {
    <#
    .SYNOPSIS
    Reads APEX session IDs and their reported states.

    .PARAMETER Entries
    Root nodes from the APEX session state section.

    .OUTPUTS
    System.Management.Automation.PSCustomObject. Each recognized record contains
    SessionId, State, and the original child nodes in Details. State is null when
    the dump omits it. Unrecognized root nodes pass through as tree nodes.
    #>
    param([object[]] $Entries)

    foreach ($entry in $Entries) {
        if ($entry.Text -notmatch '^Session ID:\s*(\d+)$') { $entry; continue }
        $session = [PSCustomObject]@{ SessionId = [long] $Matches[1]; State = $null; Details = $entry.Children }
        foreach ($child in $entry.Children) {
            if ($child.Text -match '^State:\s*(.+)$') { $session.State = $Matches[1] }
        }
        $session
    }
}

function ConvertFrom-AdbPackageQueryEdges {
    <#
    .SYNOPSIS
    Reads the source and target package groups of visibility relationships.

    .PARAMETER Entries
    Tree nodes for the source packages or bracketed package groups in a Queries subsection.

    .OUTPUTS
    System.Management.Automation.PSCustomObject. Each relationship has a From array
    of source package names and a To array of target groups. Each target group is
    an array of package names, even when it contains a single package.
    #>
    param([object[]] $Entries)

    foreach ($entry in $Entries) {
        [PSCustomObject]@{
            From = @($entry.Text.TrimEnd(':').Trim('[', ']') -split '\s*,\s*')
            To = @(
                foreach ($target in $entry.Children) {
                    ,@($target.Text.TrimEnd(':').Trim('[', ']') -split '\s*,\s*')
                }
            )
        }
    }
}

function ConvertFrom-AdbPackageQueries {
    <#
    .SYNOPSIS
    Reads package visibility rules and relationships from a package dump.

    .PARAMETER Entries
    Root nodes from the Queries section.

    .OUTPUTS
    System.Management.Automation.PSCustomObject. Properties reflect the subsections
    present in the dump. ForceQueryable contains arrays of package names. The Via
    properties contain visibility relationships, grouped by UserId in ViaInteraction.
    Details holds unrecognized root nodes.
    #>
    param([object[]] $Entries)

    $relationships = @{
        'queries via forceQueryable:' = 'ViaForceQueryable'
        'queries via package name:' = 'ViaPackageName'
        'queries via component:' = 'ViaComponent'
        'queries via intent:' = 'ViaIntent'
        'queryable via uses-library:' = 'ViaUsesLibrary'
    }
    $queries = [ordered]@{}
    foreach ($entry in $Entries) {
        if ($entry.Text -match '^system apps queryable:\s*(true|false)$') {
            $queries.SystemAppsQueryable = $Matches[1] -eq 'true'
        }
        elseif ($entry.Text -eq 'forceQueryable:') {
            $queries.ForceQueryable = @(
                foreach ($group in $entry.Children) { ,@($group.Text.Trim('[', ']') -split '\s*,\s*') }
            )
        }
        elseif ($relationships.ContainsKey($entry.Text)) {
            $queries[$relationships[$entry.Text]] = @(ConvertFrom-AdbPackageQueryEdges $entry.Children)
        }
        elseif ($entry.Text -eq 'queryable via interaction:') {
            $queries.ViaInteraction = @(
                foreach ($user in $entry.Children) {
                    if ($user.Text -match '^User (\d+):$') {
                        [PSCustomObject]@{
                            UserId = [int] $Matches[1]
                            Relationships = @(ConvertFrom-AdbPackageQueryEdges $user.Children)
                        }
                    }
                    else { $user }
                }
            )
        }
        else {
            if (!$queries.Contains('Details')) { $queries.Details = @() }
            $queries.Details += $entry
        }
    }
    [PSCustomObject] $queries
}

function ConvertFrom-AdbPackagePermissionState {
    <#
    .SYNOPSIS
    Reads one install or runtime permission state line.

    .PARAMETER Text
    A trimmed line such as 'android.permission.CAMERA: granted=true, flags=[ USER_SET]'.

    .OUTPUTS
    System.Management.Automation.PSCustomObject. The result contains the permission
    Name, boolean Granted, and a Flags array. An unrecognized line is retained in
    Raw with null Name and Granted and an empty Flags array.
    #>
    param([string] $Text)

    if ($Text -match '^(?<permission>[\w.-]+): granted=(?<granted>true|false)(?:, flags=\[(?<flags>[^\]]*)\])?$') {
        $flags = ([string] $Matches['flags']).Trim()
        [PSCustomObject]@{
            Name    = $Matches['permission']
            Granted = $Matches['granted'] -eq 'true'
            Flags   = @($flags -split '\s*\|\s*' | Where-Object { $_ })
        }
    }
    else {
        [PSCustomObject]@{ Name = $null; Granted = $null; Flags = @(); Raw = $Text }
    }
}

function ConvertFrom-AdbSharedUsers {
    <#
    .SYNOPSIS
    Reads shared app IDs, package membership, and permissions.

    .DESCRIPTION
    Older Android dumps label the shared app ID as userId. Both formats expose it
    as AppId. UserId inside the Users collection identifies an Android user profile.

    .PARAMETER Entries
    Root nodes from the Shared users section.

    .OUTPUTS
    System.Management.Automation.PSCustomObject. Each recognized record contains
    Name, Hash, AppId, Packages, InstallPermissions, GrantedPermissions, and Users.
    GrantedPermissions contains names from the older dump format. Users holds
    per-profile runtime permissions. Unrecognized root nodes pass through as tree nodes.
    #>
    param([object[]] $Entries)

    foreach ($entry in $Entries) {
        if ($entry.Text -notmatch '^SharedUser \[(?<name>[^\]]+)\] \((?<hash>[a-f0-9]+)\):$') { $entry; continue }
        $sharedUser = [ordered]@{
            Name = $Matches['name']; Hash = $Matches['hash']; AppId = $null
            Packages = @(); InstallPermissions = @(); GrantedPermissions = @(); Users = @()
        }
        foreach ($field in $entry.Children) {
            if ($field.Text -match '^(?:appId|userId)=(\d+)$') { $sharedUser.AppId = [int] $Matches[1] }
            elseif ($field.Text -match '^grantedPermissions=\[(.*)\]$') {
                $sharedUser.GrantedPermissions = @($Matches[1] -split '\s*,\s*' | Where-Object { $_ })
            }
            elseif ($field.Text -in 'Packages', 'Packages:') {
                $sharedUser.Packages = @(
                    foreach ($package in $field.Children) {
                        if ($package.Text -match '^PackageSetting\{\S+ (?<name>[^/}\s]+)(?:/[^}]*)?\}$') { $Matches['name'] }
                        else { $package.Text }
                    }
                )
            }
            elseif ($field.Text -eq 'install permissions:') {
                $sharedUser.InstallPermissions = @(foreach ($permission in $field.Children) {
                    ConvertFrom-AdbPackagePermissionState $permission.Text
                })
            }
            elseif ($field.Text -match '^User (\d+):') {
                $user = [PSCustomObject]@{
                    UserId = [int] $Matches[1]
                    RuntimePermissions = @(
                        foreach ($group in $field.Children) {
                            if ($group.Text -eq 'runtime permissions:') {
                                foreach ($permission in $group.Children) { ConvertFrom-AdbPackagePermissionState $permission.Text }
                            }
                        }
                    )
                }
                $sharedUser.Users += $user
            }
        }
        [PSCustomObject] $sharedUser
    }
}
