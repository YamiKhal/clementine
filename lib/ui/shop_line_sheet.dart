import 'package:flutter/material.dart';

import '../core/emoji.dart';
import '../core/units.dart';
import '../data/store.dart';
import '../globals.dart';
import '../i18n.dart';
import '../theme.dart';
import 'unit_picker.dart';

/// One shopping-list entry: decide how much to buy (in any unit — "3 packs"
/// of bread you count in pieces), and when it's bought, put it into the
/// pantry ("3 packs = 15 pcs"). Nothing reaches the pantry by itself.
Future<void> showShopLine(BuildContext context, ShopLine line) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ShopLineSheet(line),
    );

class _ShopLineSheet extends StatefulWidget {
  const _ShopLineSheet(this.line);
  final ShopLine line;

  @override
  State<_ShopLineSheet> createState() => _ShopLineSheetState();
}

class _ShopLineSheetState extends State<_ShopLineSheet> {
  ShopLine get l => widget.line;
  late final item = l.have ?? store.findPantry(l.name, l.ar);
  late final _qty = TextEditingController(text: l.qty == null ? '' : fmtNum(l.qty!));
  late String _unit = l.unit.isNotEmpty ? l.unit : (item?.buyUnit ?? item?.unit ?? '');
  late final _pack = TextEditingController(text: _packFor(_unit));

  String _packFor(String unit) {
    final it = item;
    if (it == null || it.buyUnit != unit || it.buyFactor == null) return '';
    return fmtNum(it.buyFactor!);
  }

  @override
  void dispose() {
    _qty.dispose();
    _pack.dispose();
    super.dispose();
  }

  bool get _needsPack => store.needsPackSize(item, _unit);

  /// Saves the list choices (and a pack size if given). Returns false if the
  /// pack size is required but missing.
  bool _saveChoices() {
    final it = item;
    final pack = parseNum(_pack.text);
    if (it != null && _needsPack && pack != null && pack > 0) store.setPackSize(it, _unit, pack);
    store.planPurchase(l, parseNum(_qty.text), _unit);
    return true;
  }

  void _addToPantry() {
    final q = parseNum(_qty.text);
    if (_needsPack && parseNum(_pack.text) == null && q != null) {
      toast(tx('How many ${unitLabel(item!.unit)} are in one ${unitLabel(_unit)}?',
          'كم ${unitLabel(item!.unit)} بالـ${unitLabel(_unit)} الواحد؟'));
      return;
    }
    final snap = store.snapshot();
    _saveChoices();
    final it = store.receive(l, qty: q, unit: q == null ? null : _unit);
    Navigator.pop(context);
    toast('${emojiFor(it.name)} ${it.label} → ${pretty(it.qty, it.unit)}', undo: snap);
  }

  @override
  Widget build(BuildContext context) {
    final it = item;
    final q = parseNum(_qty.text);
    final pack = parseNum(_pack.text);
    double? inItem;
    if (it != null && q != null) {
      inItem = convert(q, _unit, it.unit) ?? (_needsPack && pack != null ? q * pack : null);
    }
    final canDrop = l.manual != null || l.override != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Text(emojiFor(l.name), style: const TextStyle(fontSize: 28)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.label, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                if (l.note.isNotEmpty) Text(l.note, style: mutedStyle),
              ]),
            ),
            if (it != null)
              Text('${tx('have', 'عندك')} ${pretty(it.qty, it.unit)}',
                  style: const TextStyle(color: C.muted, fontWeight: FontWeight.w800, fontSize: 12.5)),
          ]),
          const SizedBox(height: 16),
          Text(tx('To buy', 'المطلوب'), style: const TextStyle(fontWeight: FontWeight.w900, color: C.muted)),
          const SizedBox(height: 6),
          Row(children: [
            SizedBox(
              width: 110,
              child: TextField(
                controller: _qty,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
                decoration: deco(tx('how many?', 'كم؟')),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            UnitPicker(
              unit: _unit,
              onChanged: (u) => setState(() {
                _unit = u;
                _pack.text = _packFor(u);
              }),
            ),
          ]),
          // "1 pack = 5 pcs" — only when the list unit differs from the pantry unit
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: !_needsPack
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(children: [
                      Text('1 ${unitLabel(_unit)} =', style: bold),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 80,
                        child: TextField(
                          controller: _pack,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          textAlign: TextAlign.center,
                          decoration: deco('?'),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(unitLabel(it!.unit), style: bold),
                    ]),
                  ),
          ),
          if (it != null && inItem != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                '= +${pretty(inItem, it.unit)} ${tx('into the pantry', 'للمؤونة')}  →  ${pretty(it.qty + inItem, it.unit)}',
                style: const TextStyle(color: C.sage, fontWeight: FontWeight.w800),
              ),
            ),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () {
                  _saveChoices();
                  Navigator.pop(context);
                },
                child: Text(tx('Save', 'حفظ')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: _addToPantry,
                icon: const Icon(Icons.kitchen_rounded),
                label: Text(tx('Add to pantry', 'للمؤونة')),
              ),
            ),
          ]),
          if (canDrop && l.kind == 'extra')
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: C.blush),
              onPressed: () {
                final snap = store.snapshot();
                store.dropLine(l);
                Navigator.pop(context);
                toast('${tx('Removed from the list', 'انشال من القائمة')}: ${l.label}', undo: snap);
              },
              icon: const Icon(Icons.remove_shopping_cart_outlined),
              label: Text(tx('Remove from list', 'شيل من القائمة')),
            ),
        ],
      ),
    );
  }
}
