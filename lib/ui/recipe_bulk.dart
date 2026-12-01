import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../services/photo_match.dart';
import '../theme.dart';
import 'kit.dart';

// ------------------------------------------------------------ bulk actions

/// Applies [change] to every recipe in [list], with one Undo for all of them.
void bulkEdit(List<Recipe> list, void Function(Recipe r) change, String done) {
  if (list.isEmpty) return;
  final snap = store.snapshot();
  for (final r in list) {
    change(r);
    store.saveRecipe(r);
  }
  toast(done, undo: snap);
}

void bulkDelete(List<Recipe> list) {
  if (list.isEmpty) return;
  final snap = store.snapshot();
  for (final r in list) {
    store.removeRecipe(r);
  }
  toast(tx('Deleted ${list.length} recipes', 'انحذفت ${list.length} وصفات'), undo: snap);
}

/// Asks for a tag; the tags already used are offered as chips.
Future<String?> askTag(BuildContext context, {required bool remove, List<Recipe> from = const []}) async {
  final known = <String>{
    for (final r in remove ? from : store.recipes.live) ...r.tags,
  }.toList()
    ..sort();
  if (remove && known.isEmpty) {
    toast(tx('These recipes have no tags', 'هالوصفات ما إلها تاغات'));
    return null;
  }
  final c = TextEditingController();
  final tag = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: C.cream,
      title: Text(remove ? tx('Remove a tag', 'شيل تاغ') : tx('Add a tag', 'زيد تاغ'),
          style: const TextStyle(fontWeight: FontWeight.w900)),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (!remove)
            TextField(
              controller: c,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (v) => Navigator.pop(ctx, v),
              decoration: deco(tx('e.g. quick, dessert, kids', 'مثلاً: سريع، حلويات، أطفال'), icon: Icons.sell_outlined),
            ),
          if (known.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final t in known.take(40))
                ActionChip(
                  label: Text(t, style: bold),
                  backgroundColor: Colors.white,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  onPressed: () => Navigator.pop(ctx, t),
                ),
            ]),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tx('Cancel', 'إلغاء'))),
        if (!remove) FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tx('Add', 'زيد'))),
      ],
    ),
  );
  disposeLater([c]);
  final t = tag?.trim() ?? '';
  return t.isEmpty ? null : t;
}

Future<int?> askServings(BuildContext context) async {
  var n = 2;
  return showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        backgroundColor: C.cream,
        title: Text(tx('Servings', 'عدد الحصص'), style: const TextStyle(fontWeight: FontWeight.w900)),
        content: Center(
          heightFactor: 1,
          child: CountStepper(value: n, suffix: ' 🍽', onChanged: (v) => set(() => n = v)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tx('Cancel', 'إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, n), child: Text(tx('Set', 'تمام'))),
        ],
      ),
    ),
  );
}

/// Recipes as JSON (the same shape "Add recipes" reads back). Saved to a
/// file on desktop, copied to the clipboard on phones.
Future<void> exportRecipes(List<Recipe> list) async {
  if (list.isEmpty) return;
  final data = [
    for (final r in list)
      {
        for (final e in r.toJson().entries)
          if (!const {'id', 'updatedAt', 'deleted', 'by', 'photos'}.contains(e.key)) e.key: e.value,
      },
  ];
  final text = const JsonEncoder.withIndent('  ').convert(data);
  if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
    final loc = await getSaveLocation(
      suggestedName: list.length == 1 ? '${list.first.name}.json' : 'recipes.json',
      acceptedTypeGroups: const [XTypeGroup(label: 'JSON', extensions: ['json'])],
    );
    if (loc == null) return;
    var path = loc.path;
    if (!path.toLowerCase().endsWith('.json')) path = '$path.json';
    await File(path).writeAsString(text);
    toast(tx('Saved ${list.length} recipes 💾', 'انحفظت ${list.length} وصفات 💾'));
  } else {
    await Clipboard.setData(ClipboardData(text: text));
    toast(tx('Copied ${list.length} recipes as JSON 📋', 'انسخت ${list.length} وصفات كـ JSON 📋'));
  }
}

// ------------------------------------------------------------- bulk photos

const _imageTypes = XTypeGroup(
  label: 'Images',
  extensions: ['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp', 'tif', 'tiff'],
  mimeTypes: ['image/*'],
  uniformTypeIdentifiers: ['public.image'],
);

bool _isImageName(String n) => RegExp(r'\.(jpe?g|png|webp|gif|bmp|tiff?)$', caseSensitive: false).hasMatch(n);

