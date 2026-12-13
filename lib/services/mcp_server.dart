/// A small MCP (Model Context Protocol) server inside the Windows app, so an
/// AI assistant (Claude Code, Claude Desktop via a bridge, …) can read and
/// fix the family's recipes, pantry, plan and shopping list.
///
/// - Off by default; turned on in Settings → Windows.
/// - Listens on 127.0.0.1 only and needs the key shown in Settings
///   (`Authorization: Bearer <key>`).
/// - Streamable HTTP transport, JSON responses only (no SSE, no sessions).
/// - Every change goes through the store like a tap in the app: it is saved,
///   synced to the family, and shows a toast with Undo.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/dictionary.dart';
import '../core/emoji.dart';
import '../core/units.dart';
import '../data/store.dart';
import '../i18n.dart';
import '../models.dart';

const mcpDefaultPort = 47231;

/// A fresh random key for the server.
String newMcpKey() {
  final r = Random.secure();
  return List.generate(24, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}

/// The HTTP side: start/stop, auth, Origin checks.
class McpServer extends ChangeNotifier {
  McpServer(this.store, {this.onChange});

  final AppStore store;

  /// Called after a tool changed data (message, snapshot before the change).
  final void Function(String message, Snapshot before)? onChange;

  HttpServer? _http;
  String? error;
  int? port;
  int requests = 0;
  late String _key;

  bool get running => _http != null;
  String get url => 'http://127.0.0.1:${port ?? mcpDefaultPort}/mcp';

  late final tools = McpTools(store, onChange: (m, s) => onChange?.call(m, s));

  Future<void> start({required int port, required String key}) async {
    await stop();
    _key = key;
    try {
      final http = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
      _http = http;
      this.port = http.port;
      error = null;
      http.listen(_serve, onError: (Object e) => debugPrint('mcp: $e'));
    } catch (e) {
      error = e is SocketException ? tx('Port $port is busy', 'المنفذ $port مشغول') : '$e';
      this.port = port;
    }
    notifyListeners();
  }

  Future<void> stop() async {
    final h = _http;
    _http = null;
    if (h != null) await h.close(force: true);
    notifyListeners();
  }

  static bool _localOrigin(String? origin) {
    if (origin == null || origin.isEmpty || origin == 'null') return true;
    final host = Uri.tryParse(origin)?.host;
    return host == 'localhost' || host == '127.0.0.1' || host == '::1' || host == '[::1]';
  }

  Future<void> _serve(HttpRequest req) async {
    final res = req.response;
    try {
      // DNS-rebinding guard: browsers send Origin; only local pages may talk.
      if (!_localOrigin(req.headers.value('origin'))) {
        res.statusCode = HttpStatus.forbidden;
        return;
      }
      if (req.uri.path != '/mcp') {
        res.statusCode = HttpStatus.notFound;
        return;
      }
      final auth = req.headers.value(HttpHeaders.authorizationHeader) ?? '';
      if (!_safeEquals(auth, 'Bearer $_key')) {
        res.statusCode = HttpStatus.unauthorized;
        res.headers.set(HttpHeaders.wwwAuthenticateHeader, 'Bearer realm="clementine"');
        res.write('Missing or wrong key. Copy the setup from Clementine → Settings → Windows.');
        return;
      }
      if (req.method != 'POST') {
        // no server-initiated stream (GET) and no sessions to end (DELETE)
        res.statusCode = HttpStatus.methodNotAllowed;
        res.headers.set(HttpHeaders.allowHeader, 'POST');
        return;
      }
      final body = await utf8.decoder.bind(req).join();
      requests++;
      Object? msg;
      try {
        msg = jsonDecode(body);
      } catch (_) {
        _json(res, McpTools.error(null, -32700, 'Parse error'));
        return;
      }
      if (msg is List) {
        final out = [
          for (final m in msg)
            if (await tools.handle(m) case final r?) r,
        ];
        if (out.isEmpty) {
          res.statusCode = HttpStatus.accepted;
        } else {
          _json(res, out);
        }
        return;
      }
      final reply = await tools.handle(msg);
      if (reply == null) {
        res.statusCode = HttpStatus.accepted; // notification / response
      } else {
        _json(res, reply);
      }
    } catch (e) {
      res.statusCode = HttpStatus.internalServerError;
    } finally {
      await res.close();
    }
  }

  static void _json(HttpResponse res, Object body) {
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(body));
  }

  static bool _safeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var d = 0;
    for (var i = 0; i < a.length; i++) {
      d |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return d == 0;
  }
}

