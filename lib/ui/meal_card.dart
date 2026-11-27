import 'package:flutter/material.dart';

import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import 'kit.dart';
import 'sheets.dart';

/// A planned meal. Tap = open recipe, ✓ = we made it,
/// long-press / right-click = more (skip, move, remove).
class MealCard extends StatelessWidget {
  const MealCard({super.key, required this.entry, this.big = false});
  final PlanEntry entry;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final r = store.recipe(entry.recipeId);
    final cooked = entry.status == 'cooked';
    final skipped = entry.status == 'skipped';
    final missing = (r == null || cooked || skipped)
        ? const <String>[]
        : store.missingNames(r, entry.factor(r));

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('${slotEmoji[entry.slot] ?? ''} ${slotLabel(entry.slot)}',
            style: const TextStyle(color: C.muted, fontWeight: FontWeight.w800, fontSize: 12)),
        Text(
          store.mealName(entry),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: big ? 19 : 16,
            fontWeight: FontWeight.w900,
            decoration: skipped ? TextDecoration.lineThrough : null,
            color: skipped ? C.muted : C.cocoa,
          ),
        ),
        if (missing.isNotEmpty)
          Text(
            '${tx('Missing', 'ناقص')}: ${missing.take(3).join(tx(', ', '، '))}${missing.length > 3 ? '…' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: C.blush, fontWeight: FontWeight.w700, fontSize: 12),
          )
        else if (cooked)
          Text(
            '${tx('Made', 'انطبخت')}${(entry.cookedBy ?? '').isNotEmpty ? ' ${tx('by', 'من')} ${entry.cookedBy}' : ''} ✓',
            style: const TextStyle(color: C.sage, fontWeight: FontWeight.w800, fontSize: 12),
          )
        else if (r != null && !skipped)
          Text(tx('All set ✨', 'كل شي جاهز ✨'),
              style: const TextStyle(color: C.sage, fontWeight: FontWeight.w800, fontSize: 12)),
      ],
    );

    final Widget? action = (cooked || skipped)
        ? null
        : IconButton.filled(
            tooltip: tx('We made it', 'طبخناها'),
            style: IconButton.styleFrom(
              backgroundColor: C.brown,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.check_rounded),
            onPressed: () {
              if (r == null) {
                store.setStatus(entry, 'cooked');
              } else {
                showCookSheet(context, r, entry: entry);
              }
            },
          );

    void tap() {
      if (r != null) {
        openRecipe(context, r.id);
      } else {
        showMealMenu(context, entry);
      }
    }

    void more() => showMealMenu(context, entry);

    if (big && r != null && r.photos.isNotEmpty) {
      return Soft(
        padding: EdgeInsets.zero,
        onTap: tap,
        onLongPress: more,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(aspectRatio: 16 / 9, child: RepoImage(r.photos.first, cacheWidth: 900)),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
              child: Row(children: [Expanded(child: info), if (action != null) action]),
            ),
          ],
        ),
      );
    }

    final size = big ? 68.0 : 54.0;
    return Opacity(
      opacity: skipped ? 0.6 : 1,
      child: Soft(
        padding: const EdgeInsets.all(10),
        onTap: tap,
        onLongPress: more,
        child: Row(children: [
          r != null
              ? RecipeThumb(r, size: size)
              : Bubble(slotEmoji[entry.slot] ?? '🍽️', size: size),
          const SizedBox(width: 14),
          Expanded(child: info),
          if (action != null) action,
        ]),
      ),
    );
  }
}
