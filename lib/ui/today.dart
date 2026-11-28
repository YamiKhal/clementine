import 'package:flutter/material.dart';

import '../core/units.dart';
import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import 'kit.dart';
import 'meal_card.dart';
import 'settings_screen.dart';
import 'item_avatar.dart';
import 'sheets.dart';
import 'voice_sheet.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final now = DateTime.now();
          final today = dayOnly(now);
          final meals = store.planFor(today);
          final next = <(DateTime, List<PlanEntry>)>[];
          for (var i = 1; i <= 4; i++) {
            final d = addDays(today, i);
            final l = store.planFor(d).where((e) => e.status != 'skipped').toList();
            if (l.isNotEmpty) next.add((d, l));
          }
          final alerts = store.alerts();
          final table = store.tableItems();
          final ready = meals.isEmpty
              ? store.recipes.live.where(store.canMake).take(10).toList()
              : const <Recipe>[];

          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              _TodayHeader(
                now: now,
                actions: [
                  IconButton(
                    tooltip: tx('Voice add', 'إضافة بالصوت'),
                    onPressed: () => showVoiceAdd(context),
                    icon: const Icon(Icons.mic_none_rounded, color: C.muted),
                  ),
                  const SyncBadge(),
                  IconButton(
                    tooltip: tx('Settings', 'الإعدادات'),
                    icon: const Icon(Icons.tune_rounded, color: C.muted),
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const SettingsScreen())),
                  ),
                ],
              ),
              if (meals.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Soft(
                    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                    child: Column(children: [
                      const Text('🍽️', style: TextStyle(fontSize: 48)),
                      const SizedBox(height: 8),
                      Text(tx('Nothing planned today', 'ما في شي مخطط اليوم'),
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: () => showPlanSheet(context, day: today),
                        icon: const Icon(Icons.add_rounded),
                        label: Text(tx('Plan a meal', 'خطط وجبة')),
                      ),
                    ]),
                  ),
                )
              else ...[
                for (final m in meals)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                    child: MealCard(entry: m, big: true),
                  ),
                Center(
                  child: TextButton.icon(
                    onPressed: () => showPlanSheet(context, day: today),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(tx('Add another', 'أضف وجبة'), style: bold),
                  ),
                ),
              ],
              if (table.isNotEmpty) ...[
                SectionTitle(tx('On the table', 'عالسفرة')),
                SizedBox(
                  height: 92,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: table.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (context, i) => _TableChip(table[i]),
                  ),
                ),
              ],
              if (alerts.low.isNotEmpty || alerts.expiring.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: Soft(
                    onTap: () => tabIndex.value = alerts.expiring.isNotEmpty ? 3 : 4,
                    child: Row(children: [
                      const Text('🧺', style: TextStyle(fontSize: 26)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (alerts.low.isNotEmpty)
                              Text(tx('${alerts.low.length} running low', '${alerts.low.length} قربوا يخلصوا'), style: bold),
                            if (alerts.expiring.isNotEmpty)
                              Text(
                                '${tx('Use soon', 'استعملها قريباً')}: ${alerts.expiring.map((e) => e.label).take(3).join(tx(', ', '، '))}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: mutedStyle,
                              ),
                          ],
                        ),
                      ),
                      Icon(isAr ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, color: C.muted),
                    ]),
                  ),
                ),
              if (ready.isNotEmpty) ...[
                SectionTitle(tx('You can make ✨', 'بتقدر تطبخ ✨')),
                SizedBox(
                  height: 150,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: ready.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (context, i) => SizedBox(
                      width: 128,
                      child: Soft(
                        padding: EdgeInsets.zero,
                        onTap: () => openRecipe(context, ready[i].id),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: RecipeCover(ready[i], cacheWidth: 300, emojiSize: 40)),
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(ready[i].label,
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: bold),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              if (next.isNotEmpty) ...[
                SectionTitle(tx('Coming up', 'الأيام الجاية')),
                for (final (d, l) in next)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                    child: Soft(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      onTap: () => tabIndex.value = 1,
                      child: Row(children: [
                        SizedBox(
                          width: 88,
                          child: Text(friendlyDay(d),
                              style: const TextStyle(fontWeight: FontWeight.w900, color: C.brown)),
                        ),
                        Expanded(
                          child: Text(
                            l.map((e) => '${store.mealIcon(e)} ${store.mealName(e)}').join('   '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: bold,
                          ),
                        ),
                      ]),
                    ),
                  ),
              ],
            ],
          );
        },
      );
}

/// One tap = one portion used (yogurt, za'atar, leftovers…). Long-press = edit.
class _TableChip extends StatelessWidget {
  const _TableChip(this.item);
  final PantryItem item;

  @override
  Widget build(BuildContext context) {
    final p = item;
    final out = p.isOut;
    return SizedBox(
      width: 96,
      child: Soft(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
        radius: 20,
        color: out ? C.latte : Colors.white,
        onTap: out
            ? null
            : () {
                final snap = store.snapshot();
                store.useTable(p);
                toast(
                  p.isLeftover
                      ? tx('Enjoy the leftovers 🍱', 'صحتين 🍱')
                      : '${p.label}: ${tx('one portion used', 'انخصمت حصة')} · ${pretty(p.qty, p.unit)}',
                  undo: snap,
                );
              },
        onLongPress: () => showPantryEditor(context, p),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Opacity(opacity: out ? 0.4 : 1, child: ItemAvatar(p, size: 38)),
          const SizedBox(height: 4),
          Text(p.isLeftover ? (p.label.replaceFirst(RegExp(r'^(Leftover |بواقي )'), '')) : p.label,
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
          Text(out ? tx('out', 'خلص') : pretty(p.qty, p.unit),
              maxLines: 1,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: out ? C.blush : C.muted)),
        ]),
      ),
    );
  }
}

/// Compact top bar: little Clementine logo + the date in two light lines.
class _TodayHeader extends StatelessWidget {
  const _TodayHeader({required this.now, required this.actions});
  final DateTime now;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(18, 10, 8, 4),
        child: Row(children: [
          Image.asset('assets/icon.png', width: 36, height: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(weekdayLong(now.weekday),
                    style: const TextStyle(color: C.muted, fontWeight: FontWeight.w800, fontSize: 14)),
                Text('${now.day} ${monthName(now.month)}',
                    style: const TextStyle(color: C.muted, fontWeight: FontWeight.w600, fontSize: 13)),
              ],
            ),
          ),
          ...actions,
        ]),
      );
}
