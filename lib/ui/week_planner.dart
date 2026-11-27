import 'package:flutter/material.dart';

import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import 'kit.dart';

typedef _Pick = ({DateTime day, String slot, Recipe recipe});

/// ✨ Plan my week: fills empty meal slots with suggestions (what you can
/// make, what's about to expire, favourites, not cooked lately).
/// Swap or drop any row, then plan them all with one tap.
Future<void> showWeekPlanner(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _WeekPlanner(),
    );

class _WeekPlanner extends StatefulWidget {
  const _WeekPlanner();

  @override
  State<_WeekPlanner> createState() => _WeekPlannerState();
}

class _WeekPlannerState extends State<_WeekPlanner> {
  late final List<_Pick> _picks = store.suggestWeek();

  void _swap(int i) {
    final p = _picks[i];
    final used = {for (final x in _picks) x.recipe.id};
    final alt = store.alternative(p.recipe, used) ?? store.alternative(p.recipe, {});
    if (alt != null) setState(() => _picks[i] = (day: p.day, slot: p.slot, recipe: alt));
  }

  void _planAll() {
    final snap = store.snapshot();
    for (final p in _picks) {
      store.addPlan(p.day, p.slot, recipeId: p.recipe.id);
    }
    Navigator.pop(context);
    toast(tx('${_picks.length} meals planned ✨', 'تخططت ${_picks.length} وجبات ✨'), undo: snap);
  }

  @override
  Widget build(BuildContext context) {
    final empty = store.recipes.live.isEmpty;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text(tx('✨ Plan my week', '✨ خطط أسبوعي'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Text(
              tx('Based on what\'s at home, what expires soon and your favourites.',
                  'حسب الموجود بالبيت، اللي قرب ينتهي، والمفضلة.'),
              style: mutedStyle,
            ),
          ),
          if (_picks.isEmpty)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Text(
                empty
                    ? tx('Add a few recipes first 📖', 'أضف كم وصفة أول 📖')
                    : tx('Your week is already planned 🎉', 'أسبوعك مخطط 🎉'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
            )
          else
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: _picks.length,
                itemBuilder: (context, i) {
                  final p = _picks[i];
                  final ready = store.canMake(p.recipe);
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Soft(
                      padding: const EdgeInsetsDirectional.fromSTEB(10, 8, 4, 8),
                      child: Row(children: [
                        RecipeThumb(p.recipe, size: 48),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${friendlyDay(p.day)} · ${slotEmoji[p.slot]} ${slotLabel(p.slot)}',
                                style: const TextStyle(color: C.muted, fontWeight: FontWeight.w800, fontSize: 12)),
                            Text(p.recipe.label, style: bold, maxLines: 1, overflow: TextOverflow.ellipsis),
                            if (ready)
                              Text(tx('Ready to cook ✨', 'جاهزة للطبخ ✨'),
                                  style: const TextStyle(color: C.sage, fontWeight: FontWeight.w800, fontSize: 12)),
                          ]),
                        ),
                        IconButton(
                          tooltip: tx('Something else', 'شي تاني'),
                          onPressed: () => _swap(i),
                          icon: const Icon(Icons.shuffle_rounded, color: C.brown),
                        ),
                        IconButton(
                          tooltip: tx('Leave empty', 'اتركها فاضية'),
                          onPressed: () => setState(() => _picks.removeAt(i)),
                          icon: const Icon(Icons.close_rounded, color: C.muted),
                        ),
                      ]),
                    ),
                  );
                },
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: FilledButton.icon(
              onPressed: _picks.isEmpty ? () => Navigator.pop(context) : _planAll,
              icon: Icon(_picks.isEmpty ? Icons.close_rounded : Icons.event_available_rounded),
              label: Text(_picks.isEmpty
                  ? tx('Close', 'سكّر')
                  : tx('Plan these ${_picks.length}', 'خطط هدول الـ${_picks.length}')),
            ),
          ),
        ],
      ),
    );
  }
}