/// Tool call failed in a way the AI should read and fix.
class _ToolError implements Exception {
  _ToolError(this.message);
  final String message;
}

/// JSON-RPC + MCP methods and the Clementine tools (no HTTP here).
class McpTools {
  McpTools(this.store, {this.onChange});

  final AppStore store;
  final void Function(String message, Snapshot before)? onChange;

  static const supportedVersions = ['2025-11-25', '2025-06-18', '2025-03-26', '2024-11-05'];

  static Map<String, dynamic> error(Object? id, int code, String message) => {
        'jsonrpc': '2.0',
        'id': id,
        'error': {'code': code, 'message': message},
      };

  static Map<String, dynamic> _ok(Object? id, Object result) => {'jsonrpc': '2.0', 'id': id, 'result': result};

  /// One JSON-RPC message in, the reply out (null for notifications).
  Future<Map<String, dynamic>?> handle(Object? msg) async {
    if (msg is! Map) return error(null, -32600, 'Invalid request');
    final id = msg['id'];
    final method = msg['method'];
    if (method is! String) return null; // a response or junk: nothing to say
    final isNotification = !msg.containsKey('id');
    final params = msg['params'] is Map ? Map<String, dynamic>.from(msg['params'] as Map) : <String, dynamic>{};
    try {
      final Object? result = switch (method) {
        'initialize' => _initialize(params),
        'ping' => <String, dynamic>{},
        'tools/list' => {'tools': _tools},
        'tools/call' => _call(params),
        'resources/list' => {'resources': <Object>[]},
        'prompts/list' => {'prompts': <Object>[]},
        _ when method.startsWith('notifications/') => null,
        _ => throw const _NoMethod(),
      };
      if (isNotification) return null;
      return _ok(id, result ?? <String, dynamic>{});
    } on _NoMethod {
      return isNotification ? null : error(id, -32601, 'Method not found: $method');
    } catch (e) {
      return isNotification ? null : error(id, -32603, '$e');
    }
  }

  Map<String, dynamic> _initialize(Map<String, dynamic> p) {
    final asked = p['protocolVersion'];
    return {
      'protocolVersion': supportedVersions.contains(asked) ? asked : supportedVersions.first,
      'capabilities': {
        'tools': {'listChanged': false},
      },
      'serverInfo': {'name': 'clementine', 'title': 'Clementine family kitchen', 'version': '1.0.0'},
      'instructions': 'Clementine is a family pantry, recipe and meal-planning app. '
          'Names are stored in English (canonical) with an optional Arabic translation ("ar"); '
          'pass Arabic in "ar", not in "name", when you know both. '
          'Units: g, kg, ml, l, tsp, tbsp, cup, lb, oz, pcs, can, pack, bottle, jar, slice, clove, bunch, pinch, serving, or "" for a plain count. '
          'Read with list_*/get_* first and change only what was asked. Changes sync to the whole family; '
          'deleting marks things removed (the app offers Undo).',
    };
  }

  // ------------------------------------------------------------------ tools

  static Map<String, dynamic> _obj(Map<String, dynamic> props, [List<String> required = const []]) => {
        'type': 'object',
        'properties': props,
        if (required.isNotEmpty) 'required': required,
        'additionalProperties': false,
      };

  static const _str = {'type': 'string'};
  static const _num = {'type': 'number'};
  static const _int = {'type': 'integer'};
  static const _bool = {'type': 'boolean'};
  static const _strs = {'type': 'array', 'items': _str};

  static final _ingredient = {
    'oneOf': [
      {'type': 'string', 'description': 'A line like "200 g pasta" or "salt"'},
      _obj({
        'name': {'type': 'string', 'description': 'English name'},
        'ar': {'type': 'string', 'description': 'Arabic name'},
        'qty': {'type': ['number', 'null'], 'description': 'null = to taste'},
        'unit': _str,
        'icon': {'type': 'string', 'description': 'One emoji'},
        'pantryId': {'type': 'string', 'description': 'Link to a pantry item (from list_pantry)'},
      }, ['name']),
    ],
  };

  static final _recipeFields = <String, dynamic>{
    'name': {'type': 'string', 'description': 'English name'},
    'nameAr': {'type': 'string', 'description': 'Arabic name'},
    'emoji': _str,
    'servings': _int,
    'minutes': {'type': ['integer', 'null']},
    'tags': _strs,
    'notes': _str,
    'fav': _bool,
    'ingredients': {'type': 'array', 'items': _ingredient, 'description': 'Replaces the whole list'},
    'steps': {'type': 'array', 'items': _str, 'description': 'Replaces the whole list'},
  };

