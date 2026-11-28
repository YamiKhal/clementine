import 'dart:math';

import 'package:flutter/material.dart';

import '../core/dictionary.dart';
import '../core/emoji.dart';
import '../core/units.dart';
import '../data/store.dart';
import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import 'bilingual.dart';
import 'item_avatar.dart';
import 'kit.dart';
import 'unit_picker.dart';

Widget _sheetTitle(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Text(text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
    );

// ===========================================================================
// Plan: pick a recipe for a day, or a day for a recipe. Two taps max.
// ===========================================================================

Future<void> showPlanSheet(BuildContext context,
        {DateTime? day, Recipe? recipe}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _PlanSheet(day: day, recipe: recipe),
    );

class _PlanSheet extends StatefulWidget {
  const _PlanSheet({this.day, this.recipe});
  final DateTime? day;
  final Recipe? recipe;

  @override
  State<_PlanSheet> createState() => _PlanSheetState();
}

class _PlanSheetState extends State<_PlanSheet> {
  late String _slot = store.defaultSlot(widget.day ?? DateTime.now());
  String _q = '';

  void _plan(DateTime day, {Recipe? r, String? title}) {
    store.addPlan(day, _slot, recipeId: r?.id, title: title);
    Navigator.pop(context);
    toast(
        '${r?.icon ?? '📝'} ${tx('Planned for', 'مخطط ليوم')} ${friendlyDay(day)}');
  }

  @override
  Widget build(BuildContext context) {
    final recipe = widget.recipe;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sheetTitle(recipe != null
                ? '${tx('Plan', 'خطط')} ${recipe.label}'
                : '${friendlyDay(widget.day!)} · ${tx('what\'s cooking?', 'شو الطبخة؟')}'),
            ChipRow([
              for (final s in store.mealSlots)
                cuteChip('${slotEmoji[s]} ${slotLabel(s)}',
                    selected: _slot == s,
                    onTap: () => setState(() => _slot = s)),
            ]),
            const SizedBox(height: 8),
            if (recipe != null) _days(recipe) else ..._recipes(),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _days(Recipe r) {
    final today = dayOnly(DateTime.now());
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var i = 0; i < 7; i++)
            ActionChip(
              backgroundColor: Colors.white,
              side: BorderSide.none,
              shape: const StadiumBorder(),
              label: Text(
                  i < 2
                      ? friendlyDay(addDays(today, i))
                      : friendlyDay(addDays(today, i))
                          .split(' ')
                          .take(2)
                          .join(' '),
                  style: bold),
              onPressed: () => _plan(addDays(today, i), r: r),
            ),
          ActionChip(
            backgroundColor: C.latte,
            side: BorderSide.none,
            shape: const StadiumBorder(),
            avatar: const Icon(Icons.calendar_month_rounded,
                size: 18, color: C.brown),
            label: Text(tx('Other day', 'يوم تاني'), style: bold),
            onPressed: () async {
              final d = await pickDay(context, addDays(today, 7));
              if (d != null && mounted) _plan(d, r: r);
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _recipes() {
    final q = _q.trim().toLowerCase();
    final list = store.recipes.live
        .where((r) => q.isEmpty || r.searchText.contains(q))
        .toList();
    final ready = {for (final r in list) r.id: store.canMake(r)};
    list.sort((a, b) {
      final ra = ready[a.id]! ? 0 : 1, rb = ready[b.id]! ? 0 : 1;
      if (ra != rb) return ra - rb;
      if (a.fav != b.fav) return a.fav ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextField(
          onChanged: (v) => setState(() => _q = v),
          decoration: deco(
              tx('Search, or type a note like "Leftovers"',
                  'ابحث أو اكتب ملاحظة مثل "بواقي"'),
              icon: Icons.search_rounded),
        ),
      ),
      const SizedBox(height: 8),
      Flexible(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          children: [
            if (q.isNotEmpty)
              ListTile(
                leading: const Bubble('📝', size: 44),
                title: Text('${tx('Add', 'أضف')} "${_q.trim()}"', style: bold),
                subtitle: Text(tx('as a simple note', 'كملاحظة بسيطة')),
                onTap: () => _plan(widget.day!, title: cap(_q.trim())),
              ),
            for (final r in list)
              ListTile(
                leading: RecipeThumb(r, size: 48),
                title: Text(r.label, style: bold),
                subtitle: Text(ready[r.id]!
                    ? tx('Ready to cook ✨', 'جاهزة للطبخ ✨')
                    : '${tx('Missing', 'ناقص')} ${store.missingNames(r).length}'),
                trailing: const Icon(Icons.add_circle_rounded, color: C.brown),
                onTap: () => _plan(widget.day!, r: r),
              ),
            if (list.isEmpty && q.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                    tx('No recipes yet — type a note above, or add recipes in the Recipes tab.',
                        'ما في وصفات بعد — اكتب ملاحظة فوق، أو أضف وصفات من تبويب الوصفات.'),
                    textAlign: TextAlign.center,
                    style: mutedStyle),
              ),
          ],
        ),
      ),
    ];
  }
}

// ===========================================================================
// Cook: confirm, preview what leaves the pantry, done.
// ===========================================================================

Future<void> showCookSheet(BuildContext context, Recipe r,
        {PlanEntry? entry}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _CookSheet(r, entry),
    );

class _CookSheet extends StatefulWidget {
  const _CookSheet(this.recipe, this.entry);
  final Recipe recipe;
  final PlanEntry? entry;

  @override
  State<_CookSheet> createState() => _CookSheetState();
}

class _CookSheetState extends State<_CookSheet> {
  late int _servings = widget.entry?.servings ?? widget.recipe.servings;

  /// Servings left over (0 = none).
  int _left = 0;

  @override
  Widget build(BuildContext context) {
    final r = widget.recipe;
    final lines = store.cookPreview(r, _servings / max(1, r.servings));
    return ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sheetTitle(tx('Made ${r.label}? 🎉', 'طبختوا ${r.label}؟ 🎉')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(children: [
              Expanded(
                  child: Text(
                      tx('Comes out of the pantry', 'رح ينخصم من المؤونة'),
                      style: mutedStyle)),
              CountStepper(
                value: _servings,
                suffix: ' 🍽',
                onChanged: (v) => setState(() => _servings = v),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [for (final l in lines) _line(l)],
            ),
          ),
          // Leftovers: how many servings are left? They go to the fridge for 3 days.
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            child: Material(
              color: _left > 0 ? C.latte : Colors.white,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 4, 4),
                child: Row(children: [
                  const Text('🍱', style: TextStyle(fontSize: 20)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _left == 0
                          ? tx('Any leftovers?', 'في بواقي؟')
                          : tx('$_left servings left over', 'بقي $_left حصص'),
                      style: bold,
                    ),
                  ),
                  CountStepper(
                    value: _left,
                    minValue: 0,
                    onChanged: (v) => setState(() => _left = v),
                  ),
                ]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: FilledButton(
              onPressed: () {
                final snap = store.snapshot();
                store.cook(r, lines, entry: widget.entry, servings: _servings);
                if (_left > 0) store.addLeftovers(r, _left);
                Navigator.pop(context);
                toast(tx('Yum! Pantry updated 🧺', 'صحتين! المؤونة تحدثت 🧺'),
                    undo: snap);
              },
              child: Text(tx('Yes, we made it!', 'إيه، طبخناها!')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _line(CookLine l) {
    final item = l.item;
    final take = l.take;
    Widget trailing;
    if (l.missing) {
      trailing = Text(tx('not in pantry', 'مش موجود'),
          style: const TextStyle(color: C.blush, fontWeight: FontWeight.w700));
    } else if (take == null) {
      trailing = Text(
          l.need == null
              ? tx('to taste', 'حسب الرغبة')
              : tx('check amount', 'تأكد من الكمية'),
          style: mutedStyle);
    } else {
      trailing = Text.rich(TextSpan(children: [
        TextSpan(text: '−${pretty(take, item!.unit)}', style: bold),
        TextSpan(
          text: '  → ${pretty(max(0.0, item.qty - take), item.unit)}',
          style: TextStyle(
              color: l.short ? C.blush : C.muted, fontWeight: FontWeight.w600),
        ),
      ]));
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Text(emojiFor(l.ing.name), style: const TextStyle(fontSize: 20)),
        const SizedBox(width: 10),
        Expanded(child: Text(l.ing.label, style: bold)),
        trailing,
      ]),
    );
  }
}

// ===========================================================================
// Meal actions (long-press / right-click a meal)
// ===========================================================================

Future<void> showMealMenu(BuildContext context, PlanEntry e) =>
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        final r = store.recipe(e.recipeId);
        void go(VoidCallback f) {
          Navigator.pop(ctx);
          f();
        }

        Widget tile(String emoji, String label, VoidCallback onTap) => ListTile(
              leading: Text(emoji, style: const TextStyle(fontSize: 22)),
              title: Text(label, style: bold),
              onTap: () => go(onTap),
            );

        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sheetTitle(store.mealName(e)),
                if (e.status != 'cooked')
                  tile('🎉', tx('We made it', 'طبخناها'), () {
                    if (r == null) {
                      store.setStatus(e, 'cooked');
                    } else {
                      showCookSheet(context, r, entry: e);
                    }
                  }),
                if (e.status == 'planned')
                  tile('😴', tx('Skip', 'تخطي'),
                      () => store.setStatus(e, 'skipped')),
                if (e.status != 'planned')
                  tile('↩️', tx('Back to planned', 'رجّعها للخطة'),
                      () => store.setStatus(e, 'planned')),
                tile(
                    isAr ? '⬅️' : '➡️',
                    tx('Move to next day', 'انقلها لليوم التالي'),
                    () => store.movePlan(e, addDays(parseDay(e.date), 1))),
                tile('📅', tx('Move to…', 'انقلها إلى…'), () async {
                  final d = await pickDay(context, parseDay(e.date));
                  if (d != null) store.movePlan(e, d);
                }),
                tile('🗑️', tx('Remove', 'احذف'), () {
                  final snap = store.snapshot();
                  store.removePlan(e);
                  toast('${tx('Removed', 'انحذف')} ${store.mealName(e)}',
                      undo: snap);
                }),
              ],
            ),
          ),
        );
      },
    );

