import 'dart:io';

import 'package:flutter/material.dart';

import 'data/store.dart';
import 'i18n.dart';
import 'services/desktop.dart';
import 'theme.dart';
import 'ui/recipe_detail.dart';
import 'ui/import_recipe.dart';
import 'ui/receipt_screen.dart';
import 'ui/scan_screen.dart';
import 'ui/shopping_mode.dart';
import 'ui/update_sheet.dart';
import 'ui/voice_sheet.dart';

final store = AppStore();

/// Saved language, or the device language when none was chosen.
String resolveLang(String saved) {
  if (saved == 'en' || saved == 'ar') return saved;
  return WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'ar' ? 'ar' : 'en';
}

Future<void> setLang(String lang) async {
  store.settings.lang = lang;
  await store.settings.save();
  appLang.value = lang;
}

/// Bottom navigation: 0 Today · 1 Plan · 2 Recipes · 3 Pantry · 4 Shop
final tabIndex = ValueNotifier<int>(0);

final navKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

/// Little floating message, optionally with Undo.
void toast(String msg, {Snapshot? undo}) {
  final m = messengerKey.currentState;
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w700)),
    duration: const Duration(seconds: 4),
    // Flutter keeps snackbars with an action open until tapped unless told otherwise.
    persist: false,
    action: undo == null
        ? null
        : SnackBarAction(
            label: tx('Undo', 'تراجع'),
            textColor: C.honey,
            onPressed: () => store.restore(undo),
          ),
  ));
}

void openRecipe(BuildContext context, String id) => Navigator.of(context)
    .push(MaterialPageRoute(builder: (_) => RecipeDetail(id: id)));

/// A notification was tapped.
void handlePayload(String? payload) {
  if (Platform.isWindows) Desktop.instance.show();
  navKey.currentState?.popUntil((r) => r.isFirst);
  if (payload == 'update') {
    final ctx = navKey.currentContext;
    if (ctx != null) showUpdateSheet(ctx);
    return;
  }
  tabIndex.value = switch (payload) {
    'plan' => 1,
    'pantry' => 3,
    'shop' => 4,
    _ => 0,
  };
}

/// App shortcut / widget button pressed.
void handleAction(String action) {
  navKey.currentState?.popUntil((r) => r.isFirst);
  final ctx = navKey.currentContext;
  if (!store.connected) return;
  switch (action) {
    case 'pantry':
      tabIndex.value = 3;
    case 'shop':
      tabIndex.value = 4;
    case 'shopmode':
      tabIndex.value = 4;
      if (ctx != null) openShoppingMode(ctx);
    case 'scan':
      tabIndex.value = 3;
      if (ctx != null && canScan) openScanner(ctx);
    case 'receipt':
      tabIndex.value = 3;
      if (ctx != null && canScanReceipt) scanReceipt(ctx);
    case 'voice':
      tabIndex.value = 0;
      if (ctx != null) showVoiceAdd(ctx);
    default:
      tabIndex.value = 0;
  }
}

/// Text shared into the app (a recipe link from the browser).
void handleShare(String text) {
  final ctx = navKey.currentContext;
  if (ctx == null || !store.connected) return;
  navKey.currentState?.popUntil((r) => r.isFirst);
  tabIndex.value = 2;
  importRecipe(ctx, text);
}