/// 🖼 Pick many photos (or a whole folder on desktop); each file is matched to
/// a recipe by its name, then optimized and uploaded in batches.
/// Matches against [among] when given (the selected recipes), else all.
Future<void> bulkPhotos(BuildContext context, List<Recipe> among) async {
  List<XFile> files = const [];
  if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: C.cream,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_library_rounded, color: C.brown),
            title: Text(tx('Choose photos', 'اختار صور'), style: bold),
            onTap: () => Navigator.pop(ctx, 'files'),
          ),
          ListTile(
            leading: const Icon(Icons.folder_open_rounded, color: C.brown),
            title: Text(tx('Choose a folder', 'اختار مجلد'), style: bold),
            subtitle: Text(tx('Every photo inside it', 'كل الصور اللي فيه')),
            onTap: () => Navigator.pop(ctx, 'folder'),
          ),
        ]),
      ),
    );
    if (pick == null) return;
    if (pick == 'folder') {
      final dir = await getDirectoryPath();
      if (dir == null) return;
      files = [
        for (final e in Directory(dir).listSync(recursive: true))
          if (e is File && _isImageName(e.path)) XFile(e.path),
      ];
    } else {
      files = await openFiles(acceptedTypeGroups: const [_imageTypes]);
    }
  } else {
    files = await openFiles(acceptedTypeGroups: const [_imageTypes]);
  }
  if (!context.mounted || files.isEmpty) return;
  final pool = among.isNotEmpty ? among : store.recipes.live.toList();
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PhotoMatchScreen(files: files, recipes: pool)));
}

class _Row {
  _Row(this.file);
  final XFile file;
  Recipe? recipe;
  double score = 0;
  String get name => file.name.isNotEmpty ? file.name : file.path.split(RegExp(r'[\\/]')).last;
}

/// Review screen: file → recipe pairs (fix any by tapping), then upload.
class PhotoMatchScreen extends StatefulWidget {
  const PhotoMatchScreen({super.key, required this.files, required this.recipes});
  final List<XFile> files;
  final List<Recipe> recipes;

  @override
  State<PhotoMatchScreen> createState() => _PhotoMatchScreenState();
}

