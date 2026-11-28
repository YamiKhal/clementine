<#
  Builds a Clementine release and (with -Publish) puts it on GitHub Releases,
  where every family device picks it up automatically.

    1. bump `version:` in pubspec.yaml   (e.g. 1.2.0+3 - both parts go up)
    2. commit + push your reviewed changes
    3. powershell -ExecutionPolicy Bypass -File tool\release.ps1             # build + check only
       powershell -ExecutionPolicy Bypass -File tool\release.ps1 -Publish    # build + publish

  Outputs to dist\:
    clementine-android.apk   (signed with the key in android\key.properties)
    clementine-windows.zip   (contents of the Release folder)
  Release notes: dist\NOTES.md if present, otherwise GitHub's auto-generated notes.

  -WindowsOnly: attach only the Windows zip. Phones look for the APK asset,
  so they ignore such a release and only PCs get the update.
#>
param([switch]$Publish, [switch]$WindowsOnly)
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)

$repo = 'YamiKhal/clementine'
$version = ([regex]'(?m)^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+?([0-9]*)').Match((Get-Content pubspec.yaml -Raw))
if (-not $version.Success) { throw 'Could not read version from pubspec.yaml' }
$name = $version.Groups[1].Value
$tag = "v$name"
Write-Host "==> Clementine $name ($tag)" -ForegroundColor Cyan

if (-not $WindowsOnly -and -not (Test-Path android\key.properties)) {
  throw 'android\key.properties missing - APKs must be signed with the family release key (see README).'
}
if ($Publish) {
  # "release not found" on stderr is the expected answer; don't let Stop treat it as fatal
  $ErrorActionPreference = 'Continue'
  gh release view $tag --repo $repo 2>&1 | Out-Null
  $exists = ($LASTEXITCODE -eq 0)
  $ErrorActionPreference = 'Stop'
  if ($exists) { throw "$tag already exists. Bump version in pubspec.yaml first." }
  if (git status --porcelain) { throw 'Uncommitted changes. Commit and push before publishing.' }
}

Write-Host '==> analyze + test' -ForegroundColor Cyan
flutter analyze; if ($LASTEXITCODE) { throw 'analyze failed' }
flutter test;    if ($LASTEXITCODE) { throw 'tests failed' }

New-Item -ItemType Directory -Force dist | Out-Null
Remove-Item dist\clementine-* -ErrorAction SilentlyContinue

if (-not $WindowsOnly) {
  Write-Host '==> Android' -ForegroundColor Cyan
  # phone CPUs only (x86 = emulators) - keeps the APK ~20 MB smaller
  flutter build apk --release --target-platform android-arm,android-arm64; if ($LASTEXITCODE) { throw 'apk build failed' }
  Copy-Item build\app\outputs\flutter-apk\app-release.apk dist\clementine-android.apk
}

Write-Host '==> Windows' -ForegroundColor Cyan
flutter build windows --release; if ($LASTEXITCODE) { throw 'windows build failed' }
Compress-Archive -Path build\windows\x64\runner\Release\* -DestinationPath dist\clementine-windows.zip -Force

Get-ChildItem dist\clementine-* | Format-Table Name, @{n='MB'; e={[math]::Round($_.Length / 1MB, 1)}}

if (-not $Publish) {
  Write-Host "Built. Review dist\, then run again with -Publish to release $tag." -ForegroundColor Green
  exit 0
}

Write-Host "==> Publishing $tag to $repo" -ForegroundColor Cyan
$notes = if (Test-Path dist\NOTES.md) { @('--notes-file', 'dist\NOTES.md') } else { @('--generate-notes') }
$ErrorActionPreference = 'Continue'   # gh prints upload progress on stderr
$assets = @(Get-ChildItem dist\clementine-* | ForEach-Object { $_.FullName })
gh release create $tag @assets --repo $repo --title "Clementine $name" @notes
if ($LASTEXITCODE) { throw 'gh release create failed' }
Write-Host "Released $tag - family devices will offer the update next time they open (or within a few hours)." -ForegroundColor Green
