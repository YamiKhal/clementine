import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/dictionary.dart';
import '../globals.dart';
import '../i18n.dart';
import '../models.dart';
import '../services/ai_prompt.dart';
import '../services/recipe_file_import.dart';
import '../services/recipe_import.dart';
import '../theme.dart';
import 'kit.dart';
import 'recipe_editor.dart';

/// What the add-recipes window returned: a link, pasted text, or a file's text.
class _Source {
  const _Source({this.url, this.text});
  final String? url;
  final String? text;
}

/// 🔗 Add recipes: paste a link, paste JSON/CSV (e.g. from an AI chat), or pick
/// a .json / .csv file. One recipe opens the editor to check it; several
/// open a list to pick which ones to add.
Future<void> importRecipe(BuildContext context, [String? shared]) async {
  _Source? src;
  if (shared != null) {
    final url = RecipeImport.findUrl(shared);
    src = (url != null && !_looksLikeData(shared)) ? _Source(url: url) : _Source(text: shared);
  } else {
    src = await _askSource(context);
  }
  if (src == null || !context.mounted) return;

  _busy(context, src.url != null ? tx('Reading the recipe…', 'عم نقرأ الوصفة…') : tx('Reading recipes…', 'عم نقرأ الوصفات…'));
  List<Recipe> recipes = const [];
  String? error;
  try {
    if (src.url != null) {
      final r = await RecipeImport.fromUrl(src.url!);
      recipes = r == null ? const [] : [r];
      if (r == null) error = tx('No recipe found on that page 🤔', 'ما لقينا وصفة بهالصفحة 🤔');
    } else {
      recipes = await RecipeFileImport.parse(src.text ?? '');
      if (recipes.isEmpty) {
        error = tx('No recipes found in that file/text 🤔 (JSON or CSV with a name column)',
            'ما لقينا وصفات بهالملف/النص 🤔 (JSON أو CSV فيه عمود للاسم)');
      }
    }
  } catch (_) {
    error = tx('Couldn\'t open that link (offline?)', 'ما قدرنا نفتح الرابط (بدون إنترنت؟)');
  }
  if (!context.mounted) return;
  Navigator.of(context, rootNavigator: true).pop(); // busy dialog
  if (recipes.isEmpty) {
    toast(error ?? tx('Nothing to import', 'ما في شي للاستيراد'));
    return;
  }
  if (recipes.length == 1) {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => RecipeEditor(recipe: recipes.first, imported: true)),
    );
  } else {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => _ImportReview(recipes)));
  }
}

bool _looksLikeData(String t) {
  final s = t.trim();
  return s.startsWith('{') || s.startsWith('[') || s.contains('```') || (s.contains('\n') && s.split('\n').first.contains(','));
}

void _busy(BuildContext context, String text) => showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          backgroundColor: C.cream,
          content: Row(children: [
            const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
            const SizedBox(width: 16),
            Expanded(child: Text(text, style: bold)),
          ]),
        ),
      ),
    );

