import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../globals.dart';
import 'notifications.dart';
import 'updater.dart';
import '../i18n.dart';

/// Windows: closing the window hides it to the tray so reminders and
/// family updates keep arriving. Optional start-with-Windows (hidden).
class Desktop with WindowListener, TrayListener {
  Desktop._();
  static final instance = Desktop._();

  Timer? _tick, _sync, _update;

  Future<void> init({required bool startHidden}) async {
    await windowManager.ensureInitialized();
    final options = const WindowOptions(
      size: Size(480, 860),
      minimumSize: Size(380, 600),
      center: true,
      title: 'Clementine',
      backgroundColor: Color(0xFFFBF5EE),
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      if (!startHidden) {
        await windowManager.show();
        await windowManager.focus();
      }
    });
    await windowManager.setPreventClose(true);
    windowManager.addListener(this);

    try {
      await trayManager.setIcon('assets/tray.ico');
      await trayManager.setToolTip('Clementine');
      await trayManager.setContextMenu(Menu(items: [
        MenuItem(key: 'open', label: 'Open Clementine'),
        MenuItem(key: 'sync', label: 'Sync now'),
        MenuItem.separator(),
        MenuItem(key: 'quit', label: 'Quit'),
      ]));
      trayManager.addListener(this);
    } catch (e) {
      debugPrint('tray: $e');
    }

    launchAtStartup.setup(
      appName: 'Clementine',
      appPath: Platform.resolvedExecutable,
      args: ['--minimized'],
    );

    _tick = Timer.periodic(const Duration(seconds: 30), (_) => Notifs.tick(store));
    _sync = Timer.periodic(const Duration(minutes: 5), (_) => store.sync());
    _update = Timer.periodic(const Duration(hours: 4), (_) => Updater.instance.checkAndNotify());
  }

  Future<void> show() async {
    await windowManager.show();
    await windowManager.focus();
  }

  Future<bool> isVisible() => windowManager.isVisible();

  Future<bool> startupEnabled() => launchAtStartup.isEnabled();

  Future<void> setStartup(bool on) =>
      on ? launchAtStartup.enable() : launchAtStartup.disable();

  Future<void> quit() async {
    _tick?.cancel();
    _sync?.cancel();
    _update?.cancel();
    await mcp.stop();
    await trayManager.destroy();
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
  }

  @override
  void onWindowClose() async {
    await windowManager.hide();
    final s = store.settings;
    if (!s.trayHintShown) {
      s.trayHintShown = true;
      await s.save();
      await Notifs.show(9001, tx('Still here 🍊', 'أنا هون 🍊'),
          tx('Clementine keeps running in the tray for reminders. Right-click the tray icon to quit.',
              'كليمنتين شغّال بالخلفية للتذكيرات. كبسة يمين على الأيقونة للإغلاق.'));
    }
  }

  @override
  void onTrayIconMouseDown() => show();

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'open':
        show();
      case 'sync':
        store.sync();
      case 'quit':
        quit();
    }
  }
}
