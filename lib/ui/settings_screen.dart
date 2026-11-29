import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/github.dart';
import '../data/settings.dart';
import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../services/desktop.dart';
import '../services/notifications.dart';
import '../theme.dart';
import 'bilingual.dart';
import 'kit.dart';
import 'update_sheet.dart';
import '../services/updater.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _name = TextEditingController(text: store.settings.name);
  bool? _startup;

  Settings get s => store.settings;

  @override
  void initState() {
    super.initState();
    if (Platform.isWindows) {
      Desktop.instance.startupEnabled().then((v) {
        if (mounted) setState(() => _startup = v);
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    setState(() {});
    await s.save();
    await Notifs.reschedule(store);
  }

  Widget _section(String title, List<Widget> children) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 20, 8, 8),
              child: Text(title.toUpperCase(),
                  style: const TextStyle(
                      color: C.muted, fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 1.2)),
            ),
          Soft(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(children: children)),
        ],
      );

  Widget _switch(String title, bool value, ValueChanged<bool> set) => SwitchListTile(
        value: value,
        title: Text(title, style: bold),
        onChanged: (v) {
          set(v);
          _apply();
        },
      );

  Widget _time(String label, int minutes, ValueChanged<int> set) => ListTile(
        contentPadding: const EdgeInsetsDirectional.only(start: 32, end: 16),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        trailing: Pill(fmtTime(minutes)),
        onTap: () async {
          final t = await showTimePicker(
            context: context,
            initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
          );
          if (t != null) {
            set(t.hour * 60 + t.minute);
            _apply();
          }
        },
      );

  Future<void> _replaceToken() async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.cream,
        title: Text(tx('New GitHub token', 'رمز GitHub جديد'), style: const TextStyle(fontWeight: FontWeight.w900)),
        content: TextField(
          controller: c,
          obscureText: true,
          autofocus: true,
          decoration: deco('github_pat_…', icon: Icons.key_rounded),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tx('Cancel', 'إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tx('Save', 'حفظ'))),
        ],
      ),
    );
    final token = c.text.trim();
    disposeLater([c]);
    if (ok == true && token.isNotEmpty) {
      await store.replaceToken(token);
      toast(store.syncError ?? tx('Token updated ✓', 'تم تحديث الرمز ✓'));
    }
  }

  Future<void> _disconnect() async {
    if (!await confirm(context, tx('Disconnect this device?', 'فصل هالجهاز؟'), action: tx('Disconnect', 'افصل'))) return;
    await store.disconnect();
    await Notifs.reschedule(store); // no data left → just cancels pending reminders
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  String _ago(DateTime t) {
    final m = DateTime.now().difference(t).inMinutes;
    if (m < 1) return tx('just now', 'هلأ');
    if (m < 60) return tx('$m min ago', 'قبل $m دقيقة');
    return tx('at ${fmtTime(t.hour * 60 + t.minute)}', 'الساعة ${fmtTime(t.hour * 60 + t.minute)}');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          backgroundColor: C.cream,
          surfaceTintColor: Colors.transparent,
          title: Text(tx('Settings', 'الإعدادات'), style: const TextStyle(fontWeight: FontWeight.w900)),
        ),
        body: ListenableBuilder(
          listenable: store,
          builder: (context, _) => Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                children: [
                  _section(tx('Language', 'اللغة'), [
                    ListTile(
                      leading: const Icon(Icons.language_rounded, color: C.brown),
                      title: Text(tx('App language', 'لغة التطبيق'), style: bold),
                      trailing: const LangButton(),
                    ),
                    SwitchListTile(
                      value: s.onlineTranslate,
                      title: Text(tx('Auto-translate names', 'ترجمة الأسماء تلقائياً'), style: bold),
                      subtitle: Text(tx('Before syncing, new names get their other language (online, once, shared with the family). You can always type it yourself with 🌐.',
                          'قبل المزامنة، الأسماء الجديدة بتنترجم للغة التانية (أونلاين، مرة وحدة، وبتنشارك مع العيلة). وبتقدر تكتبها بنفسك من 🌐.')),
                      onChanged: (v) {
                        s.onlineTranslate = v;
                        _apply();
                      },
                    ),
                  ]),
                  _section(tx('You', 'أنت'), [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: TextField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        decoration: deco(tx('Your name', 'اسمك'), icon: Icons.face_rounded)
                            .copyWith(fillColor: C.cream),
                        onChanged: (v) {
                          s.name = v.trim();
                          s.save();
                        },
                      ),
                    ),
                  ]),
                  _section(tx('Meals we plan', 'الوجبات اللي منخطط لها'), [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                      child: Wrap(runSpacing: 6, children: [
                        for (final slot in slots)
                          cuteChip(
                            '${slotEmoji[slot]} ${slotLabel(slot)}',
                            selected: store.settings.mealSlots.contains(slot),
                            onTap: () {
                              final next = [...store.settings.mealSlots];
                              next.contains(slot) ? next.remove(slot) : next.add(slot);
                              if (next.isEmpty) return;
                              store.setMealSlots(next);
                              setState(() {});
                            },
                          ),
                      ]),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: Text(
                        tx('Only these show up when planning, in "Plan my week" and in reminders. Everyday things like yogurt or cheese: mark them "On the table" in the pantry.',
                            'بس هدول بيبينوا بالتخطيط، بـ"خطط أسبوعي" وبالتذكيرات. الأشياء اليومية متل اللبن والجبنة: علّمها "عالسفرة" بالمؤونة.'),
                        style: const TextStyle(color: C.muted, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ]),
                  _section(tx('Reminders', 'التذكيرات'), [
                    _switch(tx('🍳  Meal reminders', '🍳  تذكير الوجبات'), s.remindMeals, (v) => s.remindMeals = v),
                    if (s.remindMeals) ...[
                      _time(slotLabel('breakfast'), s.breakfastAt, (v) => s.breakfastAt = v),
                      _time(slotLabel('lunch'), s.lunchAt, (v) => s.lunchAt = v),
                      _time(slotLabel('snack'), s.snackAt, (v) => s.snackAt = v),
                      _time(slotLabel('dinner'), s.dinnerAt, (v) => s.dinnerAt = v),
                    ],
                    _switch(tx('🍽️  Ask if we cooked', '🍽️  اسألني إذا طبخنا'), s.askCooked, (v) => s.askCooked = v),
                    if (s.askCooked) _time(tx('Ask at', 'اسأل الساعة'), s.askAt, (v) => s.askAt = v),
                    _switch(tx('🧺  Morning pantry check', '🧺  فحص المؤونة الصبح'), s.digest, (v) => s.digest = v),
                    if (s.digest) _time(tx('At', 'الساعة'), s.digestAt, (v) => s.digestAt = v),
                    _switch(tx('👪  Family updates', '👪  أخبار العيلة'), s.family, (v) => s.family = v),
                    ListTile(
                      leading: const Icon(Icons.notifications_active_outlined, color: C.brown),
                      title: Text(tx('Send a test notification', 'أرسل إشعار تجريبي'), style: bold),
                      onTap: () async {
                        await Notifs.requestPermission();
                        await Notifs.show(9999, tx('Hi from Clementine 🍊', 'مرحبا من كليمنتين 🍊'), tx('Notifications work!', 'الإشعارات شغالة!'));
                      },
                    ),
                  ]),
                  _section(tx('Family sync', 'مزامنة العيلة'), [
                    ListTile(
                      leading: const Icon(Icons.cloud_outlined, color: C.brown),
                      title: Text(store.repoLabel, style: bold),
                      subtitle: Text(store.syncError ??
                          (store.lastSync == null ? tx('Not synced yet', 'ما تزامن بعد') : '${tx('Synced', 'تزامن')} ${_ago(store.lastSync!)}')),
                      trailing: const SyncBadge(),
                    ),
                    ListTile(
                      leading: const Icon(Icons.group_add_rounded, color: C.brown),
                      title: Text(tx('Invite family', 'ادعُ العيلة'), style: bold),
                      subtitle: Text(tx('Copies a code to paste on their device', 'بينسخ رمز يلصقوه على جهازهم')),
                      onTap: () {
                        Clipboard.setData(
                            ClipboardData(text: Invite(s.owner, s.repo, s.token).encode()));
                        toast(tx('Invite code copied 📋 Send it privately', 'انسخ رمز الدعوة 📋 ابعته بشكل خاص'));
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.key_rounded, color: C.brown),
                      title: Text(tx('Replace GitHub token', 'تغيير رمز GitHub'), style: bold),
                      onTap: _replaceToken,
                    ),
                  ]),
                  if (Platform.isWindows)
                    _section('Windows', [
                      SwitchListTile(
                        value: _startup ?? false,
                        title: Text(tx('Start with Windows', 'شغّل مع ويندوز'), style: bold),
                        subtitle: Text(tx('Waits quietly in the tray for reminders', 'بيستنى بهدوء بالخلفية للتذكيرات')),
                        onChanged: _startup == null
                            ? null
                            : (v) async {
                                await Desktop.instance.setStartup(v);
                                setState(() => _startup = v);
                              },
                      ),
                    ]),
                  _section(tx('App', 'التطبيق'), [
                    ListenableBuilder(
                      listenable: Updater.instance,
                      builder: (context, _) {
                        final u = Updater.instance;
                        return ListTile(
                          leading: const Icon(Icons.system_update_alt_rounded, color: C.brown),
                          title: Text(
                              u.available != null
                                  ? tx('Update ${u.available!.version} available ✨', 'في تحديث ${u.available!.version} ✨')
                                  : tx('Check for updates', 'تحقق من التحديثات'),
                              style: bold),
                          subtitle: Text(tx('Version ${u.current}', 'النسخة ${u.current}')),
                          onTap: () async {
                            await u.check(force: true);
                            if (context.mounted) showUpdateSheet(context);
                          },
                        );
                      },
                    ),
                  ]),
                  _section('', [
                    ListTile(
                      leading: const Icon(Icons.logout_rounded, color: C.blush),
                      title: Text(tx('Disconnect this device', 'فصل هالجهاز'),
                          style: const TextStyle(color: C.blush, fontWeight: FontWeight.w800)),
                      onTap: _disconnect,
                    ),
                  ]),
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: Center(
                      child: Text(tx('Clementine · made with 🧡', 'كليمنتين · معمول بحب 🧡'),
                          style: const TextStyle(color: C.muted, fontSize: 12)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
