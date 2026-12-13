import 'dart:convert';
import 'dart:io';

import 'package:clementine/data/store.dart';
import 'package:clementine/globals.dart';
import 'package:clementine/models.dart';
import 'package:clementine/services/mcp_server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePaths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _FakePaths(this.dir);
  final String dir;
  @override
  Future<String?> getApplicationSupportPath() async => dir;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late McpServer server;
  const key = 'test-key';
  final changes = <String>[];
  Snapshot? lastSnap;

  setUpAll(() async {
    HttpOverrides.global = null; // flutter_test fakes HttpClient (always 400); we want the real one
    final tmp = await Directory.systemTemp.createTemp('clementine_mcp');
    PathProviderPlatform.instance = _FakePaths(tmp.path);
    SharedPreferences.setMockInitialValues({'onlineTranslate': false});
    await store.init();
    server = McpServer(store, onChange: (m, s) {
      changes.add(m);
      lastSnap = s;
    });
    await server.start(port: 0, key: key); // any free port
    expect(server.running, isTrue);
  });

  tearDownAll(() => server.stop());

  var nextId = 1;
  Future<(int, Object?)> post(Object body, {String auth = 'Bearer $key', String? origin}) async {
    final c = HttpClient();
    try {
      final req = await c.postUrl(Uri.parse(server.url));
      req.headers.set('authorization', auth);
      req.headers.set('accept', 'application/json, text/event-stream');
      if (origin != null) req.headers.set('origin', origin);
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
      final res = await req.close();
      final text = await utf8.decoder.bind(res).join();
      if (text.isEmpty) return (res.statusCode, null);
      try {
        return (res.statusCode, jsonDecode(text));
      } on FormatException {
        return (res.statusCode, text); // e.g. the "wrong key" message
      }
    } finally {
      c.close();
    }
  }

  Future<Map<String, dynamic>> rpc(String method, [Map<String, dynamic>? params]) async {
    final (code, body) = await post({'jsonrpc': '2.0', 'id': nextId++, 'method': method, if (params != null) 'params': params});
    expect(code, 200);
    return Map<String, dynamic>.from(body as Map);
  }

  Future<Map<String, dynamic>> call(String tool, Map<String, dynamic> args, {bool error = false}) async {
    final r = await rpc('tools/call', {'name': tool, 'arguments': args});
    final result = r['result'] as Map;
    expect(result['isError'], error, reason: '${result['content']}');
    if (error) return {'text': (result['content'] as List).first['text']};
    return Map<String, dynamic>.from(result['structuredContent'] as Map);
  }

  test('needs the key, refuses web pages, POST only', () async {
    expect((await post({}, auth: 'Bearer nope')).$1, 401);
    expect((await post({}, auth: '')).$1, 401);
    expect((await post({'jsonrpc': '2.0', 'id': 1, 'method': 'ping'}, origin: 'https://evil.example')).$1, 403);
    expect((await post({'jsonrpc': '2.0', 'id': 1, 'method': 'ping'}, origin: 'http://localhost:3000')).$1, 200);
    final c = HttpClient();
    final req = await c.getUrl(Uri.parse(server.url));
    req.headers.set('authorization', 'Bearer $key');
    expect((await req.close()).statusCode, 405);
    c.close();
  });

  test('handshake and tool list', () async {
    final init = await rpc('initialize', {
      'protocolVersion': '2025-06-18',
      'capabilities': {},
      'clientInfo': {'name': 'test', 'version': '1'},
    });
    expect(init['result']['protocolVersion'], '2025-06-18');
    expect(init['result']['serverInfo']['name'], 'clementine');
    // unknown version: we answer with ours
    final other = await rpc('initialize', {'protocolVersion': '1999-01-01'});
    expect(other['result']['protocolVersion'], McpTools.supportedVersions.first);

    final (code, body) = await post({'jsonrpc': '2.0', 'method': 'notifications/initialized'});
    expect(code, 202);
    expect(body, isNull);

    final tools = (await rpc('tools/list'))['result']['tools'] as List;
    expect(tools.map((t) => t['name']), containsAll(['list_recipes', 'update_recipe', 'list_pantry', 'plan_meal']));
    expect((await rpc('nope/never'))['error']['code'], -32601);
  });

  test('recipes: create, read, fix, delete', () async {
    final made = await call('create_recipe', {
      'name': 'Lentil soup',
      'nameAr': 'شوربة عدس',
      'servings': 4,
      'ingredients': [
        '1 cup red lentils',
        {'name': 'Onion', 'ar': 'بصل', 'qty': 1},
        {'name': 'Cumin', 'qty': 1, 'unit': 'teaspoon'},
      ],
      'steps': ['Rinse', 'Cook 25 minutes'],
    });
    final id = made['id'] as String;
    expect(store.recipe(id)!.nameAr, 'شوربة عدس');
    expect(store.recipe(id)!.ingredients[2].unit, 'tsp');
    expect(changes.last, contains('Lentil soup'));

    final list = await call('list_recipes', {'query': 'lentil'});
    expect(list['count'], 1);

    await call('update_recipe', {
      'id': id,
      'steps': ['Rinse the lentils', 'Fry the onion', 'Cook 25 minutes'],
      'minutes': 40,
    });
    final got = await call('get_recipe', {'id': id});
    expect(got['steps'], hasLength(3));
    expect(got['minutes'], 40);
    expect(got['ingredients'], hasLength(3)); // untouched

    // Undo from the app puts it back
    store.restore(lastSnap!);
    expect(store.recipe(id)!.steps, ['Rinse', 'Cook 25 minutes']);

    await call('delete_recipe', {'id': id});
    expect(store.recipes.items[id]!.deleted, isTrue); // get() hides removed ones
    final missing = await call('get_recipe', {'id': id}, error: true);
    expect(missing['text'], contains('No recipe'));
  });

  test('pantry, plan, shopping, dictionary', () async {
    final added = await call('add_to_pantry', {'text': '2 kg flour'});
    final id = added['id'] as String;
    await call('update_pantry_item', {'id': id, 'qty': 1.5, 'expires': '2027-01-31', 'essential': true, 'lowAt': 1});
    final p = store.pantry.get(id)!;
    expect([p.qty, p.expires, p.essential, p.lowAt], [1.5, '2027-01-31', true, 1]);
    await call('update_pantry_item', {'id': id, 'expires': 'soon'}, error: true);

    final r = Recipe(name: 'Bread', ingredients: [Ingredient(name: 'Flour', qty: 500, unit: 'g')]);
    store.saveRecipe(r);
    final meal = await call('plan_meal', {'date': '2027-01-02', 'slot': 'lunch', 'recipeId': r.id, 'servings': 0.5});
    expect(store.plan.get(meal['id'] as String)!.servings, 0.5);
    final plan = await call('get_meal_plan', {'from': '2027-01-01', 'days': 3});
    expect((plan['meals'] as List).single['meal'], 'Bread');
    await call('remove_meal', {'id': meal['id']});
    await call('plan_meal', {'date': '2027-01-02', 'slot': 'teatime', 'title': 'x'}, error: true);

    await call('add_to_shopping_list', {'text': '2 l milk'});
    final shop = await call('get_shopping_list', {});
    expect((shop['items'] as List).map((i) => i['name']), contains('Milk'));

    await call('teach_translation', {'en': 'Freekeh', 'ar': 'فريكة'});
    expect(store.splitName('فريكة').$1, 'Freekeh');

    await call('remove_pantry_item', {'id': id});
    expect(store.pantry.items[id]!.deleted, isTrue);
  });
}
