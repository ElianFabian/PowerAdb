# PowerAdb

PowerAdb wraps ADB for Windows PowerShell 5.1 and PowerShell 7. Install Android SDK Platform Tools and make `adb` available on `PATH` before running commands that need a device.

## Import from a checkout

```powershell
Import-Module .\PowerAdb.psd1 -Force
```

A fresh checkout loads the individual scripts. To use the faster loader locally, generate the two bundled files and import again.

```powershell
.\Build-PowerAdbBundle.ps1
Import-Module .\PowerAdb.psd1 -Force
```

Git ignores the bundler's output in `Public/` and `Private/`. Edit the individual scripts and regenerate both files after changes. During development, use this form to load the latest source directly.

```powershell
Import-Module .\PowerAdb.psm1 -Force -ArgumentList 'PowerAdb.UseSource'
```

## Prepare a release

`ModuleVersion` in `PowerAdb.psd1` is the release version. Use the same version in the Git tag (for example, `0.1.0`) and ZIP filename. Build at a new output path and import the packaged manifest to smoke-test the release.

```powershell
$version = (Import-PowerShellDataFile -LiteralPath .\PowerAdb.psd1).ModuleVersion
.\Build-PowerAdbBundle.ps1 -OutputDirectory .\out\PowerAdb
Import-Module .\out\PowerAdb\PowerAdb.psd1 -Force
Compress-Archive -Path .\out\PowerAdb -DestinationPath ".\out\PowerAdb-$version.zip"
```

Pass `-Precompile` to `Build-PowerAdbBundle.ps1` to include the C# assemblies for the PowerShell runtime running the build. To add assemblies for a second runtime to the same package, run `Build-PowerAdbRuntime.ps1 -ModuleDirectory .\out\PowerAdb` from that runtime before creating the ZIP. A package uses its compatible assemblies when available and compiles the corresponding sources at import otherwise. The Windows console assembly is built only by PowerShell on Windows.

For a local build, run `.\Build-PowerAdbBundle.ps1 -Precompile`. The generated assemblies are stored in the ignored `bin/` directory. The `PowerAdb.UseSource` development option loads the PowerShell sources and compiles any C# types that the session has yet to load.

The Android command reference and its generation workflow are documented in [AdbHelp](AdbHelp/README.md).

## Stage a release on GitHub

Push the unprefixed version tag after updating `ModuleVersion`. The [release workflow](.github/workflows/release.yml) builds from that tag, tests the extracted ZIP on Windows, Linux, and macOS, and attaches the tested ZIP to a GitHub release draft. Review the draft before publishing it. For an older tag, run **Prepare PowerAdb release** from the Actions tab with the tag as the `version` input.
