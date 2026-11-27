import 'package:flutter/material.dart';

import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import 'kit.dart';
import 'meal_card.dart';
import 'sheets.dart';
import 'week_planner.dart';

class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key});

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _sel = dayOnly(DateTime.now());

  void _shift(int months) =>
      setState(() => _month = DateTime(_month.year, _month.month + months));

  void _today() => setState(() {
        final n = DateTime.now();
        _month = DateTime(n.year, n.month);
        _sel = dayOnly(n);
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton(
          heroTag: 'plan-fab',
          tooltip: tx('Add meal', 'أضف وجبة'),
          onPressed: () => showPlanSheet(context, day: _sel),
          child: const Icon(Icons.add_rounded),
        ),
        body: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final byDay = store.planByDay();
            final meals = byDay[dayKey(_sel)] ?? const <PlanEntry>[];
            return ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                Header(
                  tx('Plan', 'الخطة'),
                  emoji: '📅',
                  subtitle: '${monthName(_month.month)} ${_month.year}',
                  actions: [
                    IconButton(
                        tooltip: tx('Plan my week', 'خطط أسبوعي'),
                        onPressed: () => showWeekPlanner(context),
                        icon: const Icon(Icons.auto_awesome_rounded, color: C.caramel)),
                    IconButton(
                        tooltip: tx('Previous month', 'الشهر السابق'),
                        onPressed: () => _shift(-1),
                        icon: Icon(isAr ? Icons.chevron_right_rounded : Icons.chevron_left_rounded)),
                    IconButton(
                        tooltip: tx('Today', 'اليوم'),
                        onPressed: _today,
                        icon: const Icon(Icons.today_rounded, color: C.muted)),
                    IconButton(
                        tooltip: tx('Next month', 'الشهر الجاي'),
                        onPressed: () => _shift(1),
                        icon: Icon(isAr ? Icons.chevron_left_rounded : Icons.chevron_right_rounded)),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: GestureDetector(
                    onHorizontalDragEnd: (d) {
                      final v = d.primaryVelocity ?? 0;
                      if (v.abs() > 250) _shift((v < 0) != isAr ? 1 : -1);
                    },
                    child: Soft(
                      padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
                      child: _grid(byDay),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: Text(friendlyDay(_sel, long: true),
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                ),
                if (meals.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(children: [
                      const Text('🫙', style: TextStyle(fontSize: 38)),
                      const SizedBox(height: 6),
                      Text(tx('Nothing planned · tap +', 'ما في شي مخطط · اضغط +'), style: mutedStyle),
                    ]),
                  )
                else
                  for (final m in meals)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 5, 16, 5),
                      child: MealCard(entry: m),
                    ),
              ],
            );
          },
        ),
      );

  Widget _grid(Map<String, List<PlanEntry>> byDay) {
    final first = DateTime(_month.year, _month.month);
    final lead = first.weekday - 1; // weeks start Monday
    final count = DateTime(_month.year, _month.month + 1, 0).day;
    final cells = ((lead + count + 6) ~/ 7) * 7;
    final today = dayOnly(DateTime.now());

    return Column(children: [
      Row(children: [
        for (final w in weekdayLetters)
          Expanded(
            child: Center(
              child: Text(w,
                  style: const TextStyle(
                      color: C.muted, fontWeight: FontWeight.w900, fontSize: 12)),
            ),
          ),
      ]),
      const SizedBox(height: 6),
      GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: cells,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7, mainAxisExtent: 50),
        itemBuilder: (context, i) {
          final n = i - lead + 1;
          if (n < 1 || n > count) return const SizedBox.shrink();
          final d = DateTime(_month.year, _month.month, n);
          final entries = byDay[dayKey(d)] ?? const <PlanEntry>[];
          final sel = d == _sel;
          final isToday = d == today;
          return Padding(
            padding: const EdgeInsets.all(2),
            child: Material(
              color: sel ? C.brown : (isToday ? C.latte : Colors.transparent),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => setState(() => _sel = d),
                onDoubleTap: () => showPlanSheet(context, day: d),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('$n',
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: sel ? Colors.white : C.cocoa)),
                    const SizedBox(height: 3),
                    SizedBox(
                      height: 6,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (final e in entries.take(3))
                            Container(
                              width: 6,
                              height: 6,
                              margin: const EdgeInsets.symmetric(horizontal: 1.5),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: sel
                                    ? Colors.white
                                    : (e.status == 'cooked' ? C.sage : C.caramel),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ]);
  }
}
