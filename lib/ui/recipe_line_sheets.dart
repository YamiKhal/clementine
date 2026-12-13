import 'package:flutter/material.dart';

import '../core/dictionary.dart';
import '../core/emoji.dart';
import '../core/units.dart';
import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import 'bilingual.dart';
import 'item_avatar.dart';
import 'kit.dart';
import 'unit_picker.dart';

/// What the ingredient sheet decided.
class IngredientEdit {
  IngredientEdit.saved(Ingredient this.ingredient, this.teach) : deleted = false;
  IngredientEdit.deleted()
      : ingredient = null,
        teach = null,
        deleted = true;

  final Ingredient? ingredient;

  /// A translation the user typed (English, Arabic), taught on save.
  final (String, String)? teach;
  final bool deleted;
}

/// ✏️ Everything about one ingredient in one place: name and its
/// translation, picture, amount and unit, and which pantry item it uses.
Future<IngredientEdit?> editIngredient(BuildContext context, Ingredient ing) =>
    showModalBottomSheet<IngredientEdit>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: C.cream,
      builder: (_) => _IngredientSheet(ing),
    );

class _IngredientSheet extends StatefulWidget {
  const _IngredientSheet(this.original);
  final Ingredient original;

  @override
  State<_IngredientSheet> createState() => _IngredientSheetState();
}

class _IngredientSheetState extends State<_IngredientSheet> {
  late final Ingredient ing = widget.original.copy();
  late final _names = NameFields.of(ing.name, ing.ar);
  late final _qty = TextEditingController(text: ing.qty == null ? '' : fmtFraction(ing.qty!));
  final _search = TextEditingController();
  bool _picking = false;

  @override
  void dispose() {
    _names.dispose();
    _qty.dispose();
    _search.dispose();
    super.dispose();
  }

  PantryItem? get _linked {
    final p = ing.pantryId == null ? null : store.pantry.get(ing.pantryId);
    return p == null || p.deleted ? null : p;
  }

  /// Pantry item matched by name right now (when not linked by hand).
  PantryItem? get _byName {
    final n = _names.main.text.trim();
    if (n.isEmpty) return null;
    final (name, ar) = store.splitName(n);
    return store.findPantry(name, ar);
  }

  String get _autoEmoji => emojiFor(isArabic(_names.main.text) ? (dict.toEn(_names.main.text) ?? '') : _names.main.text);

  Future<void> _pickIcon() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: C.cream,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tx('Picture', 'الصورة'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(ctx, ''),
              icon: Text(_autoEmoji),
              label: Text(tx('Automatic', 'تلقائي')),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: GridView.count(
                shrinkWrap: true,
                crossAxisCount: 8,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
                children: [
                  for (final e in presetIcons)
                    Material(
                      color: ing.icon == e ? C.brown : Colors.white,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => Navigator.pop(ctx, e),
                        child: Center(child: Text(e, style: const TextStyle(fontSize: 22))),
                      ),
                    ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
    if (picked != null) setState(() => ing.icon = picked.isEmpty ? null : picked);
  }

  void _done() {
    final n = _names.resolve();
    if (n.name.isEmpty) {
      toast(tx('Give it a name first 🙂', 'سمّيها أول 🙂'));
      return;
    }
    final typed = _qty.text.trim();
    final q = typed.isEmpty ? null : parseAmount(typed);
    if (typed.isNotEmpty && q == null) {
      toast(tx('That amount looks odd: try 2, 1.5 or 1/2', 'الكمية مش واضحة: جرّب ٢ أو 1.5 أو 1/2'));
      return;
    }
    ing
      ..name = n.name
      ..ar = n.ar
      ..qty = q;
    Navigator.pop(context, IngredientEdit.saved(ing, n.teach && n.ar != null ? (n.name, n.ar!) : null));
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsetsDirectional.only(top: 16, bottom: 8, start: 4),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.w900, color: C.muted, fontSize: 13)),
      );