// ===========================================================================
// Pantry item editor
// ===========================================================================

Future<void> showPantryEditor(BuildContext context, [PantryItem? item]) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _PantryEditor(item),
    );

class _PantryEditor extends StatefulWidget {
  const _PantryEditor(this.item);
  final PantryItem? item;

  @override
  State<_PantryEditor> createState() => _PantryEditorState();
}

class _PantryEditorState extends State<_PantryEditor> {
  late final PantryItem p = widget.item?.copy() ?? PantryItem(name: '', qty: 1);
  late final _names = NameFields.of(p.name, p.ar);
  late final _qty = TextEditingController(text: fmtNum(p.qty));
  late final _low =
      TextEditingController(text: p.lowAt == null ? '' : fmtNum(p.lowAt!));
  late final _target =
      TextEditingController(text: p.target == null ? '' : fmtNum(p.target!));
  late final _portion =
      TextEditingController(text: p.portion == null ? '' : fmtNum(p.portion!));

  @override
  void dispose() {
    _names.dispose();
    _qty.dispose();
    _low.dispose();
    _target.dispose();
    _portion.dispose();
    super.dispose();
  }

  void _save() {
    final n = _names.resolve();
    if (n.name.isEmpty) {
      toast(tx('Needs a name 🙂', 'بدها اسم 🙂'));
      return;
    }
    if (widget.item == null && p.category == 'Pantry')
      p.category = guessCategory(n.name);
    p
      ..name = n.name
      ..ar = n.ar
      ..qty = max(0.0, parseNum(_qty.text) ?? 0.0)
      ..lowAt = p.essential ? parseNum(_low.text) : null
      ..target = p.essential ? parseNum(_target.text) : null
      ..portion = p.everyday ? parseNum(_portion.text) : null;
    if (n.teach && p.ar != null && !isArabic(p.name))
      store.learnWord(p.name, p.ar!);
    // Same name as another item? Then it's the same thing: join them
    // (e.g. two ketchup brands both called "Ketchup").
    final snapBefore = store.snapshot();
    // a live item with this name, or a removed one (brought back with its barcodes)
    final other = store.findPantry(p.name, p.ar) ?? store.findOrRevive(p.name, p.ar);
    if (other != null && other.id != p.id) {
      final snap = snapBefore; // taken before a removed item was brought back
      if (widget.item != null) {
        store.mergeInto(p, other);
      } else {
        store.mergeInto(p..deleted = true, other);
      }
      Navigator.pop(context);
      toast('${tx('Joined with', 'انضم إلى')} ${other.label} 🔗', undo: snap);
      return;
    }
    store.savePantry(p);
    Navigator.pop(context);
  }

