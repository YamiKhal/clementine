import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../i18n.dart';
import 'desktop.dart';
import 'notifications.dart';

/// Public repo whose GitHub Releases are the family's single update source.
const kSourceRepo = 'YamiKhal/clementine';

/// Release asset names (made by tool/release.ps1).
const kApkAsset = 'clementine-android.apk';
const kWindowsAsset = 'clementine-windows.zip';

class AppRelease {
  AppRelease({
    required this.version,
    required this.notes,
    required this.pageUrl,
    this.apkUrl,
    this.windowsUrl,
  });

  final String version;
  final String notes;
  final String pageUrl;
  final String? apkUrl;
  final String? windowsUrl;

  /// Download for this device (null = nothing to install here).
  String? get assetUrl => Platform.isAndroid
      ? apkUrl
      : Platform.isWindows
          ? windowsUrl
          : null;
}

/// Watches GitHub Releases. Checks when the app opens / comes back, every few
/// hours in the tray (Windows) and in the background worker (Android).
class Updater extends ChangeNotifier {
  Updater._();
  static final instance = Updater._();

  String current = '';
  AppRelease? available;

  /// 0..1 while downloading, null otherwise.
  double? progress;
  String? error;
  DateTime? _lastCheck;
  bool _checking = false;

  bool get busy => progress != null;

  Future<void> init() async {
    if (current.isNotEmpty) return;
    try {
      current = (await PackageInfo.fromPlatform()).version;
    } catch (_) {
      current = '0.0.0';
    }
  }

  /// "1.10.0" > "1.9.2"
  static bool isNewer(String candidate, String installed) {
    List<int> parts(String v) => v
        .replaceFirst(RegExp(r'^[vV]'), '')
        .split('+')
        .first
        .split('.')
        .map((p) => int.tryParse(RegExp(r'^\d+').stringMatch(p) ?? '') ?? 0)
        .toList();
    final a = parts(candidate), b = parts(installed);
    for (var i = 0; i < 3; i++) {
      final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  /// Asks GitHub for the latest release. Throttled unless [force].
  Future<AppRelease?> check({bool force = false}) async {
    await init();
    if (_checking) return available;
    if (!force && _lastCheck != null && DateTime.now().difference(_lastCheck!) < const Duration(hours: 3)) {
      return available;
    }
    _checking = true;
    try {
      final r = await http.get(
        Uri.https('api.github.com', '/repos/$kSourceRepo/releases/latest'),
        headers: {
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
          'User-Agent': 'clementine-pantry-app',
        },
      ).timeout(const Duration(seconds: 15));
      _lastCheck = DateTime.now();
      if (r.statusCode != 200) return available; // 404 = no releases yet
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      if (j['draft'] == true || j['prerelease'] == true) return available;
      final version = (j['tag_name'] as String? ?? '').replaceFirst(RegExp(r'^[vV]'), '');
      String? asset(String name) {
        for (final a in (j['assets'] as List? ?? const [])) {
          if (a is Map && a['name'] == name) return a['browser_download_url'] as String?;
        }
        return null;
      }

      final rel = AppRelease(
        version: version,
        notes: (j['body'] as String? ?? '').trim(),
        pageUrl: j['html_url'] as String? ?? 'https://github.com/$kSourceRepo/releases',
        apkUrl: asset(kApkAsset),
        windowsUrl: asset(kWindowsAsset),
      );
      final next = (isNewer(version, current) && rel.assetUrl != null) ? rel : null;
      if (next?.version != available?.version) {
        available = next;
        notifyListeners();
      }
      return available;
    } catch (e) {
      debugPrint('update check: $e');
      return available;
    } finally {
      _checking = false;
    }
  }

  /// Background / tray: check and send one notification per new version.
  Future<void> checkAndNotify() async {
    final rel = await check();
    if (rel == null) return;
    final p = await SharedPreferences.getInstance();
    if (p.getString('updateNotified') == rel.version) return;
    await p.setString('updateNotified', rel.version);
    await Notifs.show(
      9100,
      tx('Update ready 🍊', 'في تحديث جديد 🍊'),
      tx('Clementine ${rel.version} is here — tap to update', 'كليمنتين ${rel.version} جاهز — اضغط للتحديث'),
      payload: 'update',
    );
  }

  /// Downloads the update for this device and installs it.
  Future<void> install() async {
    final rel = available;
    final url = rel?.assetUrl;
    if (rel == null || url == null || busy) return;
    error = null;
    progress = 0;
    notifyListeners();
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}${Platform.pathSeparator}${Platform.isAndroid ? kApkAsset : kWindowsAsset}');
      await _download(url, file);
      if (Platform.isAndroid) {
        progress = null;
        notifyListeners();
        // Android shows its own "Install update?" screen.
        final res = await OpenFilex.open(file.path, type: 'application/vnd.android.package-archive');
        if (res.type != ResultType.done) error = res.message;
      } else if (Platform.isWindows) {
        await _replaceWindowsInstall(file);
      }
    } catch (e) {
      error = tx('Update failed: $e', 'فشل التحديث: $e');
    } finally {
      progress = null;
      notifyListeners();
    }
  }

