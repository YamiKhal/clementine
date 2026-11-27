import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/emoji.dart';
import '../core/units.dart';
import '../data/store.dart';
import '../globals.dart';
import '../i18n.dart';
import '../theme.dart';
import 'kit.dart';
import 'sheets.dart';
import 'shopping_mode.dart';

/// Built automatically: planned meals (next 7 days) minus pantry,
/// plus running-low items, plus manual extras.
/// Tap = bought (goes into the pantry). Hold = choose the amount.
class ShoppingScreen extends StatefulWidget {
  const ShoppingScreen({super.key});

  @override
  State<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends State<ShoppingScreen> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add(String text) {
    if (text.trim().isEmpty) return;
    store.addShop(text);
    _ctrl.clear();
    _focus.requestFocus();
  }

  void _buy(ShopLine l) {
    final snap = store.snapshot();
    final it = store.buy(l);
    toast(
      it == null ? '${tx('Ticked off', 'تم')} ${l.label} ✓' : '${tx('In the pantry', 'بالمؤونة')}: ${it.label} · ${pretty(it.qty, it.unit)}',
      undo: snap,
    );
  }

  void _copy(List<ShopLine> lines) {
    final text = lines
        .map((l) => '• ${l.label}${l.qty != null ? ' — ${pretty(l.qty, l.unit)}' : ''}')
        .join('\n');
    Clipboard.setData(ClipboardData(text: '${tx('Shopping list', 'قائمة التسوق')} 🛒\n$text'));
    toast(tx('List copied 📋', 'انسخت القائمة 📋'));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final lines = store.shoppingLines();
          final plan = lines.where((l) => l.kind == 'plan').toList();
          final low = lines.where((l) => l.kind == 'low' || l.kind == 'out').toList();
          final extra = lines.where((l) => l.kind == 'extra').toList();

          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Header(
                tx('Shopping', 'التسوق'),
                emoji: '🛒',
                subtitle: lines.isEmpty ? tx('All stocked up', 'كل شي موجود') : tx('${lines.length} to get', '${lines.length} لازم نجيب'),
                actions: [
                  if (lines.isNotEmpty)
                    IconButton(
                      tooltip: tx('Copy list', 'انسخ القائمة'),
                      onPressed: () => _copy(lines),
                      icon: const Icon(Icons.ios_share_rounded, color: C.muted),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _ctrl,
                  focusNode: _focus,
                  onSubmitted: _add,
                  textInputAction: TextInputAction.done,
                  decoration: deco(tx('Add to list · "2 l milk"', 'أضف للقائمة · "٢ لتر حليب"'), icon: Icons.add_shopping_cart_rounded),
                ),
              ),
              const SizedBox(height: 10),
              if (lines.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: FilledButton.icon(
                    onPressed: () => openShoppingMode(context),
                    icon: const Icon(Icons.storefront_rounded),
                    label: Text(tx('Go shopping', 'يلا نتسوق')),
                  ),
                ),
              ChipRow([
                for (final d in const [3, 7, 14])
                  cuteChip(
                    d == 7 ? tx('This week', 'هالأسبوع') : tx('Next $d days', 'الـ$d أيام الجاية'),
                    selected: store.settings.shopDays == d,
                    onTap: () => store.setShopDays(d),
                  ),
              ]),
              if (lines.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 40),
                  child: EmptyState(
                    emoji: '🧺',
                    title: tx('Nothing to buy', 'ما في شي لازم نشتريه'),
                    subtitle: tx('Planned meals and low items show up here by themselves',
                        'الوجبات المخططة والأغراض اللي قربت تخلص بتظهر هون لحالها'),
                  ),
                ),
              ..._section(tx('For the plan', 'للخطة'), '🍲', plan),
              ..._section(tx('Restock essentials', 'أساسيات لازم ترجع'), '⭐', low),
              ..._section(tx('Extras', 'إضافات'), '📝', extra),
              if (lines.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                  child: Text(
                      tx('Tap = bought, straight into the pantry · Hold = set amount · Works offline',
                          'اضغط = اشتريته وبينضاف للمؤونة · اضغط مطولاً = حدد الكمية · بيشتغل بدون إنترنت'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: C.muted, fontSize: 12, fontWeight: FontWeight.w600)),
                ),
            ],
          );
        },
      );

  List<Widget> _section(String title, String emoji, List<ShopLine> lines) {
    if (lines.isEmpty) return const [];
    return [
      SectionTitle('$emoji  $title'),
      for (final l in lines)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Soft(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 16, 12),
            onTap: () => _buy(l),
            onLongPress: () => showBuyDialog(context, l),
            child: Row(children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: C.tan, width: 2),
                ),
              ),
              const SizedBox(width: 12),
              Text(emojiFor(l.name), style: const TextStyle(fontSize: 20)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.label, style: bold),
                    if (l.note.isNotEmpty)
                      Text(l.note,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: C.muted, fontSize: 12, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              if (l.qty != null)
                Text(pretty(l.qty, l.unit),
                    style: const TextStyle(fontWeight: FontWeight.w900, color: C.brown)),
            ]),
          ),
        ),
    ];
  }
}
