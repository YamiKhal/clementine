<#
  Clementine one-time project setup.
  Run from anywhere:   powershell -ExecutionPolicy Bypass -File tool\setup.ps1

  1. generates the android/ and windows/ platform folders (flutter create)
  2. patches AndroidManifest (permissions + notification receivers)
  3. enables core library desugaring (needed by flutter_local_notifications)
  4. patches the Windows runner (single instance, start hidden in tray)
  5. pub get + app icons
  Safe to re-run: every patch checks whether it was already applied.
#>
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)

function Read-Text($path) { [IO.File]::ReadAllText((Resolve-Path $path)) }
function Write-Text($path, $text) { [IO.File]::WriteAllText((Resolve-Path $path), $text) }

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  throw 'flutter is not on PATH. Install Flutter first (see README.md).'
}

Write-Host '==> flutter create (android, windows)' -ForegroundColor Cyan
flutter create --org com.clementine.family --project-name clementine --platforms=android,windows .
if (Test-Path test\widget_test.dart) {
  if ((Read-Text test\widget_test.dart) -match 'MyApp') { Remove-Item test\widget_test.dart }
}

# ---------------------------------------------------------------- Android
Write-Host '==> Android manifest' -ForegroundColor Cyan
$manifest = 'android\app\src\main\AndroidManifest.xml'
$m = Read-Text $manifest
if ($m -notmatch 'POST_NOTIFICATIONS') {
  $perms = @'

    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
'@
  $receivers = @'
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>

'@
  $m = ([regex]'(<manifest[^>]*>)').Replace($m, "`$1$perms", 1)
  $m = ([regex]'(\s*</application>)').Replace($m, "`n$receivers`$1", 1)
  $m = $m.Replace('android:label="clementine"', 'android:label="Clementine"')
  Write-Text $manifest $m
}

Write-Host '==> Android gradle (desugaring)' -ForegroundColor Cyan
$kts = 'android\app\build.gradle.kts'
$groovy = 'android\app\build.gradle'
if (Test-Path $kts) {
  $g = Read-Text $kts
  if ($g -notmatch 'isCoreLibraryDesugaringEnabled') {
    $g = ([regex]'compileOptions\s*\{').Replace($g, "compileOptions {`n        isCoreLibraryDesugaringEnabled = true", 1)
    $g += "`ndependencies {`n    coreLibraryDesugaring(`"com.android.tools:desugar_jdk_libs:2.1.4`")`n}`n"
    Write-Text $kts $g
  }
} elseif (Test-Path $groovy) {
  $g = Read-Text $groovy
  if ($g -notmatch 'coreLibraryDesugaringEnabled') {
    $g = ([regex]'compileOptions\s*\{').Replace($g, "compileOptions {`n        coreLibraryDesugaringEnabled true", 1)
    $g += "`ndependencies {`n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'`n}`n"
    Write-Text $groovy $g
  }
}

$props = 'android\gradle.properties'
if ((Read-Text $props) -notmatch 'kotlin.incremental') {
  # Pub cache (C:) and project (D:) on different drives breaks Kotlin incremental caches
  Add-Content $props "`nkotlin.incremental=false"
}

# ---------------------------------------------------------------- Windows
Write-Host '==> Windows runner' -ForegroundColor Cyan
$cm = 'windows\CMakeLists.txt'
$c = Read-Text $cm
if ($c -notmatch '_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS') {
  # flutter_local_notifications_windows uses <experimental/coroutine>; newer MSVC rejects it otherwise
  $c = $c.Replace('include(flutter/generated_plugins.cmake)',
    "add_compile_definitions(_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS)`ninclude(flutter/generated_plugins.cmake)")
  Write-Text $cm $c
}
$fw = 'windows\runner\flutter_window.cpp'
$t = Read-Text $fw
if ($t -match 'this->Show\(\);') {
  # window_manager decides when to show (lets us start hidden in the tray)
  Write-Text $fw $t.Replace('this->Show();', '// shown by window_manager')
}

$mainCpp = 'windows\runner\main.cpp'
$t = Read-Text $mainCpp
if ($t -notmatch 'ClementineSingleInstance') {
  $guard = @'

  // Single instance: focus the running Clementine (maybe hidden in the tray).
  HANDLE instance_mutex = ::CreateMutexW(nullptr, TRUE, L"ClementineSingleInstance");
  if (instance_mutex != nullptr && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    HWND existing = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Clementine");
    if (existing != nullptr) {
      ::ShowWindow(existing, SW_SHOW);
      ::ShowWindow(existing, SW_RESTORE);
      ::SetForegroundWindow(existing);
    }
    return EXIT_SUCCESS;
  }
'@
  $t = ([regex]'(wWinMain\([^)]*\)\s*\{)').Replace($t, "`$1$guard", 1)
  $t = $t.Replace('L"clementine"', 'L"Clementine"')
  Write-Text $mainCpp $t
}

# ---------------------------------------------------------------- deps + icons
Write-Host '==> pub get' -ForegroundColor Cyan
flutter pub get

if (-not (Test-Path assets\icon.png) -and (Get-Command node -ErrorAction SilentlyContinue)) {
  node tool\make_icons.mjs
}
Write-Host '==> app icons' -ForegroundColor Cyan
dart run flutter_launcher_icons

Write-Host ''
Write-Host 'Done!  Try:' -ForegroundColor Green
Write-Host '  flutter run -d windows'
Write-Host '  flutter run -d <your-phone>        (flutter devices)'
Write-Host '  flutter build apk --release         -> build\app\outputs\flutter-apk\app-release.apk'
Write-Host '  flutter build windows --release     -> build\windows\x64\runner\Release\'
