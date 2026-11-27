import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/emoji.dart';
import '../core/units.dart';
import '../data/store.dart';
import '../globals.dart';
import '../i18n.dart';
import '../theme.dart';

Future<void> openShoppingMode(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ShoppingMode()));

/// In the shop: big checklist by aisle, screen stays on, ticks survive the
/// app closing. "Done" moves everything ticked into the pantry at once.
class ShoppingMode extends StatefulWidget {
  const ShoppingMode({super.key});

  @override
  State<ShoppingMode> createState() => _ShoppingModeState();
}

class _ShoppingModeState extends State<ShoppingMode> {
  static const _prefsKey = 'cart';
  Set<String> _cart = {};
  SharedPreferences? _p;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable().catchError((_) {});
    SharedPreferences.getInstance().then((p) {
      _p = p;
      if (mounted) setState(() => _cart = (p.getStringList(_prefsKey) ?? const []).toSet());
    });
  }

  @override
  void dispose() {
    WakelockPlus.disable().catchError((_) {});
    super.dispose();
  }

  void _toggle(String key) {
    setState(() => _cart.contains(key) ? _cart.remove(key) : _cart.add(key));
    _p?.setStringList(_prefsKey, _cart.toList());
  }

  void _done(List<ShopLine> lines) {
    final picked = lines.where((l) => _cart.contains(AppStore.lineKey(l))).toList();
    if (picked.isEmpty) {
      Navigator.pop(context);
      return;
    }
    final snap = store.snapshot();
    final n = store.buyAll(picked);
    _cart.clear();
    _p?.remove(_prefsKey);
    Navigator.pop(context);
    toast(tx('$n things put away in the pantry 🧺', '$n أغراض انحطوا بالمؤونة 🧺'), undo: snap);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final lines = store.shoppingLines();
          // group by pantry category ("aisle")
          final groups = <String, List<ShopLine>>{};
          for (final l in lines) {
            final cat = store.findPantry(l.name, l.ar)?.category ?? guessCategory(l.name);
            (groups[cat] ??= []).add(l);
          }
          final order = [for (final c in categories) if (groups.containsKey(c)) c];
          final got = lines.where((l) => _cart.contains(AppStore.lineKey(l))).length;

          return Scaffold(
            appBar: AppBar(
              backgroundColor: C.cream,
              surfaceTintColor: Colors.transparent,
              title: Text(tx('🛒 Shopping', '🛒 تسوّق'), style: const TextStyle(fontWeight: FontWeight.w900)),
              actions: [
                Center(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(end: 16),
                    child: Text('$got / ${lines.length}',
                        style: const TextStyle(fontWeight: FontWeight.w900, color: C.brown, fontSize: 16)),
                  ),
                ),
              ],
            ),
            body: lines.isEmpty
                ? Center(
                    child: Text(tx('Nothing to buy 🎉', 'ما في شي لازم نشتريه 🎉'),
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 120),
                    children: [
                      for (final cat in order) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 16, 10, 6),
                          child: Text('${categoryEmoji[cat]}  ${categoryLabel(cat)}',
                              style: const TextStyle(fontWeight: FontWeight.w900, color: C.muted)),
                        ),
                        for (final l in groups[cat]!) _row(l),
                      ],
                    ],
                  ),
            bottomNavigationBar: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  onPressed: () => _done(lines),
                  icon: const Icon(Icons.check_circle_rounded),
                  label: Text(got == 0
                      ? tx('Close', 'سكّر')
                      : tx('Done · put $got away', 'خلصنا · حط $got بالمؤونة')),
                ),
              ),
            ),
          );
        },
      );

  Widget _row(ShopLine l) {
    final key = AppStore.lineKey(l);
    final inCart = _cart.contains(key);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: inCart ? C.latte : Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => _toggle(key),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Row(children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: inCart ? C.sage : Colors.transparent,
                  border: Border.all(color: inCart ? C.sage : C.tan, width: 2.5),
                ),
                child: inCart ? const Icon(Icons.check_rounded, color: Colors.white, size: 20) : null,
              ),
              const SizedBox(width: 14),
              Text(emojiFor(l.name), style: const TextStyle(fontSize: 24)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l.label,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    color: inCart ? C.muted : C.cocoa,
                    decoration: inCart ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              if (l.qty != null)
                Text(pretty(l.qty, l.unit),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: C.brown)),
            ]),
          ),
        ),
      ),
    );
  }
}
