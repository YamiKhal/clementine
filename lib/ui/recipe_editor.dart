import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/emoji.dart';
import '../core/units.dart';
import '../core/dictionary.dart';
import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import 'bilingual.dart';
import 'kit.dart';

class _StepItem {
  _StepItem(String text) : c = TextEditingController(text: text);
  final TextEditingController c;
}

/// New / edit recipe. Ingredient and step fields add a line on Enter,
/// and pasting a whole list splits it into lines automatically.
class RecipeEditor extends StatefulWidget {
  const RecipeEditor({super.key, this.recipe, this.imported = false});
  final Recipe? recipe;

  /// Pre-filled from a link: review, then save as a new recipe.
  final bool imported;

  @override
  State<RecipeEditor> createState() => _RecipeEditorState();
}

class _RecipeEditorState extends State<RecipeEditor> {
  late final Recipe r = widget.recipe?.copy() ?? Recipe(name: '');
  bool get _isNew => widget.recipe == null || widget.imported;
  late final _names = NameFields.of(r.name, r.nameAr);

  /// Other-language drawers of ingredient rows (by ingredient identity).
  final _ingNames = <Ingredient, NameFields>{};
  final _ingOpen = <Ingredient>{};

  NameFields _fieldsFor(Ingredient i) => _ingNames.putIfAbsent(i, () => NameFields.of(i.name, i.ar));
  late final _minutes = TextEditingController(text: r.minutes?.toString() ?? '');
  late final _tags = TextEditingController(text: r.tags.join(', '));
  late final _notes = TextEditingController(text: r.notes);
  final _ing = TextEditingController();
  final _step = TextEditingController();
  late final List<_StepItem> _steps = [for (final s in r.steps) _StepItem(s)];

  @override
  void dispose() {
    for (final c in [_minutes, _tags, _notes, _ing, _step, ..._steps.map((s) => s.c)]) {
      c.dispose();
    }
    _names.dispose();
    for (final f in _ingNames.values) {
      f.dispose();
    }
    super.dispose();
  }

  // ------------------------------------------------------------ helpers

  static final _numbering = RegExp(r'^\s*(\d+[.)]|[-•*])\s*');

  void _addIngredient(String line) {
    final t = line.trim();
    if (t.isEmpty) return;
    final p = parseLine(t);
    final (name, ar) = store.splitName(p.name);
    if (name.isEmpty) return;
    r.ingredients.add(Ingredient(name: name, ar: ar, qty: p.qty, unit: p.unit));
  }

  void _addStep(String line) {
    final t = line.replaceFirst(_numbering, '').trim();
    if (t.isNotEmpty) _steps.add(_StepItem(t));
  }

  /// Enter adds the line; pasted multi-line text becomes several lines.
  void _splitInto(TextEditingController c, String v, void Function(String) add) {
    if (v.contains('\n')) {
      final parts = v.split('\n');
      for (final p in parts.sublist(0, parts.length - 1)) {
        add(p);
      }
      final rest = parts.last;
      c.value = TextEditingValue(
        text: rest,
        selection: TextSelection.collapsed(offset: rest.length),
      );
    }
    setState(() {});
  }

  List<PantryItem> _suggestions() {
    final n = parseLine(_ing.text).name.toLowerCase().trim();
    if (n.length < 2) return const [];
    return store.pantry.live
        .where((e) {
          final l = e.label.toLowerCase();
          return (l.contains(n) || e.name.toLowerCase().contains(n)) && l != n;
        })
        .take(5)
        .toList();
  }

