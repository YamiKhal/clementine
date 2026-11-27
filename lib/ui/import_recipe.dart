import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../globals.dart';
import '../i18n.dart';
import '../services/recipe_import.dart';
import '../theme.dart';
import 'recipe_editor.dart';

/// Paste (or share) a recipe link → the recipe editor opens pre-filled.
Future<void> importRecipe(BuildContext context, [String? shared]) async {
  var url = shared == null ? null : RecipeImport.findUrl(shared);
  if (url == null) {
    final clip = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (!context.mounted) return;
    final c = TextEditingController(text: clip == null ? '' : (RecipeImport.findUrl(clip) ?? ''));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.cream,
        title: Text(tx('Recipe from a link', 'وصفة من رابط'), style: const TextStyle(fontWeight: FontWeight.w900)),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: deco('https://…', icon: Icons.link_rounded),
          onSubmitted: (_) => Navigator.pop(ctx, true),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tx('Cancel', 'إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tx('Import', 'استورد'))),
        ],
      ),
    );
    url = ok == true ? RecipeImport.findUrl(c.text) : null;
    c.dispose();
    if (url == null || !context.mounted) return;
  }

  // little "fetching" dialog
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        backgroundColor: C.cream,
        content: Row(children: [
          const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
          const SizedBox(width: 16),
          Expanded(child: Text(tx('Reading the recipe…', 'عم نقرأ الوصفة…'), style: bold)),
        ]),
      ),
    ),
  );
  try {
    final recipe = await RecipeImport.fromUrl(url);
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    if (recipe == null) {
      toast(tx('No recipe found on that page 🤔', 'ما لقينا وصفة بهالصفحة 🤔'));
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => RecipeEditor(recipe: recipe, imported: true)),
    );
  } catch (e) {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    toast(tx('Couldn\'t open that link (offline?)', 'ما قدرنا نفتح الرابط (بدون إنترنت؟)'));
  }
}