  static Map<String, dynamic> _tool(String name, String description, Map<String, dynamic> schema,
          {bool readOnly = false, bool destructive = false}) =>
      {
        'name': name,
        'description': description,
        'inputSchema': schema,
        'annotations': {
          'readOnlyHint': readOnly,
          'destructiveHint': destructive,
          'idempotentHint': readOnly,
          'openWorldHint': false,
        },
      };

  static final _tools = [
    _tool('list_recipes', 'List recipes (id, names, servings, time, tags). Optional search text.',
        _obj({'query': _str}), readOnly: true),
    _tool('get_recipe', 'One recipe with all its ingredients and steps.', _obj({'id': _str}, ['id']), readOnly: true),
    _tool('create_recipe', 'Add a new recipe. Returns it with its id.', _obj(_recipeFields, ['name'])),
    _tool(
        'update_recipe',
        'Change a recipe: only the fields given are changed. "ingredients" and "steps" replace the whole list, '
            'so send the full corrected list (get_recipe first).',
        _obj({'id': _str, ..._recipeFields}, ['id'])),
    _tool('delete_recipe', 'Remove a recipe (and its future planned meals).', _obj({'id': _str}, ['id']), destructive: true),
    _tool('list_pantry', 'What is at home: id, names, amount, unit, category, best-before, essentials.',
        _obj({'query': _str, 'include_out': {'type': 'boolean', 'description': 'Include items that ran out (default true)'}}),
        readOnly: true),
    _tool('add_to_pantry', 'Add an amount to the pantry from text like "2 kg flour" (adds to an existing item).',
        _obj({'text': _str}, ['text'])),
    _tool(
        'update_pantry_item',
        'Correct a pantry item: only the fields given are changed.',
        _obj({
          'id': _str,
          'name': _str,
          'ar': _str,
          'qty': _num,
          'unit': _str,
          'category': {'type': 'string', 'description': 'e.g. Fridge, Freezer, Produce, Pantry, Spices, Drinks, Bakery, Household'},
          'expires': {'type': ['string', 'null'], 'description': 'yyyy-MM-dd or null'},
          'essential': {'type': 'boolean', 'description': 'Always keep stocked'},
          'lowAt': {'type': ['number', 'null'], 'description': 'Restock level'},
          'icon': {'type': ['string', 'null'], 'description': 'One emoji, null = automatic'},
        }, ['id'])),
    _tool('remove_pantry_item', 'Remove an item from the pantry.', _obj({'id': _str}, ['id']), destructive: true),
    _tool('get_meal_plan', 'Planned meals from a day (default today) for some days (default 7).',
        _obj({'from': {'type': 'string', 'description': 'yyyy-MM-dd'}, 'days': _int}), readOnly: true),
    _tool(
        'plan_meal',
        'Plan a meal: a recipe (recipeId) or free text (title) on a day.',
        _obj({
          'date': {'type': 'string', 'description': 'yyyy-MM-dd'},
          'slot': {'type': 'string', 'enum': slots},
          'recipeId': _str,
          'title': _str,
          'servings': _num,
        }, ['date', 'slot'])),
    _tool('remove_meal', 'Remove a planned meal by its id (from get_meal_plan).', _obj({'id': _str}, ['id']),
        destructive: true),
    _tool('get_shopping_list', 'The shopping list as the app shows it (planned meals minus pantry, restocks, extras).',
        _obj({}), readOnly: true),
    _tool('add_to_shopping_list', 'Add an extra to the shopping list from text like "2 l milk".',
        _obj({'text': _str}, ['text'])),
    _tool('teach_translation', 'Teach the family dictionary that an English food name is this Arabic word.',
        _obj({'en': _str, 'ar': _str}, ['en', 'ar'])),
  ];

  Map<String, dynamic> _call(Map<String, dynamic> p) {
    final name = p['name'];
    final args = p['arguments'] is Map ? Map<String, dynamic>.from(p['arguments'] as Map) : <String, dynamic>{};
    try {
      final out = _run(name as String? ?? '', args);
      return {
        'content': [
          {'type': 'text', 'text': const JsonEncoder.withIndent(' ').convert(out)},
        ],
        'structuredContent': out,
        'isError': false,
      };
    } on _ToolError catch (e) {
      return {
        'content': [
          {'type': 'text', 'text': e.message},
        ],
        'isError': true,
      };
    }
  }

