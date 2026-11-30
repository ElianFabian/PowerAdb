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

`ModuleVersion` in `PowerAdb.psd1` is the release version. Use the same version in the Git tag (`v<version>`) and ZIP filename. Build at a new output path and import the packaged manifest to smoke-test the release.

```powershell
$version = (Import-PowerShellDataFile -LiteralPath .\PowerAdb.psd1).ModuleVersion
.\Build-PowerAdbBundle.ps1 -OutputDirectory .\out\PowerAdb
Import-Module .\out\PowerAdb\PowerAdb.psd1 -Force
Compress-Archive -Path .\out\PowerAdb -DestinationPath ".\out\PowerAdb-$version.zip"
```

The Android command reference and its generation workflow are documented in [AdbHelp](AdbHelp/README.md).