  Widget _pantryRow(PantryItem p, {required bool selected, VoidCallback? onTap, Widget? trailing}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Soft(
          padding: const EdgeInsetsDirectional.fromSTEB(10, 8, 8, 8),
          radius: 16,
          color: selected ? C.latte : Colors.white,
          onTap: onTap,
          child: Row(children: [
            ItemAvatar(p, size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.label, style: bold),
                Text(p.isOut ? tx('Out', 'خلصان') : '${pretty(p.qty, p.unit)} ${tx('at home', 'بالبيت')}',
                    style: const TextStyle(color: C.muted, fontSize: 12, fontWeight: FontWeight.w600)),
              ]),
            ),
            if (trailing != null) trailing,
          ]),
        ),
      );

  Widget _pantrySection() {
    final linked = _linked;
    final byName = linked == null ? _byName : null;
    final children = <Widget>[];
    if (linked != null) {
      children.add(_pantryRow(
        linked,
        selected: true,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (dict.key(linked.name) != dict.key(_names.resolve().name))
            TextButton(
              onPressed: () => setState(() {
                final f = NameFields.of(linked.name, linked.ar);
                _names.main.text = f.main.text;
                _names.other.text = f.other.text;
                f.dispose();
              }),
              child: Text(tx('Use its name', 'خذ اسمه')),
            ),
          IconButton(
            tooltip: tx('Unlink', 'فك الربط'),
            onPressed: () => setState(() => ing.pantryId = null),
            icon: const Icon(Icons.link_off_rounded, color: C.muted, size: 20),
          ),
        ]),
      ));
    } else if (byName != null) {
      children.add(_pantryRow(byName, selected: false));
      children.add(Padding(
        padding: const EdgeInsetsDirectional.only(start: 6, bottom: 6),
        child: Text(tx('Found by its name', 'لقيناه من اسمه'), style: mutedStyle.copyWith(fontSize: 12)),
      ));
    } else {
      children.add(Padding(
        padding: const EdgeInsetsDirectional.only(start: 6, bottom: 6),
        child: Text(tx('Not in the pantry: it goes on the shopping list when planned.',
            'مش بالمؤونة: بينضاف لقائمة المشتريات لما تخطط للوصفة.'), style: mutedStyle.copyWith(fontSize: 12.5)),
      ));
    }
    if (!_picking) {
      children.add(Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: () => setState(() => _picking = true),
          icon: const Icon(Icons.link_rounded, size: 18),
          label: Text(linked == null ? tx('Choose from the pantry', 'اختار من المؤونة') : tx('Choose another', 'اختار غيره')),
        ),
      ));
    } else {
      final q = _search.text.trim().toLowerCase();
      final items = store.pantry.live.where((p) => !p.isLeftover).where((p) {
        if (q.isEmpty) return true;
        return p.label.toLowerCase().contains(q) || p.name.toLowerCase().contains(q) || (p.ar ?? '').contains(q);
      }).toList()
        ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
      children.add(TextField(
        controller: _search,
        autofocus: true,
        onChanged: (_) => setState(() {}),
        decoration: deco(tx('Search the pantry', 'دوّر بالمؤونة'), icon: Icons.search_rounded),
      ));
      children.add(const SizedBox(height: 8));
      children.add(ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 240),
        child: items.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(12),
                child: Text(tx('Nothing found', 'ما لقينا شي'), style: mutedStyle),
              )
            : ListView(shrinkWrap: true, children: [
                for (final p in items)
                  _pantryRow(p, selected: p.id == ing.pantryId, onTap: () => setState(() {
                    ing.pantryId = p.id;
                    _picking = false;
                    _search.clear();
                    // still unnamed: take the pantry item's name
                    if (_names.main.text.trim().isEmpty) {
                      final f = NameFields.of(p.name, p.ar);
                      _names.main.text = f.main.text;
                      _names.other.text = f.other.text;
                      f.dispose();
                    }
                  })),
              ]),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }

  @override
  Widget build(BuildContext context) {
    final emoji = ing.icon ?? _autoEmoji;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Tooltip(
              message: tx('Change picture', 'غيّر الصورة'),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _pickIcon,
                child: Stack(clipBehavior: Clip.none, children: [
                  Bubble(emoji, size: 56),
                  const PositionedDirectional(
                    end: -2,
                    bottom: -2,
                    child: CircleAvatar(
                      radius: 11,
                      backgroundColor: C.brown,
                      child: Icon(Icons.edit_rounded, size: 12, color: Colors.white),
                    ),
                  ),
                ]),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(tx('Ingredient', 'المكوّن'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            ),
          ]),
          _label(tx('Name', 'الاسم')),
          BilingualNameField(
            fields: _names,
            hint: tx('e.g. Flour', 'مثلاً: طحين'),
            icon: Icons.label_outline_rounded,
            initiallyOpen: true,
            onChanged: () => setState(() {}),
          ),
          _label(tx('Amount', 'الكمية')),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _qty,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
                decoration: deco(tx('To taste', 'حسب الرغبة'), icon: Icons.scale_outlined),
              ),
            ),
            const SizedBox(width: 10),
            UnitPicker(unit: ing.unit, onChanged: (u) => setState(() => ing.unit = u)),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final f in const ['¼', '½', '1', '2'])
              cuteChip(f, selected: _qty.text.trim() == f, onTap: () => setState(() => _qty.text = f)),
            cuteChip(tx('To taste', 'حسب الرغبة'), selected: _qty.text.trim().isEmpty, onTap: () => setState(() => _qty.clear())),
          ]),
          _label(tx('From the pantry', 'من المؤونة')),
          _pantrySection(),
          const SizedBox(height: 18),
          Row(children: [
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: C.blush, side: const BorderSide(color: C.blush)),
              onPressed: () => Navigator.pop(context, IngredientEdit.deleted()),
              icon: const Icon(Icons.delete_outline_rounded),
              label: Text(tx('Delete', 'احذف')),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: _done,
                icon: const Icon(Icons.check_rounded),
                label: Text(tx('Done', 'تمام')),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// ✏️ One cooking step: edit its text, or delete it. Returns the new text,
/// '' when deleted, null when cancelled.
Future<String?> editStep(BuildContext context, String text, int number) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: C.cream,
      builder: (_) => _StepSheet(text, number),
    );

class _StepSheet extends StatefulWidget {
  const _StepSheet(this.text, this.number);
  final String text;
  final int number;

  @override
  State<_StepSheet> createState() => _StepSheetState();
}

class _StepSheetState extends State<_StepSheet> {
  late final _c = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Bubble('${widget.number}', size: 44, color: C.latte),
            const SizedBox(width: 12),
            Text(tx('Step ${widget.number}', 'الخطوة ${widget.number}'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 14),
          TextField(
            controller: _c,
            autofocus: true,
            minLines: 3,
            maxLines: 10,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 16, height: 1.4),
            decoration: deco(tx('What to do…', 'شو لازم نعمل…')),
          ),
          const SizedBox(height: 16),
          Row(children: [
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: C.blush, side: const BorderSide(color: C.blush)),
              onPressed: () => Navigator.pop(context, ''),
              icon: const Icon(Icons.delete_outline_rounded),
              label: Text(tx('Delete', 'احذف')),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: () {
                  final t = _c.text.trim();
                  Navigator.pop(context, t.isEmpty ? '' : t);
                },
                icon: const Icon(Icons.check_rounded),
                label: Text(tx('Done', 'تمام')),
              ),
            ),
          ]),
        ]),
      );
}
