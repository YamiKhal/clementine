import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/store.dart';
import '../i18n.dart';
import '../models.dart';

typedef Planned = ({
  int id,
  DateTime time,
  String title,
  String body,
  String channel,
  String payload,
});

/// Local notifications. Reminders are scheduled with the OS ahead of time
/// (next 14 days), so they fire even when the app is closed.
abstract final class Notifs {
  static final _p = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// Windows fallback: if OS scheduling is unavailable we fire from a timer
  /// while the app sits in the tray.
  static bool useTimers = false;
  static DateTime _lastTick = DateTime.now();

  static void Function(String? payload)? onTap;

  static const _brown = Color(0xFF8B5A3C);

  static NotificationDetails _details(String channel, String body) {
    final style = BigTextStyleInformation(body);
    final android = switch (channel) {
      'meals' => AndroidNotificationDetails('meals', tx('Meal reminders', 'تذكير الوجبات'),
          channelDescription: tx('What to cook today', 'شو نطبخ اليوم'),
          importance: Importance.high,
          priority: Priority.high,
          color: _brown,
          styleInformation: style),
      'pantry' => AndroidNotificationDetails('pantry', tx('Pantry', 'المؤونة'),
          channelDescription: tx('Low stock and things to use soon', 'أغراض قربت تخلص أو تنتهي'),
          color: _brown,
          styleInformation: style),
      _ => AndroidNotificationDetails('family', tx('Family updates', 'أخبار العيلة'),
          channelDescription: tx('When family plans or cooks something', 'لما حدا من العيلة يخطط أو يطبخ'),
          color: _brown,
          styleInformation: style),
    };
    return NotificationDetails(android: android);
  }