  Object _run(String name, Map<String, dynamic> a) {
    switch (name) {
      case 'list_recipes':
        final q = (a['query'] as String? ?? '').toLowerCase().trim();
        final list = store.recipes.live
            .where((r) => q.isEmpty || r.searchText.contains(q) || (r.nameAr ?? '').contains(q))
            .toList()
          ..sort((x, y) => x.name.toLowerCase().compareTo(y.name.toLowerCase()));
        return {
          'count': list.length,
          'recipes': [
            for (final r in list)
              {
                'id': r.id,
                'name': r.name,
                if (r.nameAr != null) 'nameAr': r.nameAr,
                'servings': r.servings,
                if (r.minutes != null) 'minutes': r.minutes,
                if (r.tags.isNotEmpty) 'tags': r.tags,
                if (r.fav) 'fav': true,
                'ingredients': r.ingredients.length,
                'steps': r.steps.length,
              },
          ],
        };
      case 'get_recipe':
        return _recipeOut(_recipe(a));
      case 'create_recipe':
        final name = _reqStr(a, 'name');
        final (en, ar) = store.splitName(name);
        final r = Recipe(name: en, nameAr: a['nameAr'] as String? ?? ar);
        _applyRecipe(r, a..remove('name'));
        if (r.emoji.isEmpty) r.emoji = emojiFor(r.name, fallback: '🍲');
        return _change('${r.icon} ${tx('Added', 'انضافت')} ${r.label}', () {
          store.saveRecipe(r);
          return _recipeOut(r);
        });
      case 'update_recipe':
        final r = _recipe(a).copy();
        _applyRecipe(r, a);
        return _change('${r.icon} ${tx('Updated', 'تعدّلت')} ${r.label}', () {
          store.saveRecipe(r);
          return _recipeOut(r);
        });
      case 'delete_recipe':
        final r = _recipe(a);
        return _change('${tx('Removed', 'انحذفت')} ${r.label}', () {
          store.removeRecipe(r);
          return {'deleted': r.id, 'name': r.name};
        });
      case 'list_pantry':
        final q = (a['query'] as String? ?? '').toLowerCase().trim();
        final withOut = a['include_out'] != false;
        final items = store.pantry.live
            .where((p) => withOut || !p.isOut)
            .where((p) => q.isEmpty || p.name.toLowerCase().contains(q) || (p.ar ?? '').contains(q))
            .toList()
          ..sort((x, y) => x.name.toLowerCase().compareTo(y.name.toLowerCase()));
        return {
          'count': items.length,
          'items': [for (final p in items) _pantryOut(p)],
        };
      case 'add_to_pantry':
        final text = _reqStr(a, 'text');
        return _change('🧺 ${tx('Added', 'انضاف')} $text', () {
          final p = store.addPantryText(text);
          if (p == null) throw _ToolError('Nothing changed: give an amount, e.g. "2 kg flour".');
          return _pantryOut(p);
        });
      case 'update_pantry_item':
        final p = _pantry(a);
        return _change('🧺 ${tx('Updated', 'تعدّل')} ${p.label}', () {
          if (a['name'] is String && (a['name'] as String).trim().isNotEmpty) {
            final (en, ar) = store.splitName(a['name'] as String);
            p
              ..name = en
              ..ar = a['ar'] as String? ?? ar ?? p.ar;
          } else if (a['ar'] is String) {
            p.ar = (a['ar'] as String).trim().isEmpty ? null : (a['ar'] as String).trim();
          }
          if (a['qty'] is num) p.qty = max(0, (a['qty'] as num).toDouble());
          if (a.containsKey('unit')) p.unit = _unit(a['unit']);
          if (a['category'] is String) p.category = (a['category'] as String).trim();
          if (a.containsKey('expires')) p.expires = _day(a['expires'], allowNull: true);
          if (a['essential'] is bool) p.essential = a['essential'] as bool;
          if (a.containsKey('lowAt')) p.lowAt = (a['lowAt'] as num?)?.toDouble();
          if (a.containsKey('icon')) p.icon = a['icon'] as String?;
          store.savePantry(p);
          return _pantryOut(p);
        });
      case 'remove_pantry_item':
        final p = _pantry(a);
        return _change('${tx('Removed', 'انحذف')} ${p.label}', () {
          store.removePantry(p);
          return {'removed': p.id, 'name': p.name};
        });
      case 'get_meal_plan':
        final from = a['from'] == null ? dayOnly(DateTime.now()) : parseDay(_day(a['from'])!);
        final days = ((a['days'] as num?)?.toInt() ?? 7).clamp(1, 62);
        final until = addDays(from, days);
        final entries = store.plan.live.where((e) {
          final d = parseDay(e.date);
          return !d.isBefore(from) && d.isBefore(until);
        }).toList()
          ..sort((x, y) => '${x.date}${slots.indexOf(x.slot)}'.compareTo('${y.date}${slots.indexOf(y.slot)}'));
        return {
          'from': dayKey(from),
          'days': days,
          'meals': [for (final e in entries) _planOut(e)],
        };
      case 'plan_meal':
        final date = _day(a['date'])!;
        final slot = a['slot'];
        if (slot is! String || !slots.contains(slot)) throw _ToolError('slot must be one of ${slots.join(', ')}');
        final recipeId = a['recipeId'] as String?;
        final title = a['title'] as String?;
        if (recipeId == null && (title == null || title.trim().isEmpty)) {
          throw _ToolError('Give recipeId (from list_recipes) or a title.');
        }
        if (recipeId != null && store.recipe(recipeId) == null) throw _ToolError('No recipe with id $recipeId');
        return _change('📅 ${tx('Planned', 'انخططت')} ${store.recipe(recipeId)?.label ?? title}', () {
          final e = store.addPlan(parseDay(date), slot,
              recipeId: recipeId, title: title, servings: (a['servings'] as num?)?.toDouble());
          return _planOut(e);
        });
      case 'remove_meal':
        final id = _reqStr(a, 'id');
        final e = store.plan.get(id);
        if (e == null || e.deleted) throw _ToolError('No planned meal with id $id');
        return _change('${tx('Removed', 'انحذفت')} ${store.mealName(e)}', () {
          store.removePlan(e);
          return {'removed': id};
        });
      case 'get_shopping_list':
        final lines = store.shoppingLines();
        return {
          'days': store.settings.shopDays,
          'items': [
            for (final l in lines)
              {
                'name': l.name,
                if (l.ar != null) 'ar': l.ar,
                if (l.qty != null) 'qty': l.qty,
                if (l.unit.isNotEmpty) 'unit': l.unit,
                'kind': l.kind,
                if (l.recipes.isNotEmpty) 'for': [for (final r in l.recipes) r.name],
              },
          ],
        };
      case 'add_to_shopping_list':
        final text = _reqStr(a, 'text');
        return _change('🛒 ${tx('Added', 'انضاف')} $text', () {
          store.addShop(text);
          return {'added': text};
        });
      case 'teach_translation':
        final en = _reqStr(a, 'en'), ar = _reqStr(a, 'ar');
        if (isArabic(en) || !isArabic(ar)) throw _ToolError('"en" must be English and "ar" Arabic.');
        return _change('🌐 $en = $ar', () {
          store.learnWord(en, ar);
          return {'learned': {'en': en, 'ar': ar}};
        });
    }
    throw _ToolError('Unknown tool: $name');
  }

