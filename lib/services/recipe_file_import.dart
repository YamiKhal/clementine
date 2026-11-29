import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/units.dart';
import '../globals.dart';
import '../models.dart';
import 'recipe_import.dart';

/// Recipes from a JSON or CSV file (or pasted text): exported from a website,
/// saved from another app, or written by an AI like ChatGPT.
///
/// JSON — any of:
///   • one recipe or a list of recipes, or {"recipes": [...]}
///   • schema.org "Recipe" (what recipe websites embed)
///   • loose shapes: name/title, ingredients (strings or objects with
///     name/item + quantity/amount + unit), steps/instructions/directions
///     (list or text), servings/serves/yield, minutes/time/total_time, tags,
///     notes/description, image
/// CSV — a header row, then either
///   • one recipe per row: name, ingredients, steps, servings, minutes, tags,
///     notes (ingredients/steps separated by new lines, ";" or "|"), or
///   • one ingredient per row: recipe, ingredient, quantity, unit (+ step)
abstract final class RecipeFileImport {
  /// Text pasted or read from a file → recipes (empty when nothing found).
  static Future<List<Recipe>> parse(String text, {bool downloadImages = true}) async {
    final t = text.trim().replaceFirst('﻿', '');
    if (t.isEmpty) return const [];
    final jsonText = _jsonPart(t);
    if (jsonText != null) {
      Object? data;
      try {
        data = jsonDecode(jsonText);
      } catch (_) {
        try {
          data = jsonDecode(_relaxed(jsonText)); // AI-written JSON is often a bit off
        } catch (_) {}
      }
      if (data != null) return _fromJson(data, downloadImages);
    }
    return _fromCsv(t);
  }

  /// JSON inside the text — also when an AI wrapped it in ```json fences.
  static String? _jsonPart(String t) {
    final fence = RegExp(r'```(?:json)?\s*([\s\S]*?)```').firstMatch(t);
    final s = (fence?.group(1) ?? t).trim();
    if (s.startsWith('{') || s.startsWith('[')) return s;
    final a = s.indexOf(RegExp(r'[\[{]'));
    if (a > 0 && a < 200) return s.substring(a); // "Here are your recipes: [ ... ]"
    return null;
  }

  /// Fixes what AIs and hand-editing get wrong: raw line breaks/tabs inside
  /// strings, trailing commas, “smart quotes” around keys/values.
  static String _relaxed(String s) {
    final b = StringBuffer();
    var inStr = false;
    for (var i = 0; i < s.length; i++) {
      final c = s[i];
      if (inStr) {
        if (c == r'\') {
          b.write(c);
          if (i + 1 < s.length) b.write(s[++i]);
          continue;
        }
        if (c == '"' || c == '”' || c == '“') {
          inStr = false;
          b.write('"');
          continue;
        }
        b.write(switch (c) { '\n' => r'\n', '\r' => '', '\t' => r'\t', _ => c });
      } else {
        if (c == '"' || c == '“' || c == '”') {
          inStr = true;
          b.write('"');
        } else {
          b.write(c);
        }
      }
    }
    return b.toString().replaceAllMapped(RegExp(r',\s*([}\]])'), (m) => m[1]!);
  }

  // ------------------------------------------------------------------- JSON

  static Future<List<Recipe>> _fromJson(Object? v, bool images) async {
    final maps = <Map<String, dynamic>>[];
    void collect(Object? n) {
      if (n is List) {
        n.forEach(collect);
      } else if (n is Map) {
        final m = Map<String, dynamic>.from(n);
        final inner = m['recipes'] ?? m['@graph'] ?? m['items'] ?? m['data'];
        if (inner is List && !_looksLikeRecipe(m)) {
          collect(inner);
        } else if (_looksLikeRecipe(m)) {
          maps.add(m);
        }
      }
    }

    collect(v);
    final out = <Recipe>[];
    for (final m in maps) {
      final r = RecipeImport.isSchemaRecipe(m) ? await RecipeImport.fromSchema(m) : await _fromLoose(m, images);
      if (r.name.trim().isNotEmpty) out.add(r);
    }
    return out;
  }