  Future<void> _pickPhotos() async {
    final picker = ImagePicker();
    var files = <XFile>[];
    if (Platform.isAndroid) {
      final src = await showModalBottomSheet<ImageSource>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              leading: const Text('📸', style: TextStyle(fontSize: 22)),
              title: Text(tx('Take a photo', 'صوّر'), style: bold),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Text('🖼️', style: TextStyle(fontSize: 22)),
              title: Text(tx('From gallery', 'من المعرض'), style: bold),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ]),
        ),
      );
      if (src == null) return;
      if (src == ImageSource.camera) {
        final f = await picker.pickImage(
            source: ImageSource.camera, maxWidth: 1600, imageQuality: 82);
        if (f != null) files = [f];
      } else {
        files = await picker.pickMultiImage(maxWidth: 1600, imageQuality: 82);
      }
    } else {
      files = await picker.pickMultiImage(maxWidth: 1600, imageQuality: 82);
    }
    for (final f in files) {
      r.photos.add(await store.addPhoto(f));
    }
    if (mounted) setState(() {});
  }

  void _save() {
    final n = _names.resolve();
    if (n.name.isEmpty) {
      toast(tx('Give it a name first 🙂', 'سمّيها أول 🙂'));
      return;
    }
    _addIngredient(_ing.text);
    _addStep(_step.text);
    final oldName = r.name;
    r
      ..name = n.name
      ..nameAr = n.ar;
    final teach = <(String, String)>[
      if (n.teach && n.ar != null) (n.name, n.ar!),
    ];
    for (final i in r.ingredients) {
      final f = _ingNames[i];
      if (f == null) continue;
      final ni = f.resolve();
      if (ni.name.isEmpty) continue;
      i
        ..name = ni.name
        ..ar = ni.ar;
      if (ni.teach && ni.ar != null) teach.add((ni.name, ni.ar!));
    }
    r
      ..minutes = int.tryParse(_minutes.text.trim())
      ..notes = _notes.text.trim()
      ..tags = _tags.text
          .split(',')
          .map((t) => t.trim().replaceAll('#', ''))
          .where((t) => t.isNotEmpty)
          .toList()
      ..steps = _steps.map((s) => s.c.text.trim()).where((s) => s.isNotEmpty).toList();
    if (_isNew || oldName != r.name) {
      r.emoji = emojiFor(r.name, fallback: '🍲');
    }
    store.saveRecipe(r);
    for (final (en, ar) in teach) {
      store.learnWord(en, ar);
    }
    Navigator.pop(context);
    toast('${r.icon} ${r.label} ${tx('saved', 'انحفظت')}');
  }

  Future<void> _delete() async {
    if (!await confirm(context, tx('Delete ${r.label}?', 'نحذف ${r.label}؟'), action: tx('Delete', 'احذف'))) return;
    final original = widget.recipe!;
    final snap = store.snapshot();
    store.removeRecipe(original);
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    toast('${tx('Deleted', 'انحذفت')} ${original.label}', undo: snap);
  }

  // ---------------------------------------------------------------- UI

  Widget _ingredientRow(int i) {
    final ing = r.ingredients[i];
    final open = _ingOpen.contains(ing);
    final f = _ingNames[ing];
    final hasOther = f != null ? f.otherFilled : (isAr ? !isArabic(ing.name) : (ing.ar ?? '').isNotEmpty);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Soft(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 4, 4),
        radius: 16,
        onTap: () => setState(() {
          // tap = edit: put it back in the field
          final removed = r.ingredients.removeAt(i);
          _ingOpen.remove(removed);
          _ingNames.remove(removed)?.dispose();
          _ing.text = [pretty(removed.qty, removed.unit), removed.label]
              .where((s) => s.isNotEmpty)
              .join(' ');
        }),
        child: Column(children: [
          Row(children: [
            Text(emojiFor(ing.name), style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 10),
            Expanded(child: Text(ing.label, style: bold)),
            Text(pretty(ing.qty, ing.unit), style: mutedStyle),
            IconButton(
              tooltip: tx('Name in Arabic', 'الاسم بالإنجليزي'),
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() {
                _fieldsFor(ing);
                open ? _ingOpen.remove(ing) : _ingOpen.add(ing);
              }),
              icon: Icon(open ? Icons.expand_less_rounded : Icons.translate_rounded,
                  size: 17, color: hasOther || open ? C.brown : C.tan),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() {
                final removed = r.ingredients.removeAt(i);
                _ingOpen.remove(removed);
                _ingNames.remove(removed)?.dispose();
              }),
              icon: const Icon(Icons.close_rounded, size: 18, color: C.muted),
            ),
          ]),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsetsDirectional.only(start: 28, end: 10, bottom: 8, top: 2),
                    child: TextField(
                      controller: _fieldsFor(ing).other,
                      autofocus: true,
                      textDirection: isAr ? TextDirection.ltr : TextDirection.rtl,
                      onChanged: (_) => setState(() {}),
                      decoration: deco(
                        (isAr ? dict.toEn(ing.label) : dict.toAr(ing.name)) ??
                            tx('الاسم بالعربي — auto if empty', 'English name — تلقائي إذا تركته فاضي'),
                        icon: Icons.subdirectory_arrow_right_rounded,
                      ).copyWith(
                        fillColor: C.latte.withValues(alpha: 0.6),
                        hintStyle: const TextStyle(color: C.tan, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
          ),
        ]),
      ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsetsDirectional.only(top: 22, bottom: 8, start: 4),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
      );

  @override
  Widget build(BuildContext context) {
    final suggestions = _suggestions();
    return Scaffold(
      appBar: AppBar(
        backgroundColor: C.cream,
        surfaceTintColor: Colors.transparent,
        title: Text(_isNew ? tx('New recipe', 'وصفة جديدة') : tx('Edit recipe', 'تعديل الوصفة'),
            style: const TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          if (!_isNew)
            IconButton(
              tooltip: tx('Delete', 'احذف'),
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline_rounded, color: C.blush),
            ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FilledButton(
              style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10)),
              onPressed: _save,
              child: Text(tx('Save', 'حفظ')),
            ),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              // Photos
              SizedBox(
                height: 100,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _PhotoTile(
                      onTap: _pickPhotos,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.add_a_photo_rounded, color: C.brown),
                          const SizedBox(height: 4),
                          Text(tx('Photo', 'صورة'), style: const TextStyle(fontWeight: FontWeight.w800, color: C.brown)),
                        ],
                      ),
                    ),
                    for (final p in r.photos)
                      Stack(children: [
                        _PhotoTile(child: RepoImage(p, cacheWidth: 300)),
                        PositionedDirectional(
                          end: 14,
                          top: 4,
                          child: GestureDetector(
                            onTap: () => setState(() => r.photos.remove(p)),
                            child: const Bubble('✕', size: 26, color: Colors.white),
                          ),
                        ),
                      ]),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              BilingualNameField(
                fields: _names,
                hint: tx('Recipe name', 'اسم الوصفة'),
                icon: Icons.restaurant_menu_rounded,
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
              ),
              const SizedBox(height: 10),
              Row(children: [
                CountStepper(
                  value: r.servings,
                  suffix: tx(' servings', ' حصص'),
                  onChanged: (v) => setState(() => r.servings = v),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _minutes,
                    keyboardType: TextInputType.number,
                    decoration: deco(tx('Minutes', 'دقائق'), icon: Icons.timer_outlined),
                  ),
                ),
              ]),

              // Ingredients
              _label(tx('Ingredients', 'المكونات')),
              for (var i = 0; i < r.ingredients.length; i++) _ingredientRow(i),
              TextField(
                controller: _ing,
                keyboardType: TextInputType.multiline,
                maxLines: null,
                onChanged: (v) => _splitInto(_ing, v, _addIngredient),
                decoration: deco(tx('e.g. 200 g pasta  ⏎', 'مثلاً: ٢ كيلو طحين  ⏎'), icon: Icons.add_rounded),
              ),
              if (suggestions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final s in suggestions)
                      ActionChip(
                        backgroundColor: C.latte,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        label: Text('${emojiFor(s.name)} ${s.label}', style: bold),
                        onPressed: () => setState(() {
                          final p = parseLine(_ing.text);
                          r.ingredients.add(Ingredient(name: s.name, ar: s.ar, qty: p.qty, unit: p.unit));
                          _ing.clear();
                        }),
                      ),
                  ]),
                ),

              // Steps
              _label(tx('Steps', 'الطريقة')),
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: _steps.length,
                onReorderItem: (from, to) => setState(() {
                  _steps.insert(to, _steps.removeAt(from));
                }),
                itemBuilder: (context, i) {
                  final s = _steps[i];
                  return Padding(
                    key: ObjectKey(s),
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Soft(
                      padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
                      radius: 16,
                      child: Row(children: [
                        ReorderableDragStartListener(
                          index: i,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Bubble('${i + 1}', size: 30),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TextField(
                            controller: s.c,
                            maxLines: null,
                            decoration: const InputDecoration(
                                border: InputBorder.none, isDense: true),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(() {
                            _steps.remove(s);
                          }),
                          icon: const Icon(Icons.close_rounded, size: 18, color: C.muted),
                        ),
                      ]),
                    ),
                  );
                },
              ),
              TextField(
                controller: _step,
                keyboardType: TextInputType.multiline,
                maxLines: null,
                onChanged: (v) => _splitInto(_step, v, _addStep),
                decoration: deco(tx('Next step… ⏎  (paste a whole list too)', 'الخطوة الجاية… ⏎  (أو الصق القائمة كلها)'), icon: Icons.add_rounded),
              ),

              _label(tx('Extras', 'إضافات')),
              TextField(
                controller: _tags,
                decoration: deco(tx('Tags: quick, vegetarian, kids…', 'وسوم: سريع، نباتي، للأولاد…'), icon: Icons.tag_rounded),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notes,
                maxLines: 4,
                minLines: 2,
                decoration: deco(tx('Notes', 'ملاحظات'), icon: Icons.sticky_note_2_outlined),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 10),
        child: SizedBox(
          width: 100,
          height: 100,
          child: Soft(padding: EdgeInsets.zero, radius: 20, color: C.latte, onTap: onTap, child: child),
        ),
      );
}