  /// Runs a change with a snapshot (so the app can offer Undo) and tells the app.
  Object _change(String message, Object Function() f) {
    final snap = store.snapshot();
    final out = f();
    onChange?.call(message, snap);
    return out;
  }

  // ----------------------------------------------------------------- input

  static String _reqStr(Map<String, dynamic> a, String key) {
    final v = a[key];
    if (v is! String || v.trim().isEmpty) throw _ToolError('"$key" is required.');
    return v.trim();
  }

  Recipe _recipe(Map<String, dynamic> a) {
    final id = _reqStr(a, 'id');
    final r = store.recipe(id);
    if (r == null || r.deleted) throw _ToolError('No recipe with id $id (use list_recipes).');
    return r;
  }

  PantryItem _pantry(Map<String, dynamic> a) {
    final id = _reqStr(a, 'id');
    final p = store.pantry.get(id);
    if (p == null || p.deleted) throw _ToolError('No pantry item with id $id (use list_pantry).');
    return p;
  }

  static String? _day(Object? v, {bool allowNull = false}) {
    if (v == null && allowNull) return null;
    if (v is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v)) {
      try {
        return dayKey(parseDay(v));
      } catch (_) {}
    }
    throw _ToolError('Dates are yyyy-MM-dd, got $v');
  }

  static String _unit(Object? v) {
    if (v == null) return '';
    final u = '$v'.trim().toLowerCase();
    if (u.isEmpty) return '';
    return unitAliases[u] ?? u;
  }

  Ingredient _ingredientIn(Object? v) {
    if (v is String) {
      final p = parseLine(v);
      final (name, ar) = store.splitName(p.name.trim().isEmpty ? v : p.name);
      if (name.isEmpty) throw _ToolError('Empty ingredient');
      return Ingredient(name: name, ar: ar, qty: p.qty, unit: p.unit);
    }
    if (v is Map) {
      final m = Map<String, dynamic>.from(v);
      final typed = _reqStr(m, 'name');
      var (name, ar) = store.splitName(typed);
      final givenAr = (m['ar'] as String?)?.trim();
      if (givenAr != null && givenAr.isNotEmpty) ar = givenAr;
      final pantryId = m['pantryId'] as String?;
      if (pantryId != null && store.pantry.get(pantryId) == null) throw _ToolError('No pantry item with id $pantryId');
      return Ingredient(
        name: name,
        ar: ar,
        qty: (m['qty'] as num?)?.toDouble(),
        unit: _unit(m['unit']),
        icon: m['icon'] as String?,
        pantryId: pantryId,
      );
    }
    throw _ToolError('Ingredients are strings ("200 g pasta") or objects with a name.');
  }

  void _applyRecipe(Recipe r, Map<String, dynamic> a) {
    if (a['name'] is String && (a['name'] as String).trim().isNotEmpty) {
      final (en, ar) = store.splitName(a['name'] as String);
      r
        ..name = en
        ..nameAr = a['nameAr'] as String? ?? ar;
    } else if (a['nameAr'] is String) {
      r.nameAr = (a['nameAr'] as String).trim().isEmpty ? null : (a['nameAr'] as String).trim();
    }
    if (a['emoji'] is String) r.emoji = (a['emoji'] as String).trim();
    if (a['servings'] is num) r.servings = max(1, (a['servings'] as num).round());
    if (a.containsKey('minutes')) r.minutes = (a['minutes'] as num?)?.round();
    if (a['tags'] is List) r.tags = [for (final t in a['tags'] as List) '$t'.replaceAll('#', '').trim()]..removeWhere((t) => t.isEmpty);
    if (a['notes'] is String) r.notes = (a['notes'] as String).trim();
    if (a['fav'] is bool) r.fav = a['fav'] as bool;
    if (a['ingredients'] is List) r.ingredients = [for (final i in a['ingredients'] as List) _ingredientIn(i)];
    if (a['steps'] is List) r.steps = [for (final s in a['steps'] as List) '$s'.trim()]..removeWhere((s) => s.isEmpty);
  }

  // ---------------------------------------------------------------- output

  Map<String, dynamic> _recipeOut(Recipe r) => {
        'id': r.id,
        'name': r.name,
        if (r.nameAr != null) 'nameAr': r.nameAr,
        'emoji': r.icon,
        'servings': r.servings,
        if (r.minutes != null) 'minutes': r.minutes,
        'tags': r.tags,
        if (r.notes.isNotEmpty) 'notes': r.notes,
        'fav': r.fav,
        'photos': r.photos.length,
        'ingredients': [
          for (final i in r.ingredients)
            {
              'name': i.name,
              if (i.ar != null) 'ar': i.ar,
              'qty': i.qty,
              'unit': i.unit,
              if (i.icon != null) 'icon': i.icon,
              if (i.pantryId != null) 'pantryId': i.pantryId,
              'inPantry': store.pantryFor(i)?.name,
            },
        ],
        'steps': r.steps,
        'lastChangedBy': r.by,
      };

  static Map<String, dynamic> _pantryOut(PantryItem p) => {
        'id': p.id,
        'name': p.name,
        if (p.ar != null) 'ar': p.ar,
        'qty': p.qty,
        'unit': p.unit,
        'category': p.category,
        if (p.expires != null) 'expires': p.expires,
        if (p.essential) 'essential': true,
        if (p.lowAt != null) 'lowAt': p.lowAt,
        if (p.everyday) 'onTheTable': true,
        if (p.isLeftover) 'leftover': true,
      };

  Map<String, dynamic> _planOut(PlanEntry e) => {
        'id': e.id,
        'date': e.date,
        'slot': e.slot,
        'meal': store.mealName(e),
        if (e.recipeId != null) 'recipeId': e.recipeId,
        if (e.servings != null) 'servings': e.servings,
        'status': e.status,
      };
}

class _NoMethod implements Exception {
  const _NoMethod();
}