  Future<void> _download(String url, File to) async {
    final client = http.Client();
    try {
      final res = await client.send(http.Request('GET', Uri.parse(url)));
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      final total = res.contentLength ?? 0;
      var got = 0;
      final sink = to.openWrite();
      await for (final chunk in res.stream) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) {
          progress = got / total;
          notifyListeners();
        }
      }
      await sink.close();
    } finally {
      client.close();
    }
  }

  /// Windows: a small PowerShell helper waits for us to exit, unzips the new
  /// version into the install folder (retrying while files are still locked)
  /// and always starts Clementine again — the new version, or the old one if
  /// anything went wrong. Log: %TEMP%\clementine_update.log
  Future<void> _replaceWindowsInstall(File zip) async {
    final installDir = File(Platform.resolvedExecutable).parent.path;
    final script = File('${zip.parent.path}\\clementine_update.ps1');
    await script.writeAsString(_windowsUpdateScript);
    // NOTE: started in normal mode on purpose. ProcessStartMode.detached
    // children never run on Windows (that was the 1.2.0 bug); a normal child
    // keeps running after we exit.
    await Process.start(
      'powershell.exe',
      [
        '-NoProfile',
        '-NonInteractive',
        '-ExecutionPolicy', 'Bypass',
        '-WindowStyle', 'Hidden',
        '-File', script.path,
        '-Zip', zip.path,
        '-Dest', installDir,
        '-AppPid', '$pid',
      ],
    );
    await Future.delayed(const Duration(milliseconds: 600)); // let it get going
    await Desktop.instance.quit();
    exit(0);
  }

  static const _windowsUpdateScript = r'''
param([string]$Zip, [string]$Dest, [int]$AppPid)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$log = Join-Path $env:TEMP 'clementine_update.log'
function Log($m) { "$(Get-Date -Format s)  $m" | Out-File -FilePath $log -Append -Encoding utf8 }
$exe = Join-Path $Dest 'clementine.exe'
try {
  Log "update start: zip=$Zip dest=$Dest pid=$AppPid"
  for ($i = 0; $i -lt 60 -and (Get-Process -Id $AppPid -ErrorAction SilentlyContinue); $i++) {
    Start-Sleep -Milliseconds 500
  }
  Get-Process clementine -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -eq $exe } | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Milliseconds 500
  $stage = Join-Path $env:TEMP 'clementine_update_stage'
  if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
  # .NET unzip: Expand-Archive misbehaves on Windows PowerShell 5.1
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  [System.IO.Compression.ZipFile]::ExtractToDirectory($Zip, $stage)
  Log 'unzipped'
  & robocopy.exe $stage $Dest /E /R:20 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
  $rc = $LASTEXITCODE
  Log "robocopy exit $rc"
  if ($rc -ge 8) { throw "copy failed ($rc)" }
  Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $Zip -Force -ErrorAction SilentlyContinue
  Log 'update done'
} catch {
  Log "update FAILED: $_"
} finally {
  Start-Process -FilePath $exe -WorkingDirectory $Dest
  Log 'restarted'
}
''';
}