  static bool _looksLikeRecipe(Map m) =>
      RecipeImport.isSchemaRecipe(m) ||
      (_pick(m, _nameKeys) != null && (_pick(m, _ingKeys) != null || _pick(m, _stepKeys) != null));

  static const _nameKeys = ['name', 'title', 'recipe', 'recipe_name', 'recipeName', 'dish', 'الاسم', 'اسم'];
  static const _ingKeys = ['ingredients', 'ingredient_list', 'items', 'المكونات', 'مكونات'];
  static const _stepKeys = ['steps', 'instructions', 'directions', 'method', 'preparation', 'الطريقة', 'خطوات'];
  static const _servKeys = ['servings', 'serves', 'yield', 'portions', 'recipeYield', 'حصص'];
  static const _timeKeys = ['minutes', 'total_time', 'totalTime', 'time', 'total_time_minutes', 'cook_time', 'cookTime', 'duration'];
  static const _prepKeys = ['prep_time', 'prepTime'];
  static const _tagKeys = ['tags', 'tag', 'category', 'categories', 'cuisine', 'keywords'];
  static const _noteKeys = ['notes', 'note', 'description', 'summary', 'tips'];
  static const _imgKeys = ['image', 'image_url', 'imageUrl', 'photo', 'picture'];

  static Object? _pick(Map m, List<String> keys) {
    for (final k in keys) {
      if (m.containsKey(k) && m[k] != null && m[k].toString().trim().isNotEmpty) return m[k];
    }
    // case-insensitive fallback
    final lower = {for (final e in m.entries) e.key.toString().toLowerCase(): e.value};
    for (final k in keys) {
      final v = lower[k.toLowerCase()];
      if (v != null && v.toString().trim().isNotEmpty) return v;
    }
    return null;
  }

  static Future<Recipe> _fromLoose(Map<String, dynamic> m, bool images) async {
    final (name, ar) = store.splitName(_pick(m, _nameKeys).toString().trim());
    final ings = <Ingredient>[];
    for (final i in _list(_pick(m, _ingKeys))) {
      final ing = _ingredient(i);
      if (ing != null) ings.add(ing);
    }
    final photos = <String>[];
    final img = _pick(m, _imgKeys);
    final imgUrl = img is String ? img : (img is Map ? img['url']?.toString() : null);
    if (images && imgUrl != null && imgUrl.startsWith('http')) {
      try {
        final r = await http.get(Uri.parse(imgUrl)).timeout(const Duration(seconds: 15));
        if (r.statusCode == 200 && r.bodyBytes.length < 8 * 1024 * 1024) {
          photos.add(await store.addPhotoBytes(r.bodyBytes, ext: imgUrl.toLowerCase().contains('.png') ? 'png' : 'jpg'));
        }
      } catch (_) {}
    }
    final total = _minutes(_pick(m, _timeKeys));
    final prep = _minutes(_pick(m, _prepKeys));
    return Recipe(
      name: name,
      nameAr: ar,
      servings: (_int(_pick(m, _servKeys)) ?? 2).clamp(1, 50),
      minutes: total ?? prep,
      ingredients: ings,
      steps: _steps(_pick(m, _stepKeys)),
      tags: [
        for (final t in _list(_pick(m, _tagKeys)))
          if (t.toString().trim().isNotEmpty) t.toString().trim(),
      ],
      notes: (_pick(m, _noteKeys) ?? '').toString().trim(),
    );
  }

  /// "200 g flour" or {"name": "flour", "quantity": 200, "unit": "g"} …
  static Ingredient? _ingredient(Object? i) {
    if (i is String) {
      final p = parseLine(i.replaceFirst(RegExp(r'^\s*[-•*]\s*'), ''));
      if (p.name.trim().isEmpty) return null;
      final (n, a) = store.splitName(p.name);
      return Ingredient(name: n, ar: a, qty: p.qty, unit: p.unit);
    }
    if (i is Map) {
      final rawName = (_pick(i, const ['name', 'item', 'ingredient', 'food', 'product', 'الاسم']) ?? '').toString();
      if (rawName.trim().isEmpty) return null;
      final q = _pick(i, const ['quantity', 'qty', 'amount', 'count', 'الكمية']);
      final u = (_pick(i, const ['unit', 'units', 'measure', 'الوحدة']) ?? '').toString();
      double? qty = q is num ? q.toDouble() : (q == null ? null : parseNum(q.toString()));
      var unit = unitAliases[u.toLowerCase().trim()] ?? u.trim();
      if (q is String && qty == null) {
        // "2 cups" in the quantity field
        final p = parseLine('$q x');
        qty = p.qty;
        if (unit.isEmpty) unit = p.unit;
      }
      final (n, a) = store.splitName(rawName.trim());
      return Ingredient(name: n, ar: a, qty: qty, unit: unit);
    }
    return null;
  }

