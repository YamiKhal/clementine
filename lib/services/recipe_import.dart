import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/units.dart';
import '../globals.dart';
import '../models.dart';

/// Reads a recipe from a web page. Almost every recipe site embeds a
/// schema.org "Recipe" block (JSON-LD) for search engines — we use that.
abstract final class RecipeImport {
  static final _urlRe = RegExp(r'https?://[^\s<>"]+');

  /// First link inside shared text ("Look at this! https://…").
  static String? findUrl(String text) => _urlRe.firstMatch(text)?.group(0);

  static Future<Recipe?> fromUrl(String url) async {
    final r = await http.get(Uri.parse(url), headers: {
      'User-Agent': 'Mozilla/5.0 (compatible; Clementine recipe import)',
      'Accept': 'text/html,application/xhtml+xml',
    }).timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    return fromHtml(utf8.decode(r.bodyBytes, allowMalformed: true), url);
  }

  /// Recipe from a page's HTML (null when it has no schema.org Recipe).
  static Future<Recipe?> fromHtml(String html, String url) async {
    final data = _findRecipe(html);
    if (data == null) return null;
    return _toRecipe(data, url);
  }

  static Map<String, dynamic>? _findRecipe(String html) {
    final scripts = RegExp(
      r'<script[^>]*type\s*=\s*"?application/ld\+json"?[^>]*>([\s\S]*?)</script>',
      caseSensitive: false,
    ).allMatches(html);
    for (final m in scripts) {
      try {
        final found = _search(jsonDecode(m.group(1)!.trim()));
        if (found != null) return found;
      } catch (_) {}
    }
    return null;
  }

  static Map<String, dynamic>? _search(Object? node) {
    if (node is List) {
      for (final n in node) {
        final f = _search(n);
        if (f != null) return f;
      }
    } else if (node is Map) {
      final t = node['@type'];
      final isRecipe = t == 'Recipe' || (t is List && t.contains('Recipe'));
      if (isRecipe) return Map<String, dynamic>.from(node);
      for (final k in ['@graph', 'mainEntity', 'itemListElement']) {
        final f = _search(node[k]);
        if (f != null) return f;
      }
    }
    return null;
  }

  static String _clean(String s) => s
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&#39;', "'")
      .replaceAll('&quot;', '"')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static List<String> _steps(Object? v) {
    final out = <String>[];
    void walk(Object? n) {
      if (n is String) {
        for (final line in n.split(RegExp(r'\n+'))) {
          final t = _clean(line);
          if (t.isNotEmpty) out.add(t);
        }
      } else if (n is List) {
        n.forEach(walk);
      } else if (n is Map) {
        if (n['itemListElement'] != null) {
          walk(n['itemListElement']);
        } else {
          walk(n['text'] ?? n['name']);
        }
      }
    }

    walk(v);
    return out;
  }

  /// ISO 8601 duration "PT1H20M" -> 80
  static int? _minutes(Object? v) {
    if (v is! String) return null;
    final m = RegExp(r'P(?:(\d+)D)?T?(?:(\d+)H)?(?:(\d+)M)?').firstMatch(v);
    if (m == null) return null;
    final d = int.tryParse(m.group(1) ?? '') ?? 0;
    final h = int.tryParse(m.group(2) ?? '') ?? 0;
    final mi = int.tryParse(m.group(3) ?? '') ?? 0;
    final total = d * 1440 + h * 60 + mi;
    return total > 0 ? total : null;
  }

  static String? _image(Object? v) {
    if (v is String) return v;
    if (v is List && v.isNotEmpty) return _image(v.first);
    if (v is Map) return (v['url'] ?? v['contentUrl'])?.toString();
    return null;
  }

  /// A schema.org "Recipe" object (from a web page, or a JSON file someone
  /// saved/generated) -> our recipe.
  static bool isSchemaRecipe(Map m) {
    final t = m['@type'];
    return t == 'Recipe' || (t is List && t.contains('Recipe')) || m.containsKey('recipeIngredient');
  }

  static Future<Recipe> fromSchema(Map<String, dynamic> d, {String source = ''}) => _toRecipe(d, source);

  static Future<Recipe> _toRecipe(Map<String, dynamic> d, String url) async {
    final (name, ar) = store.splitName(_clean(d['name']?.toString() ?? 'Recipe'));
    final yieldRaw = d['recipeYield'];
    final yieldText = yieldRaw is List ? yieldRaw.join(' ') : yieldRaw?.toString() ?? '';
    final servings = int.tryParse(RegExp(r'\d+').stringMatch(yieldText) ?? '') ?? 2;

    final ingredients = <Ingredient>[];
    for (final line in (d['recipeIngredient'] ?? d['ingredients'] ?? const []) as List) {
      final p = parseLine(_clean(line.toString()));
      if (p.name.isEmpty) continue;
      final (n, a) = store.splitName(p.name);
      ingredients.add(Ingredient(name: n, ar: a, qty: p.qty, unit: p.unit));
    }

    final photos = <String>[];
    final img = _image(d['image']);
    if (img != null) {
      try {
        final r = await http.get(Uri.parse(img)).timeout(const Duration(seconds: 20));
        if (r.statusCode == 200 && r.bodyBytes.length < 8 * 1024 * 1024) {
          final ext = img.toLowerCase().contains('.png') ? 'png' : 'jpg';
          photos.add(await store.addPhotoBytes(r.bodyBytes, ext: ext));
        }
      } catch (_) {}
    }

    return Recipe(
      name: name,
      nameAr: ar,
      servings: servings.clamp(1, 50),
      minutes: _minutes(d['totalTime']) ?? _minutes(d['cookTime']),
      ingredients: ingredients,
      steps: _steps(d['recipeInstructions']),
      photos: photos,
      notes: url.startsWith('http') ? url : '',
    );
  }
}
