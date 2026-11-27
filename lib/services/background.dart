import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';

import '../data/store.dart';
import '../i18n.dart';
import 'notifications.dart';
import 'updater.dart';

const _syncTask = 'clementine-sync';

/// Android background worker: every ~30 min (when online) pull family
/// changes, notify about them and refresh scheduled reminders.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      DartPluginRegistrant.ensureInitialized();
      final s = AppStore();
      await s.init();
      final l = s.settings.lang;
      appLang.value = (l == 'ar' || l == 'en') ? l : (PlatformDispatcher.instance.locale.languageCode == 'ar' ? 'ar' : 'en');
      await Notifs.init();
      await Updater.instance.checkAndNotify();
      if (!s.connected) return true;
      final changes = await s.sync();
      await Notifs.family(s, changes);
      await Notifs.reschedule(s);
    } catch (e) {
      debugPrint('background sync: $e');
    }
    return true;
  });
}

abstract final class Background {
  static Future<void> register() async {
    await Workmanager().initialize(callbackDispatcher);
    await Workmanager().registerPeriodicTask(
      _syncTask,
      _syncTask,
      frequency: const Duration(minutes: 30),
      constraints: Constraints(networkType: NetworkType.connected),
    );
  }
}