  bool _productsOpen = false;

  /// Edit what's recorded for one linked product (name on the package, pack size).
  Future<void> _editProduct(ProductRef ref) async {
    final name = TextEditingController(text: ref.name);
    final qty =
        TextEditingController(text: ref.qty == null ? '' : fmtNum(ref.qty!));
    var unit = ref.unit.isEmpty ? p.unit : ref.unit;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: C.cream,
          title: Text(tx('Linked product', 'منتج مرتبط'),
              style: const TextStyle(fontWeight: FontWeight.w900)),
          content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (ref.code != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(children: [
                      const Icon(Icons.qr_code_2_rounded,
                          color: C.muted, size: 20),
                      const SizedBox(width: 8),
                      SelectableText(ref.code!,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, letterSpacing: 1)),
                    ]),
                  ),
                Text(tx('Original name', 'الاسم الأصلي'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w900, color: C.muted)),
                const SizedBox(height: 6),
                TextField(
                    controller: name,
                    decoration:
                        deco(tx('Name on the package', 'الاسم على العبوة'))),
                const SizedBox(height: 14),
                Text(
                    tx('Pack size (added per scan)',
                        'حجم العبوة (بينضاف مع كل مسح)'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w900, color: C.muted)),
                const SizedBox(height: 6),
                Row(children: [
                  SizedBox(
                    width: 100,
                    child: TextField(
                      controller: qty,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: deco('—'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  UnitPicker(
                      unit: unit, onChanged: (u) => setLocal(() => unit = u)),
                ]),
              ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(tx('Cancel', 'إلغاء'))),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(tx('Save', 'حفظ'))),
          ],
        ),
      ),
    );
    if (ok == true) {
      setState(() {
        ref
          ..name = name.text.trim()
          ..qty = parseNum(qty.text)
          ..unit = unit;
      });
    }
    name.dispose();
    qty.dispose();
  }

  /// Hidden-by-default list of store products (barcodes / original names)
  /// that count as this item.
  Widget _products() {
    final list = p.products;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          InkWell(
            onTap: () => setState(() => _productsOpen = !_productsOpen),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(children: [
                const Text('🏷️', style: TextStyle(fontSize: 18)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tx('Products linked (${list.length})',
                        'منتجات مرتبطة (${list.length})'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, color: C.muted),
                  ),
                ),
                AnimatedRotation(
                  turns: _productsOpen ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(Icons.expand_more_rounded, color: C.muted),
                ),
              ]),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: !_productsOpen
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 6, 10),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (list.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Text(
                                tx('Scan a barcode and the product shows up here.',
                                    'امسح باركود وبيظهر المنتج هون.'),
                                style: const TextStyle(
                                    color: C.muted, fontSize: 12.5),
                              ),
                            ),
                          for (final ref in list)
                            InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _editProduct(ref),
                              child: Row(children: [
                                Icon(
                                    ref.code != null
                                        ? Icons.qr_code_2_rounded
                                        : Icons.inventory_2_outlined,
                                    size: 18,
                                    color: C.tan),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                            ref.name.isEmpty
                                                ? tx('(no name)', '(بدون اسم)')
                                                : ref.name,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13)),
                                        Text(
                                          [
                                            if (ref.qty != null)
                                              '${tx('pack', 'عبوة')} ${pretty(ref.qty, ref.unit)}',
                                            if (ref.code != null) ref.code!,
                                          ].join('  ·  '),
                                          style: const TextStyle(
                                              color: C.muted, fontSize: 11.5),
                                        ),
                                      ]),
                                ),
                                IconButton(
                                  tooltip: tx('Unlink', 'فك الربط'),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () =>
                                      setState(() => list.remove(ref)),
                                  icon: const Icon(Icons.link_off_rounded,
                                      size: 18, color: C.muted),
                                ),
                              ]),
                            ),
                        ]),
                  ),
          ),
        ]),
      ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(t,
            style:
                const TextStyle(fontWeight: FontWeight.w900, color: C.muted)),
      );

  Widget _toggle(String emoji, String title, String sub, bool value,
          ValueChanged<bool> onChanged) =>
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Material(
          color: value ? C.latte : Colors.white,
          borderRadius: BorderRadius.circular(18),
          child: SwitchListTile(
            value: value,
            onChanged: onChanged,
            dense: true,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            secondary: Text(emoji, style: const TextStyle(fontSize: 20)),
            title: Text(title, style: bold),
            subtitle: Text(sub, style: const TextStyle(fontSize: 12)),
          ),
        ),
      );

  Widget _drawer(bool open, Widget child) => AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        child: open
            ? Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 4), child: child)
            : const SizedBox(width: double.infinity),
      );

  @override
  Widget build(BuildContext context) {
    const numKb = TextInputType.numberWithOptions(decimal: true);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              GestureDetector(
                onTap: () async {
                  final pic = await pickItemPicture(context, p);
                  if (pic != null) {
                    setState(() => p
                      ..icon = pic.icon
                      ..photo = pic.photo);
                    // existing item: keep the new picture even if the form isn't saved
                    final stored = widget.item == null
                        ? null
                        : store.pantry.get(widget.item!.id);
                    if (stored != null) {
                      stored
                        ..icon = pic.icon
                        ..photo = pic.photo;
                      store.savePantry(stored);
                    }
                  }
                },
                child: Stack(clipBehavior: Clip.none, children: [
                  p.icon == null && p.photo == null
                      ? Bubble(emojiFor(_names.main.text), size: 52)
                      : ItemAvatar(p, size: 52),
                  const PositionedDirectional(
                    end: -2,
                    bottom: -2,
                    child: CircleAvatar(
                      radius: 10,
                      backgroundColor: Colors.white,
                      child: Icon(Icons.edit_rounded, size: 12, color: C.brown),
                    ),
                  ),
                ]),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: BilingualNameField(
                  fields: _names,
                  hint: tx('Name', 'الاسم'),
                  autofocus: widget.item == null,
                  onChanged: () => setState(() {}),
                ),
              ),
            ]),
            _label(tx('Amount', 'الكمية')),
            Row(children: [
              SizedBox(
                width: 110,
                child: TextField(
                    controller: _qty,
                    keyboardType: numKb,
                    decoration: deco('0')),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: UnitPicker(
                        unit: p.unit,
                        onChanged: (u) => setState(() => p.unit = u))),
              ),
            ]),
            _label(tx('Where', 'وين')),
            Wrap(children: [
              for (final c in categories)
                cuteChip('${categoryEmoji[c]} ${categoryLabel(c)}',
                    selected: p.category == c,
                    onTap: () => setState(() => p.category = c)),
            ]),
            const SizedBox(height: 14),
            _toggle(
              '⭐',
              tx('Always keep stocked', 'لازم يكون دايماً موجود'),
              tx('Goes on the shopping list when it runs low',
                  'بينضاف لقائمة التسوق لما يقرب يخلص'),
              p.essential,
              (v) => setState(() => p.essential = v),
            ),
            _drawer(
                p.essential,
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _low,
                      keyboardType: numKb,
                      decoration: deco(tx('Restock at', 'جيب لما يوصل')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _target,
                      keyboardType: numKb,
                      decoration: deco(tx('Buy up to', 'اشتري لحد')),
                    ),
                  ),
                ])),
            _toggle(
              '🍽️',
              tx('On the table', 'عالسفرة'),
              tx('Everyday item: one tap on Today uses a portion',
                  'غرض يومي: كبسة وحدة بصفحة اليوم بتخصم حصة'),
              p.everyday,
              (v) => setState(() => p.everyday = v),
            ),
            _drawer(
                p.everyday,
                TextField(
                  controller: _portion,
                  keyboardType: numKb,
                  decoration: deco(
                    '${tx('Portion per tap', 'كمية كل كبسة')} · ${pretty(store.portionOf(p), p.unit)}',
                  ),
                )),
            _label(tx('Best before', 'تاريخ الانتهاء')),
            Row(children: [
              ActionChip(
                backgroundColor: Colors.white,
                side: BorderSide.none,
                shape: const StadiumBorder(),
                avatar:
                    const Icon(Icons.event_rounded, size: 18, color: C.brown),
                label: Text(
                    p.expires == null
                        ? tx('No date', 'بدون تاريخ')
                        : friendlyDay(parseDay(p.expires!)),
                    style: bold),
                onPressed: () async {
                  final d = await pickDay(
                      context,
                      p.expires == null
                          ? addDays(DateTime.now(), 7)
                          : parseDay(p.expires!));
                  if (d != null) setState(() => p.expires = dayKey(d));
                },
              ),
              if (p.expires != null)
                IconButton(
                  onPressed: () => setState(() => p.expires = null),
                  icon: const Icon(Icons.close_rounded, color: C.muted),
                ),
            ]),
            _products(),
            const SizedBox(height: 24),
            Row(children: [
              if (widget.item != null)
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: C.blush),
                  onPressed: () async {
                    final item = widget.item!;
                    final linked = item.products.length;
                    final ok = await confirm(
                      context,
                      linked == 0
                          ? tx('Remove ${item.label}?', 'نشيل ${item.label}؟')
                          : tx(
                              'Remove ${item.label}? Its $linked linked products are kept — scanning one brings it back.',
                              'نشيل ${item.label}؟ المنتجات المرتبطة ($linked) بتضل محفوظة — مسح وحدة منها بيرجّعه.'),
                      action: tx('Remove', 'شيل'),
                    );
                    if (!ok || !context.mounted) return;
                    final snap = store.snapshot();
                    store.removePantry(item);
                    Navigator.pop(context);
                    toast('${tx('Removed', 'انشال')} ${item.label}', undo: snap);
                  },
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: Text(tx('Remove', 'احذف')),
                ),
              const Spacer(),
              FilledButton(onPressed: _save, child: Text(tx('Save', 'حفظ'))),
            ]),
          ],
        ),
      ),
    );
  }
}