  static Future<void> init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    final settings = const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      windows: WindowsInitializationSettings(
        appName: 'Clementine',
        appUserModelId: 'Clementine.FamilyPantry',
        guid: '6f1c0f2e-8a4b-4c6e-9d3a-2b7e5c1a9f40',
      ),
    );
    try {
      await _p.initialize(
        settings,
        onDidReceiveNotificationResponse: (r) => onTap?.call(r.payload),
      );
      _ready = true;
    } catch (e) {
      debugPrint('notifications init: $e');
    }
  }

  static Future<void> requestPermission() async {
    if (!_ready || !Platform.isAndroid) return;
    await _p
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  /// Payload of the notification that cold-started the app, if any.
  static Future<String?> launchPayload() async {
    if (!_ready) return null;
    try {
      final d = await _p.getNotificationAppLaunchDetails();
      if (d == null || !d.didNotificationLaunchApp) return null;
      return d.notificationResponse?.payload;
    } catch (_) {
      return null;
    }
  }

  static Future<void> show(int id, String title, String body,
      {String channel = 'family', String payload = 'today'}) async {
    if (!_ready) return;
    try {
      await _p.show(id, title, body, _details(channel, body), payload: payload);
    } catch (e) {
      debugPrint('notify: $e');
    }
  }

  /// One-off notification at [when] (cooking timers). Falls back to an
  /// in-app timer when the OS can't schedule (Windows).
  static Future<void> at(int id, DateTime when, String title, String body) async {
    if (!_ready) return;
    try {
      await _p.zonedSchedule(
        id,
        title,
        body,
        tz.TZDateTime.from(when, tz.UTC),
        _details('meals', body),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: 'today',
      );
    } catch (_) {
      Timer(when.difference(DateTime.now()), () => show(id, title, body, channel: 'meals'));
    }
  }

  static Future<void> cancel(int id) async {
    try {
      await _p.cancel(id);
    } catch (_) {}
  }

  /// Everything we want to remind about in the next two weeks.
  static List<Planned> compute(AppStore s) {
    final st = s.settings;
    final now = DateTime.now();
    final out = <Planned>[];
    DateTime at(DateTime day, int mins) =>
        DateTime(day.year, day.month, day.day, mins ~/ 60, mins % 60);
    var lowIncluded = false;

    for (var d = 0; d < 14; d++) {
      final day = addDays(dayOnly(now), d);
      final meals = s.planFor(day).where((e) => e.status == 'planned').toList();

      if (st.remindMeals) {
        for (final slot in slots) {
          final inSlot = meals.where((m) => m.slot == slot).toList();
          if (inSlot.isEmpty) continue;
          final missing = <String>{};
          for (final m in inSlot) {
            final r = s.recipe(m.recipeId);
            if (r != null) missing.addAll(s.missingNames(r, m.factor(r)));
          }
          out.add((
            id: 1000 + d * 10 + max(0, slots.indexOf(slot)),
            time: at(day, st.slotTime(slot)),
            title: '${slotEmoji[slot]} ${slotLabel(slot)}: ${inSlot.map(s.mealName).join(tx(' & ', ' و '))}',
            body: missing.isEmpty
                ? tx('Everything is in the pantry ✨', 'كل الأغراض موجودة ✨')
                : '${tx('Missing', 'ناقص')}: ${missing.take(4).join(tx(', ', '، '))}',
            channel: 'meals',
            payload: 'today',
          ));
        }
      }

      if (st.askCooked && meals.any((m) => m.recipeId != null)) {
        out.add((
          id: 2000 + d,
          time: at(day, st.askAt),
          title: tx('Did you make ${meals.map(s.mealName).join(' & ')}? 🍽️', 'طبختوا ${meals.map(s.mealName).join(' و ')}؟ 🍽️'),
          body: tx('Tap to update the pantry', 'اضغط لتحديث المؤونة'),
          channel: 'meals',
          payload: 'today',
        ));
      }

      if (st.digest && d < 7) {
        final digestTime = at(day, st.digestAt);
        final parts = <String>[];
        final soon = <String>[];
        for (final p in s.pantry.live) {
          if (p.expires == null || p.isOut) continue;
          final left = daysBetween(day, parseDay(p.expires!));
          if (left == 0) soon.add('${p.label} (${tx('today', 'اليوم')})');
          if (left == 1) soon.add('${p.label} (${tx('tomorrow', 'بكرة')})');
        }
        if (soon.isNotEmpty) parts.add('${tx('Use soon', 'استعملها قريباً')}: ${soon.join(tx(', ', '، '))}');
        if (!lowIncluded && digestTime.isAfter(now)) {
          lowIncluded = true;
          final low = s.pantry.live.where((p) => p.needsRestock).map((p) => p.label).toList();
          if (low.isNotEmpty) {
            parts.add('${tx('Running low', 'قرب يخلص')}: ${low.take(5).join(tx(', ', '، '))}${low.length > 5 ? '…' : ''}');
          }
        }
        if (parts.isNotEmpty) {
          out.add((
            id: 3000 + d,
            time: digestTime,
            title: tx('🧺 Pantry check', '🧺 فحص المؤونة'),
            body: parts.join('\n'),
            channel: 'pantry',
            payload: 'pantry',
          ));
        }
      }
    }
    return out;
  }

  /// Cancels our pending reminders and schedules fresh ones.
  static Future<void> reschedule(AppStore s) async {
    if (!_ready) return;
    final st = s.settings;
    for (final id in st.scheduledIds) {
      try {
        await _p.cancel(id);
      } catch (_) {}
    }
    final ids = <int>[];
    if (!useTimers) {
      final soon = DateTime.now().add(const Duration(seconds: 20));
      for (final n in compute(s)) {
        if (!n.time.isAfter(soon)) continue;
        try {
          await _p.zonedSchedule(
            n.id,
            n.title,
            n.body,
            tz.TZDateTime.from(n.time, tz.UTC),
            _details(n.channel, n.body),
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            payload: n.payload,
          );
          ids.add(n.id);
        } catch (e) {
          debugPrint('schedule: $e');
          if (Platform.isWindows) {
            useTimers = true;
            break;
          }
        }
      }
    }
    st.scheduledIds = ids;
    await st.save();
  }

  /// Called every ~30 s on desktop. Only does work in timer-fallback mode.
  static Future<void> tick(AppStore s) async {
    final now = DateTime.now();
    if (useTimers) {
      for (final n in compute(s)) {
        if (n.time.isAfter(_lastTick) && !n.time.isAfter(now)) {
          await show(n.id, n.title, n.body, channel: n.channel, payload: n.payload);
        }
      }
    }
    _lastTick = now;
  }

  /// "Mom planned Lasagna for Friday" style updates from other devices.
  static Future<void> family(AppStore s, List<Change> changes) async {
    if (!s.settings.family) return;
    final me = s.settings.name;
    final lines = <String>[];
    for (final c in changes) {
      final e = c.after;
      if (e.deleted || e.by.isEmpty || e.by == me) continue;
      if (e is PlanEntry) {
        final before = c.before as PlanEntry?;
        final name = s.mealName(e);
        if (e.status == 'cooked' && before?.status != 'cooked') {
          lines.add(tx('${e.cookedBy ?? e.by} made $name 🎉', '${e.cookedBy ?? e.by} طبخ $name 🎉'));
        } else if (before == null && e.status == 'planned') {
          lines.add(tx('${e.by} planned $name for ${friendlyDay(parseDay(e.date))}', '${e.by} خطط $name ليوم ${friendlyDay(parseDay(e.date))}'));
        }
      } else if (e is Recipe && c.before == null) {
        lines.add(tx('${e.by} saved a new recipe: ${e.label} 📖', '${e.by} أضاف وصفة جديدة: ${e.label} 📖'));
      } else if (e is ShopItem && c.before == null) {
        lines.add(tx('${e.by} added ${e.label} to the list 🛒', '${e.by} أضاف ${e.label} للقائمة 🛒'));
      }
    }
    if (lines.isEmpty) return;
    await show(
      4000 + DateTime.now().second * 7 % 500,
      lines.length == 1 ? tx('Clementine 🍊', 'كليمنتين 🍊') : tx('${lines.length} family updates 🍊', '${lines.length} أخبار من العيلة 🍊'),
      lines.take(6).join('\n'),
      channel: 'family',
      payload: changes.any((c) => c.after is ShopItem) ? 'shop' : 'plan',
    );
  }
}