class _PhotoMatchScreenState extends State<PhotoMatchScreen> {
  late final List<_Row> _rows = [
    for (final f in widget.files)
      (() {
        final row = _Row(f);
        final m = PhotoMatch.best(row.name, widget.recipes, (r) => r.name, (r) => r.nameAr);
        row.recipe = m?.item;
        row.score = m?.score ?? 0;
        return row;
      })(),
  ]..sort((a, b) {
      // Unmatched first: those need a look.
      if ((a.recipe == null) != (b.recipe == null)) return a.recipe == null ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

  bool _cover = true;
  bool _replace = false;

  int get _matched => _rows.where((r) => r.recipe != null).length;

  Future<void> _choose(_Row row) async {
    final picked = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.cream,
      builder: (_) => _RecipePicker(store.recipes.live.toList(), hint: PhotoMatch.baseName(row.name)),
    );
    if (picked == null) return;
    setState(() {
      row.recipe = picked is Recipe ? picked : null;
      row.score = picked is Recipe ? 1 : 0;
    });
  }

  Future<void> _upload() async {
    final todo = _rows.where((r) => r.recipe != null).toList();
    if (todo.isEmpty) return;
    final stage = ValueNotifier<(String, double?)>((tx('Getting ready…', 'عم نجهّز…'), null));
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: C.cream,
          content: ValueListenableBuilder(
            valueListenable: stage,
            builder: (_, s, __) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(s.$1, style: bold),
              const SizedBox(height: 14),
              LinearProgressIndicator(value: s.$2, minHeight: 8, borderRadius: BorderRadius.circular(99)),
            ]),
          ),
        ),
      ),
    );

    // 1) shrink each photo (in the background) and keep it on this device
    final added = <Recipe, List<String>>{};
    var skipped = 0;
    for (var i = 0; i < todo.length; i++) {
      stage.value = (tx('Optimizing photos ${i + 1} / ${todo.length}', 'عم نصغّر الصور ${i + 1} / ${todo.length}'), i / todo.length);
      try {
        final bytes = await todo[i].file.readAsBytes();
        final small = await compute(optimizePhotoTask, bytes);
        if (small == null) {
          skipped++;
          continue;
        }
        final path = await store.addPhotoBytes(small);
        added.putIfAbsent(todo[i].recipe!, () => []).add(path);
      } catch (e) {
        debugPrint('photo ${todo[i].name}: $e');
        skipped++;
      }
    }

    // 2) attach to the recipes (one Undo for everything)
    final snap = store.snapshot();
    for (final e in added.entries) {
      final r = e.key;
      final paths = e.value; // in file-name order
      if (_replace) {
        r.photos = paths;
      } else if (_cover) {
        r.photos = [...paths, ...r.photos.where((p) => !paths.contains(p))];
      } else {
        r.photos = [...r.photos, ...paths];
      }
      store.saveRecipe(r);
    }

    // 3) upload in batches (one commit per batch)
    var uploaded = true;
    void onProgress() {
      final p = store.photoProgress.value;
      if (p != null) {
        stage.value = (tx('Uploading ${p.$1} / ${p.$2}', 'عم نرفع ${p.$1} / ${p.$2}'), p.$2 == 0 ? null : p.$1 / p.$2);
      }
    }

    store.photoProgress.addListener(onProgress);
    stage.value = (tx('Uploading…', 'عم نرفع…'), null);
    try {
      await store.uploadPhotosNow();
    } catch (e) {
      debugPrint('upload photos: $e');
      uploaded = false;
    }
    store.photoProgress.removeListener(onProgress);

    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop(); // progress
    Navigator.of(context).pop(); // this screen
    final n = added.values.fold<int>(0, (s, l) => s + l.length);
    final parts = [
      tx('$n photos added to ${added.length} recipes', 'انضافت $n صور لـ ${added.length} وصفات'),
      if (skipped > 0) tx("$skipped couldn't be read", '$skipped ما انقرأت'),
      if (!uploaded) tx('they\'ll upload when online', 'رح تنرفع لما يرجع النت'),
    ];
    toast('🖼 ${parts.join(' · ')}', undo: snap);
    Future.delayed(const Duration(seconds: 1), stage.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final matched = _matched;
    return Scaffold(
      backgroundColor: C.cream,
      appBar: AppBar(
        backgroundColor: C.cream,
        title: Text(tx('Match photos', 'طابق الصور'), style: const TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Text(
            tx('$matched of ${_rows.length} photos matched by file name. Tap one to change it.',
                'انطابقت $matched من ${_rows.length} صور حسب اسم الملف. اضغط على أي وحدة لتغيّرها.'),
            style: mutedStyle,
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            itemCount: _rows.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final row = _rows[i];
              final r = row.recipe;
              return Soft(
                padding: const EdgeInsets.all(8),
                onTap: () => _choose(row),
                child: Row(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: 56,
                      height: 56,
                      child: Image.file(File(row.file.path),
                          fit: BoxFit.cover,
                          cacheWidth: 168,
                          errorBuilder: (_, __, ___) =>
                              Container(color: C.latte, child: const Icon(Icons.image_outlined, color: C.muted))),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(row.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: mutedStyle.copyWith(fontSize: 12)),
                      const SizedBox(height: 2),
                      Text(
                        r == null ? tx('No match — tap to choose', 'ما في تطابق — اضغط لتختار') : '${r.icon} ${r.label}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w900, color: r == null ? C.blush : C.cocoa),
                      ),
                    ]),
                  ),
                  if (r != null && row.score < 0.98)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 6),
                      child: Tooltip(
                        message: tx('Close match — check it', 'تطابق تقريبي — تأكد منه'),
                        child: const Icon(Icons.help_outline_rounded, color: C.caramel, size: 20),
                      ),
                    ),
                  if (r != null)
                    IconButton(
                      tooltip: tx('Skip this photo', 'تخطّى هالصورة'),
                      onPressed: () => setState(() => row.recipe = null),
                      icon: const Icon(Icons.close_rounded, color: C.muted),
                    )
                  else
                    const Padding(padding: EdgeInsets.all(12), child: Icon(Icons.chevron_right_rounded, color: C.muted)),
                ]),
              );
            },
          ),
        ),
        Material(
          color: Colors.white,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Wrap(spacing: 8, runSpacing: 4, children: [
                  FilterChip(
                    label: Text(tx('Make it the cover', 'خليها الغلاف')),
                    selected: _cover && !_replace,
                    onSelected: _replace ? null : (v) => setState(() => _cover = v),
                  ),
                  FilterChip(
                    label: Text(tx('Replace old photos', 'بدّل الصور القديمة')),
                    selected: _replace,
                    onSelected: (v) => setState(() => _replace = v),
                  ),
                ]),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: matched == 0 ? null : _upload,
                  icon: const Icon(Icons.cloud_upload_rounded),
                  label: Text(tx('Upload $matched photos', 'ارفع $matched صور')),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Searchable recipe list; pops the chosen [Recipe], or `false` for "skip".
class _RecipePicker extends StatefulWidget {
  const _RecipePicker(this.recipes, {required this.hint});
  final List<Recipe> recipes;
  final String hint;

  @override
  State<_RecipePicker> createState() => _RecipePickerState();
}

class _RecipePickerState extends State<_RecipePicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final List<Recipe> list;
    if (q.isEmpty) {
      // Closest to the file name first.
      final scored = [for (final r in widget.recipes) (r, PhotoMatch.score(widget.hint, r.name, r.nameAr))]
        ..sort((a, b) {
          final c = b.$2.compareTo(a.$2);
          return c != 0 ? c : a.$1.label.toLowerCase().compareTo(b.$1.label.toLowerCase());
        });
      list = [for (final s in scored) s.$1];
    } else {
      list = widget.recipes
          .where((r) => r.label.toLowerCase().contains(q) || r.name.toLowerCase().contains(q) || (r.nameAr ?? '').contains(q))
          .toList()
        ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    }
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              autofocus: Platform.isWindows,
              onChanged: (v) => setState(() => _q = v),
              decoration: deco(tx('Search recipes', 'ابحث عن وصفة'), icon: Icons.search_rounded),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.block_rounded, color: C.muted),
            title: Text(tx("Skip — don't use this photo", 'تخطّى — لا تستعمل هالصورة'), style: bold),
            onTap: () => Navigator.pop(context, false),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (_, i) => ListTile(
                leading: RecipeThumb(list[i], size: 40),
                title: Text(list[i].label, style: bold),
                onTap: () => Navigator.pop(context, list[i]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