// ===========================================================================
// "How much did you buy?" (long-press on a shopping line)
// ===========================================================================

Future<void> showBuyDialog(BuildContext context, ShopLine l) async {
  final item = store.findPantry(l.name, l.ar);
  var unit = l.qty != null ? l.unit : (item?.unit ?? l.unit);
  final ctrl = TextEditingController(
      text: l.qty != null
          ? fmtNum(l.qty!)
          : fmtNum(item?.lastBuy ?? defaultBuy(unit)));
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        backgroundColor: C.cream,
        title: Text('${emojiFor(l.name)} ${l.label}',
            style: const TextStyle(fontWeight: FontWeight.w900)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: deco(tx('How much did you get?', 'قديش جبت؟')),
              onSubmitted: (_) => Navigator.pop(ctx, true),
            ),
            const SizedBox(height: 10),
            UnitPicker(unit: unit, onChanged: (u) => setLocal(() => unit = u)),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tx('Cancel', 'إلغاء'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tx('Into pantry', 'عالمؤونة'))),
        ],
      ),
    ),
  );
  final amount = parseNum(ctrl.text);
  ctrl.dispose();
  if (ok != true || amount == null) return;
  final snap = store.snapshot();
  final it = store.buy(l, amount: amount, unit: unit);
  toast(
      it == null
          ? '${tx('Ticked off', 'تم')} ${l.label}'
          : '${tx('In the pantry', 'بالمؤونة')}: ${it.label} · ${pretty(it.qty, it.unit)}',
      undo: snap);
}