Future<_Source?> _askSource(BuildContext context) async {
  final clip = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
  if (!context.mounted) return null;
  // Pre-fill with the clipboard when it holds a link or recipe data.
  final pre = RecipeImport.findUrl(clip) != null || _looksLikeData(clip) ? clip.trim() : '';
  final c = TextEditingController(text: pre.length > 20000 ? '' : pre);
  final result = await showDialog<_Source>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: C.cream,
      title: Text(tx('Add recipes', 'أضف وصفات'), style: const TextStyle(fontWeight: FontWeight.w900)),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            controller: c,
            autofocus: pre.isEmpty,
            minLines: 1,
            maxLines: 6,
            keyboardType: TextInputType.multiline,
            decoration: deco(tx('Link, or paste JSON / CSV', 'رابط، أو الصق JSON / CSV'), icon: Icons.link_rounded),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () async {
              final file = await openFile(acceptedTypeGroups: const [
                XTypeGroup(
                  label: 'Recipes',
                  extensions: ['json', 'csv', 'txt'],
                  mimeTypes: ['application/json', 'text/csv', 'text/comma-separated-values', 'text/plain'],
                  uniformTypeIdentifiers: ['public.json', 'public.comma-separated-values-text', 'public.plain-text'],
                ),
              ]);
              if (file == null) return;
              final text = await file.readAsString();
              if (ctx.mounted) Navigator.pop(ctx, _Source(text: text));
            },
            icon: const Icon(Icons.upload_file_rounded),
            label: Text(tx('Choose a file (JSON / CSV)', 'اختر ملف (JSON / CSV)')),
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: aiPrompt(arabic: isAr)));
              toast(tx('Copied — paste it into your AI chat and add what you want 🤖',
                  'انسخ — الصقه بمحادثة الذكاء الاصطناعي واكتب طلبك بعده 🤖'));
            },
            icon: const Icon(Icons.smart_toy_outlined, size: 18),
            label: Text(tx('Copy AI prompt', 'انسخ طلب الذكاء الاصطناعي'),
                style: const TextStyle(fontSize: 12.5)),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tx('Cancel', 'إلغاء'))),
        FilledButton(
          onPressed: () {
            final t = c.text.trim();
            if (t.isEmpty) return;
            final url = RecipeImport.findUrl(t);
            Navigator.pop(ctx, url != null && !_looksLikeData(t) ? _Source(url: url) : _Source(text: t));
          },
          child: Text(tx('Import', 'استورد')),
        ),
      ],
    ),
  );
  disposeLater([c]);
  return result;
}

/// Several recipes at once: tick which to add (ones you already have are
/// unticked), tap one to look at / edit it first.
class _ImportReview extends StatefulWidget {
  const _ImportReview(this.recipes);
  final List<Recipe> recipes;

  @override
  State<_ImportReview> createState() => _ImportReviewState();
}

class _ImportReviewState extends State<_ImportReview> {
  late final List<Recipe> _left = [...widget.recipes];
  late final Set<String> _have = {for (final r in store.recipes.live) dict.key(r.name)};
  late final Set<Recipe> _on = {for (final r in _left) if (!_have.contains(dict.key(r.name))) r};

  void _addAll() {
    final chosen = _left.where(_on.contains).toList();
    final snap = store.snapshot();
    for (final r in chosen) {
      if (r.emoji.isEmpty) r.emoji = r.icon;
      store.saveRecipe(r);
    }
    Navigator.pop(context);
    toast(tx('${chosen.length} recipes added 📖', 'انضافت ${chosen.length} وصفات 📖'), undo: snap);
  }

  Future<void> _open(Recipe r) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => RecipeEditor(recipe: r, imported: true)));
    // saved from the editor? then it's done here
    if (store.recipes.live.any((x) => x.id == r.id) && mounted) {
      setState(() {
        _left.remove(r);
        _on.remove(r);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = _left.where(_on.contains).length;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: C.cream,
        surfaceTintColor: Colors.transparent,
        title: Text(tx('${_left.length} recipes found', 'لقينا ${_left.length} وصفات'),
            style: const TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 100),
        children: [
          for (final r in _left)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Soft(
                padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 10, 6),
                onTap: () => _open(r),
                child: Row(children: [
                  Checkbox(
                    value: _on.contains(r),
                    activeColor: C.brown,
                    onChanged: (v) => setState(() => v == true ? _on.add(r) : _on.remove(r)),
                  ),
                  Bubble(r.icon, size: 40),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.label, style: bold, maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(
                        [
                          tx('${r.ingredients.length} ingredients', '${r.ingredients.length} مكونات'),
                          tx('${r.steps.length} steps', '${r.steps.length} خطوات'),
                          if (_have.contains(dict.key(r.name))) tx('already in your recipes', 'موجودة عندك'),
                        ].join('  ·  '),
                        style: TextStyle(
                          color: _have.contains(dict.key(r.name)) ? C.caramel : C.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ]),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: C.tan),
                ]),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: n == 0 ? null : _addAll,
            icon: const Icon(Icons.menu_book_rounded),
            label: Text(tx('Add $n recipes', 'أضف $n وصفات')),
          ),
        ),
      ),
    );
  }
}
