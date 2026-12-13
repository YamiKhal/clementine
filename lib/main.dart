import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'app.dart';
import 'globals.dart';
import 'i18n.dart';
import 'services/background.dart';
import 'services/bridge.dart';
import 'services/desktop.dart';
import 'services/notifications.dart';
import 'services/updater.dart';
import 'ui/item_avatar.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  await store.init();
  appLang.value = resolveLang(store.settings.lang);

  Notifs.onTap = handlePayload;
  await Notifs.init();
  store.onDataChanged = () {
    Notifs.reschedule(store);
    Bridge.updateWidget(store);
  };
  store.onIncoming = (changes) async {
    // On desktop, tell the family news only when the window is hidden.
    if (Platform.isWindows && !await Desktop.instance.isVisible()) {
      await Notifs.family(store, changes);
    }
  };

  if (Platform.isAndroid) {
    try {
      await Background.register();
    } catch (e) {
      debugPrint('background: $e');
    }
  }
  if (Platform.isWindows) {
    await Desktop.instance.init(startHidden: args.contains('--minimized'));
    unawaited(applyMcpSettings()); // only when turned on in Settings
  }

  // Android shortcuts / widget buttons / shared recipe links
  Bridge.onAction = handleAction;
  Bridge.onShare = handleShare;
  await Bridge.init();

  runApp(const ClementineApp());
  WidgetsBinding.instance.addPostFrameCallback((_) {
    Bridge.deliverInitial();
    recoverLostPhoto(); // photo taken while Android had closed the app
  });
  unawaited(Bridge.updateWidget(store));

  final launch = await Notifs.launchPayload();
  if (launch != null) handlePayload(launch);

  if (store.connected) {
    unawaited(store.sync());
    unawaited(Notifs.reschedule(store));
  }
  // New version on GitHub Releases? (banner in the app; tray/background notify)
  unawaited(Updater.instance.check());
}
