import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../data/store.dart';
import '../i18n.dart';
import '../models.dart';

/// Android glue (MainActivity.kt / TodayWidget.kt):
///  • app-icon shortcuts  → [onAction] ('pantry' | 'shop' | 'voice' | 'scan')
///  • "Share to Clementine" from a browser → [onShare] (text with a link)
///  • home-screen widget data
abstract final class Bridge {
  static const _ch = MethodChannel('clementine/bridge');
  static void Function(String action)? onAction;
  static void Function(String text)? onShare;

  static Future<void> init() async {
    if (!Platform.isAndroid) return;
    _ch.setMethodCallHandler((call) async {
      final arg = call.arguments as String?;
      if (arg == null) return;
      if (call.method == 'action') onAction?.call(arg);
      if (call.method == 'share') onShare?.call(arg);
    });
  }

  /// Action / shared text that launched the app (call once the UI is up).
  static Future<void> deliverInitial() async {
    if (!Platform.isAndroid) return;
    try {
      final m = await _ch.invokeMapMethod<String, dynamic>('initial');
      final a = m?['action'] as String?, s = m?['share'] as String?;
      if (a != null) onAction?.call(a);
      if (s != null) onShare?.call(s);
    } catch (_) {}
  }

  /// Pushes the next 7 days of meals + shopping count to the widget.
  static Future<void> updateWidget(AppStore s) async {
    if (!Platform.isAndroid) return;
    try {
      final today = dayOnly(DateTime.now());
      final days = <String, String>{};
      for (var i = 0; i < 7; i++) {
        final d = addDays(today, i);
        final meals = s.planFor(d).where((e) => e.status != 'skipped').toList();
        if (meals.isEmpty) continue;
        days[dayKey(d)] = meals
            .map((e) => '${e.status == 'cooked' ? '✓' : s.mealIcon(e)} ${s.mealName(e)}')
            .join('\n');
      }
      await _ch.invokeMethod('updateWidget', jsonEncode({
        'days': days,
        'shop': s.shoppingLines().length,
        'rtl': isAr,
        'labels': {
          'today': tx('Today', 'اليوم'),
          'nothing': tx('Nothing planned yet', 'ما في شي مخطط'),
          'shop': tx('to buy', 'للشراء'),
        },
      }));
    } catch (_) {}
  }
}