  static List<Object?> _list(Object? v) {
    if (v == null) return const [];
    if (v is List) return v;
    if (v is String) {
      return v.split(RegExp(r'\r?\n|;|\|')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    }
    return [v];
  }

  static final _numbering = RegExp(r'^\s*(?:step\s*)?\d+\s*[.):-]\s*', caseSensitive: false);

  static List<String> _steps(Object? v) {
    final out = <String>[];
    void walk(Object? n) {
      if (n == null) return;
      if (n is String) {
        // one block of text: split on new lines, or on "1." "2." numbering
        var parts = n.split(RegExp(r'\r?\n+'));
        if (parts.length == 1) parts = n.split(RegExp(r'(?=(?:^|\s)\d+[.)]\s)'));
        for (final p in parts) {
          final t = p.replaceFirst(_numbering, '').trim();
          if (t.isNotEmpty) out.add(t);
        }
      } else if (n is List) {
        n.forEach(walk);
      } else if (n is Map) {
        walk(n['text'] ?? n['step'] ?? n['instruction'] ?? n['description'] ?? n['itemListElement'] ?? n['name']);
      }
    }

    walk(v);
    return out;
  }

  static int? _int(Object? v) {
    if (v is num) return v.round();
    if (v is List && v.isNotEmpty) return _int(v.first);
    final m = RegExp(r'\d+').firstMatch(v?.toString() ?? '');
    return m == null ? null : int.tryParse(m.group(0)!);
  }

  /// 45, "45", "45 min", "1 hour 20 minutes", "PT1H20M"
  static int? _minutes(Object? v) {
    if (v == null) return null;
    if (v is num) return v.round();
    final s = v.toString().toLowerCase();
    final iso = RegExp(r'^p(?:(\d+)d)?t?(?:(\d+)h)?(?:(\d+)m)?').firstMatch(s);
    if (iso != null && s.startsWith('p')) {
      final t = (int.tryParse(iso.group(1) ?? '') ?? 0) * 1440 +
          (int.tryParse(iso.group(2) ?? '') ?? 0) * 60 +
          (int.tryParse(iso.group(3) ?? '') ?? 0);
      return t > 0 ? t : null;
    }
    final h = RegExp(r'(\d+(?:[.,]\d+)?)\s*(?:h|hr|hrs|hour|hours|ساعة|ساعات)').firstMatch(s);
    final m = RegExp(r'(\d+)\s*(?:m|min|mins|minute|minutes|دقيقة|دقائق)').firstMatch(s);
    if (h != null || m != null) {
      final hours = double.tryParse((h?.group(1) ?? '0').replaceAll(',', '.')) ?? 0;
      return (hours * 60).round() + (int.tryParse(m?.group(1) ?? '') ?? 0);
    }
    return _int(s);
  }

  // -------------------------------------------------------------------- CSV

  static List<Recipe> _fromCsv(String text) {
    final rows = csvRows(text);
    if (rows.length < 2) return const [];
    final header = [for (final h in rows.first) h.trim().toLowerCase()];
    int col(List<String> names) {
      for (final n in names) {
        final i = header.indexOf(n.toLowerCase());
        if (i >= 0) return i;
      }
      return -1;
    }

    String cell(List<String> r, int i) => (i >= 0 && i < r.length) ? r[i].trim() : '';
    final iRecipe = col(const ['recipe', 'recipe name', 'recipe_name', 'dish', 'name', 'title']);
    final iIng = col(const ['ingredients', 'ingredient list']);
    final iOneIng = col(const ['ingredient', 'item', 'food']);
    final iQty = col(const ['quantity', 'qty', 'amount']);
    final iUnit = col(const ['unit', 'units', 'measure']);
    final iSteps = col(const ['steps', 'instructions', 'directions', 'method', 'step', 'instruction']);
    final iServ = col(const ['servings', 'serves', 'yield', 'portions']);
    final iTime = col(const ['minutes', 'time', 'total time', 'total_time', 'cook time', 'cook_time']);
    final iTags = col(const ['tags', 'tag', 'category', 'cuisine']);
    final iNotes = col(const ['notes', 'description']);
    if (iRecipe < 0) return const [];

    final byName = <String, Recipe>{};
    for (final r in rows.skip(1)) {
      final name = cell(r, iRecipe);
      if (name.isEmpty) continue;
      final recipe = byName.putIfAbsent(name, () {
        final (n, a) = store.splitName(name);
        return Recipe(name: n, nameAr: a);
      });
      // one-recipe-per-row cells
      if (iIng >= 0) {
        for (final line in _list(cell(r, iIng))) {
          final ing = _ingredient(line);
          if (ing != null) recipe.ingredients.add(ing);
        }
      }
      // one-ingredient-per-row
      if (iOneIng >= 0 && iIng < 0 && cell(r, iOneIng).isNotEmpty) {
        final qtyText = cell(r, iQty), unitText = cell(r, iUnit);
        final ing = (iQty >= 0 || iUnit >= 0)
            ? _ingredient({'name': cell(r, iOneIng), 'quantity': qtyText.isEmpty ? null : qtyText, 'unit': unitText})
            : _ingredient(cell(r, iOneIng));
        if (ing != null) recipe.ingredients.add(ing);
      }
      if (iSteps >= 0 && cell(r, iSteps).isNotEmpty) recipe.steps.addAll(_steps(cell(r, iSteps)));
      final serv = _int(cell(r, iServ));
      if (serv != null) recipe.servings = serv.clamp(1, 50);
      final mins = _minutes(cell(r, iTime));
      if (mins != null) recipe.minutes = mins;
      for (final t in _list(cell(r, iTags))) {
        final s = t.toString().trim();
        if (s.isNotEmpty && !recipe.tags.contains(s)) recipe.tags.add(s);
      }
      if (cell(r, iNotes).isNotEmpty && recipe.notes.isEmpty) recipe.notes = cell(r, iNotes);
    }
    return byName.values.where((r) => r.ingredients.isNotEmpty || r.steps.isNotEmpty).toList();
  }

  /// RFC 4180-ish CSV: quotes, "" escapes, commas/new lines inside quotes.
  /// Also accepts ";" or tab as separator (Excel in many regions).
  static List<List<String>> csvRows(String text) {
    final firstLine = text.split('\n').first;
    final sep = [',', ';', '\t'].reduce((a, b) => a.allMatches(firstLine).length >= b.allMatches(firstLine).length ? a : b);
    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var quoted = false;
    for (var i = 0; i < text.length; i++) {
      final c = text[i];
      if (quoted) {
        if (c == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            quoted = false;
          }
        } else {
          cell.write(c);
        }
      } else if (c == '"') {
        quoted = true;
      } else if (c == sep) {
        row.add(cell.toString());
        cell.clear();
      } else if (c == '\n' || c == '\r') {
        if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
        row.add(cell.toString());
        cell.clear();
        if (row.any((x) => x.trim().isNotEmpty)) rows.add(row);
        row = <String>[];
      } else {
        cell.write(c);
      }
    }
    row.add(cell.toString());
    if (row.any((x) => x.trim().isNotEmpty)) rows.add(row);
    return rows;
  }

  /// A ready-made request for ChatGPT & co. that produces importable JSON.
  static const aiPrompt = '''Give me the recipe(s) as JSON only, in this exact format (a list, one object per recipe):
[
  {
    "name": "Recipe name",
    "servings": 4,
    "minutes": 45,
    "ingredients": ["500 g chicken", "2 tbsp olive oil", "1 tsp salt"],
    "steps": ["First step", "Second step"],
    "tags": ["dinner"],
    "notes": ""
  }
]
Use metric units (g, kg, ml, l, tsp, tbsp, cup, pcs) and put the amount before the ingredient.''';
}
