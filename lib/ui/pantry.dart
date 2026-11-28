import 'package:flutter/material.dart';

import '../core/emoji.dart';
import '../core/units.dart';
import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import 'kit.dart';
import 'item_avatar.dart';
import 'receipt_screen.dart';
import 'scan_screen.dart';
import 'sheets.dart';

/// One box: type to search, press Enter to add ("2 kg flour", "6 eggs").
class PantryScreen extends StatefulWidget {
  const PantryScreen({super.key});

  @override
  State<PantryScreen> createState() => _PantryScreenState();
}

class _PantryScreenState extends State<PantryScreen> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  String _q = '';
  String _cat = '';

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add(String text) {
    if (text.trim().isEmpty) return;
    final (n, a) = store.splitName(parseLine(text).name);
    final existing = store.findPantry(n, a);
    final snap = store.snapshot();
    final it = store.addPantryText(text);
    _ctrl.clear();
    setState(() => _q = '');
    _focus.requestFocus();
    if (it == null) {
      if (existing != null) showPantryEditor(context, existing);
      return;
    }
    toast('${emojiFor(it.name)} ${it.label} · ${pretty(it.qty, it.unit)}', undo: snap);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final all = store.pantry.live.toList();
          final needle = parseLine(_q).name.toLowerCase().trim();
          final items = all
              .where((p) =>
                  (_cat.isEmpty || p.category == _cat) &&
                  (needle.isEmpty ||
                      p.name.toLowerCase().contains(needle) ||
                      p.label.toLowerCase().contains(needle) ||
                      (p.ar ?? '').contains(needle)))
              .toList()
            ..sort((a, b) {
              final c = categories.indexOf(a.category).compareTo(categories.indexOf(b.category));
              return c != 0 ? c : a.label.toLowerCase().compareTo(b.label.toLowerCase());
            });

          final rows = <Widget>[];
          String? lastCat;
          for (final p in items) {
            if (_cat.isEmpty && p.category != lastCat) {
              lastCat = p.category;
              rows.add(Padding(
                padding: const EdgeInsets.fromLTRB(22, 14, 16, 6),
                child: Text('${categoryEmoji[p.category] ?? '🧺'}  ${categoryLabel(p.category)}',
                    style: const TextStyle(fontWeight: FontWeight.w900, color: C.muted)),
              ));
            }
            rows.add(_row(p));
          }

          return Column(children: [
            Header(
              tx('Pantry', 'المؤونة'),
              emoji: '🧺',
              subtitle: tx('${all.length} items', '${all.length} غرض'),
              actions: [
                if (canScanReceipt)
                  IconButton(
                    tooltip: tx('Scan a receipt', 'امسح فاتورة'),
                    onPressed: () => scanReceipt(context),
                    icon: const Icon(Icons.receipt_long_rounded),
                  ),
                if (canScan)
                  IconButton(
                    tooltip: tx('Scan a barcode', 'امسح باركود'),
                    onPressed: () => openScanner(context),
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                  ),
                IconButton(
                  tooltip: tx('Add with details', 'إضافة مع تفاصيل'),
                  onPressed: () => showPantryEditor(context),
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _ctrl,
                focusNode: _focus,
                onChanged: (v) => setState(() => _q = v),
                onSubmitted: _add,
                textInputAction: TextInputAction.done,
                decoration: deco(
                  tx('Search or add · "2 kg flour"', 'ابحث أو أضف · "٢ كيلو طحين"'),
                  icon: Icons.search_rounded,
                  suffix: _q.trim().isEmpty
                      ? null
                      : IconButton(
                          tooltip: tx('Add', 'أضف'),
                          onPressed: () => _add(_ctrl.text),
                          icon: const Icon(Icons.add_circle_rounded, color: C.brown),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            ChipRow([
              cuteChip(tx('All', 'الكل'), selected: _cat.isEmpty, onTap: () => setState(() => _cat = '')),
              for (final c in categories)
                cuteChip('${categoryEmoji[c]} ${categoryLabel(c)}',
                    selected: _cat == c,
                    onTap: () => setState(() => _cat = _cat == c ? '' : c)),
            ]),
            Expanded(
              child: items.isEmpty
                  ? EmptyState(
                      emoji: all.isEmpty ? '🫙' : '🔍',
                      title: all.isEmpty
                          ? tx('Pantry is empty', 'المؤونة فاضية')
                          : (_q.trim().isEmpty ? tx('Nothing here', 'ما في شي هون') : tx('Press Enter to add it', 'اضغط Enter لتضيفه')),
                      subtitle: all.isEmpty ? tx('Type something like "6 eggs" above', 'اكتب شي مثل "٦ بيضات" فوق') : null,
                    )
                  : ListView(padding: const EdgeInsets.only(bottom: 24), children: rows),
            ),
          ]);
        },
      );

  Widget _row(PantryItem p) {
    final exp = p.expiresIn;
    final qtyColor = p.isOut ? C.blush : (p.isLow ? C.caramel : C.muted);
    return Dismissible(
      key: ValueKey(p.id),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        padding: const EdgeInsetsDirectional.only(end: 24),
        alignment: AlignmentDirectional.centerEnd,
        decoration: BoxDecoration(color: C.blush, borderRadius: BorderRadius.circular(22)),
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
      ),
      onDismissed: (_) {
        final snap = store.snapshot();
        store.removePantry(p);
        toast('${tx('Removed', 'انحذف')} ${p.label}', undo: snap);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Soft(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 4, 8),
          onTap: () => showPantryEditor(context, p),
          child: Row(children: [
            ItemAvatar(p, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: bold),
                  Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(p.isOut ? tx('out', 'خلص') : pretty(p.qty, p.unit),
                          style: TextStyle(color: qtyColor, fontWeight: FontWeight.w800)),
                      if (p.essential) const Text('⭐', style: TextStyle(fontSize: 12)),
                      if (p.isLow) Pill(tx('low', 'قليل'), bg: const Color(0xFFF6E2CF)),
                      if (exp != null && exp <= 3)
                        Pill(exp < 0 ? tx('⏳ expired', '⏳ منتهي') : '⏳ ${friendlyDay(parseDay(p.expires!))}',
                            bg: const Color(0xFFF9DED7)),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: tx('Less', 'أقل'),
              onPressed: p.isOut ? null : () => store.bumpQty(p, -stepFor(p.unit)),
              icon: const Icon(Icons.remove_rounded),
            ),
            IconButton(
              tooltip: tx('More', 'أكثر'),
              onPressed: () => store.bumpQty(p, stepFor(p.unit)),
              icon: const Icon(Icons.add_rounded, color: C.brown),
            ),
          ]),
        ),
      ),
    );
  }
}
