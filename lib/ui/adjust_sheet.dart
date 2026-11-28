import 'dart:math';

import 'package:flutter/material.dart';

import '../core/units.dart';
import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import 'item_avatar.dart';

/// Quick "how much is left?" window: fraction buttons, a percentage slider,
/// −/+ and typing — everything in one place, applied as you tap.
Future<void> showAdjust(BuildContext context, PantryItem item) async {
  final snap = store.snapshot();
  final before = item.qty;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _AdjustSheet(item),
  );
  if (item.qty != before) {
    toast('${item.label} · ${pretty(item.qty, item.unit)}', undo: snap);
  }
}

class _AdjustSheet extends StatefulWidget {
  const _AdjustSheet(this.item);
  final PantryItem item;

  @override
  State<_AdjustSheet> createState() => _AdjustSheetState();
}

class _AdjustSheetState extends State<_AdjustSheet> {
  PantryItem get p => widget.item;

  /// 100 % = what you had when the window opened (or one pack if it was empty).
  late final double _base = p.qty > 0 ? p.qty : (p.lastBuy ?? p.target ?? max(1.0, stepFor(p.unit)));
  late final _ctrl = TextEditingController(text: fmtNum(p.qty));

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _set(double v, {bool fromField = false}) {
    store.setQty(p, v);
    if (!fromField) _ctrl.text = fmtNum(p.qty);
    setState(() {});
  }

  Widget _quick(String label, double fraction) {
    final target = _base * fraction;
    final selected = (p.qty - target).abs() < 1e-6;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: selected ? C.brown : Colors.white,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _set(target),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(children: [
                Text(label,
                    style: TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w900, color: selected ? Colors.white : C.cocoa)),
                Text(pretty(target, p.unit),
                    maxLines: 1,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: selected ? Colors.white : C.muted)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pct = (_base <= 0 ? 0.0 : (p.qty / _base)).clamp(0.0, 1.0);
    final step = p.unit == 'serving' ? 1.0 : stepFor(p.unit);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            ItemAvatar(p, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                Text(tx('How much is left?', 'قديش باقي؟'), style: mutedStyle),
              ]),
            ),
            Text(p.isOut ? tx('out', 'خلص') : pretty(p.qty, p.unit),
                style: TextStyle(
                    fontSize: 22, fontWeight: FontWeight.w900, color: p.isOut ? C.blush : C.brown)),
          ]),
          const SizedBox(height: 18),
          Row(children: [
            _quick(tx('Empty', 'خلص'), 0),
            _quick('¼', 0.25),
            _quick('½', 0.5),
            _quick('¾', 0.75),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Text('${(pct * 100).round()}%',
                style: const TextStyle(fontWeight: FontWeight.w900, color: C.muted)),
            Expanded(
              child: Slider(
                value: pct,
                divisions: 20,
                activeColor: C.brown,
                inactiveColor: C.latte,
                onChanged: (v) => _set(_base * v),
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            IconButton.filledTonal(
              onPressed: p.isOut ? null : () => _set(max(0.0, p.qty - step)),
              icon: const Icon(Icons.remove_rounded),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _ctrl,
                textAlign: TextAlign.center,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                decoration: deco('0').copyWith(suffixText: unitLabel(p.unit)),
                onChanged: (v) {
                  final n = parseNum(v);
                  if (n != null) _set(n, fromField: true);
                },
              ),
            ),
            const SizedBox(width: 10),
            IconButton.filled(
              style: IconButton.styleFrom(backgroundColor: C.brown),
              onPressed: () => _set(p.qty + step),
              icon: const Icon(Icons.add_rounded),
            ),
          ]),
          const SizedBox(height: 16),
          FilledButton(onPressed: () => Navigator.pop(context), child: Text(tx('Done', 'تم'))),
        ],
      ),
    );
  }
}

