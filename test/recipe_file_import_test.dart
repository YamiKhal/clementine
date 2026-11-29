import 'dart:io';

import 'package:clementine/globals.dart';
import 'package:clementine/services/ai_prompt.dart';
import 'package:clementine/services/recipe_file_import.dart';
import 'package:clementine/ui/cook_mode.dart';
import 'package:clementine/ui/import_recipe.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  setUpAll(() async {
    final tmp = await Directory.systemTemp.createTemp('clementine_rfi');
    PathProviderPlatform.instance = _FakePaths(tmp.path);
    SharedPreferences.setMockInitialValues({'onlineTranslate': false});
    await store.init();
  });

  Future<List> parse(String s) => RecipeFileImport.parse(s, downloadImages: false);

  test('our own JSON format (what the ChatGPT prompt asks for)', () async {
    final r = await parse('''[
      {"name": "Lentil soup", "servings": 4, "minutes": 40,
       "ingredients": ["1 cup red lentils", "1 onion", "1 tsp cumin", "salt"],
       "steps": ["Fry the onion", "Add lentils and water, cook 20 minutes"],
       "tags": ["soup", "winter"]}
    ]''');
    expect(r.length, 1);
    final s = r.first;
    expect([s.name, s.servings, s.minutes, s.tags], ['Lentil soup', 4, 40, ['soup', 'winter']]);
    expect(s.ingredients.map((i) => [i.name, i.qty, i.unit]).toList(), [
      ['Red lentils', 1, 'cup'],
      ['Onion', 1, ''],
      ['Cumin', 1, 'tsp'],
      ['Salt', null, ''],
    ]);
    expect(s.steps.length, 2);
  });

  test('ChatGPT answer with text around a ```json block, loose keys', () async {
    final r = await parse('''Sure! Here are two recipes:
```json
{"recipes": [
  {"title": "Shakshuka", "serves": "2-3 people", "total_time": "25 min",
   "ingredients": [{"item": "eggs", "quantity": 4}, {"item": "tomatoes", "quantity": "3", "unit": "pcs"},
                   {"ingredient": "olive oil", "amount": "2 tablespoons"}],
   "instructions": "1. Heat the oil. 2. Add tomatoes and simmer 10 minutes. 3. Crack in the eggs."},
  {"recipe_name": "Mujaddara", "yield": 4, "time": "1 hour 10 minutes",
   "ingredients": "1 cup lentils\n1 cup rice\n3 onions",
   "directions": ["Cook lentils", "Add rice", "Fry onions"]}
]}
```
Enjoy!''');
    expect(r.map((x) => x.name).toList(), ['Shakshuka', 'Mujaddara']);
    final sh = r.first;
    expect([sh.servings, sh.minutes], [2, 25]);
    expect(sh.ingredients.map((i) => [i.name, i.qty, i.unit]).toList(), [
      ['Eggs', 4, ''],
      ['Tomatoes', 3, 'pcs'],
      ['Olive oil', 2, 'tbsp'],
    ]);
    expect(sh.steps, ['Heat the oil.', 'Add tomatoes and simmer 10 minutes.', 'Crack in the eggs.']);
    expect([r[1].minutes, r[1].ingredients.length, r[1].steps.length], [70, 3, 3]);
  });

  test('schema.org Recipe JSON (saved from a website)', () async {
    final r = await parse('''{"@context": "https://schema.org", "@type": "Recipe", "name": "Hummus",
      "recipeYield": "6", "totalTime": "PT15M",
      "recipeIngredient": ["400 g chickpeas", "3 tbsp tahini"],
      "recipeInstructions": [{"@type": "HowToStep", "text": "Blend everything."}]}''');
    expect([r.single.name, r.single.servings, r.single.minutes, r.single.ingredients.length], ['Hummus', 6, 15, 2]);
  });

  test('CSV: one recipe per row, quoted multi-line cells, ; separator', () async {
    const csv = 'name;servings;minutes;ingredients;steps;tags\n'
        'Pancakes;2;20;"200 g flour\n2 eggs\n300 ml milk";"Mix\nFry";breakfast\n'
        '"Tea; mint";1;5;"1 tsp black tea | 3 mint leaves";"Boil water";drinks\n';
    final r = await parse(csv);
    expect(r.map((x) => x.name).toList(), ['Pancakes', 'Tea; mint']);
    expect(r.first.ingredients.map((i) => [i.name, i.qty, i.unit]).toList(), [
      ['Flour', 200, 'g'],
      ['Eggs', 2, ''],
      ['Milk', 300, 'ml'],
    ]);
    expect([r.first.servings, r.first.minutes, r.first.steps, r.first.tags], [2, 20, ['Mix', 'Fry'], ['breakfast']]);
    expect(r[1].ingredients.length, 2);
  });

  test('CSV: one ingredient per row (spreadsheet style)', () async {
    const csv = 'Recipe,Ingredient,Quantity,Unit,Step\n'
        'Omelette,eggs,3,,Beat the eggs\n'
        'Omelette,butter,10,g,Fry in butter\n'
        'Omelette,salt,,,\n';
    final r = await parse(csv);
    expect(r.single.name, 'Omelette');
    expect(r.single.ingredients.map((i) => [i.name, i.qty, i.unit]).toList(), [
      ['Eggs', 3, ''],
      ['Butter', 10, 'g'],
      ['Salt', null, ''],
    ]);
    expect(r.single.steps, ['Beat the eggs', 'Fry in butter']);
  });

  test('nothing recipe-like -> empty', () async {
    expect(await parse('hello there'), isEmpty);
    expect(await parse('{"foo": 1}'), isEmpty);
  });

  test('sloppy AI JSON: trailing commas, smart quotes, raw line breaks', () async {
    // raw line break inside a string (the \n below is a real newline character)
    final r = await parse('[{“name”: “Tea”, "ingredients": ["1 tsp tea",], "steps": ["Boil\nwater",],},]');
    expect(r.single.name, 'Tea');
    expect(r.single.ingredients.single.qty, 1);
    expect(r.single.steps, ['Boil', 'water']);
  });

  testWidgets('paste two recipes into the add window -> review list -> added', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') return <String, dynamic>{'text': ''};
      return null;
    });
    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: messengerKey,
      home: Builder(builder: (ctx) => Scaffold(body: TextButton(onPressed: () => importRecipe(ctx), child: const Text('open')))),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a file (JSON / CSV)'), findsOneWidget);
    await tester.enterText(find.byType(TextField),
        '[{"name": "Falafel wrap", "ingredients": ["2 pita bread"], "steps": ["Wrap it"]},'
        ' {"name": "Mint tea", "ingredients": ["1 tsp tea"], "steps": ["Brew"]}]');
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
    expect(find.text('2 recipes found'), findsOneWidget);
    await tester.tap(find.text('Add 2 recipes'));
    await tester.pumpAndSettle();
    expect(store.recipes.live.map((r) => r.name), containsAll(['Falafel wrap', 'Mint tea']));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  // The example inside each prompt is exactly what an AI will copy, so it
  // must import cleanly (as an AI would answer: one ```json block).
  String exampleAnswer(String prompt) {
    final start = prompt.indexOf('[\n  {');
    final end = prompt.indexOf('\n]\n', start) + 2;
    return '```json\n${prompt.substring(start, end)}\n```';
  }

  test('English AI prompt example imports cleanly', () async {
    final p = aiPrompt(arabic: false);
    expect(p, contains('```json'));
    expect(p, isNot(contains('ChatGPT')));
    final r = (await parse(exampleAnswer(p))).single;
    expect([r.name, r.servings, r.minutes], ['Lamb stew', 4, 90]);
    expect(r.ingredients.map((i) => [i.name, i.qty, i.unit]).toList(), [
      ['Lamb', 800, 'g'],
      ['Onion', 2, ''],
      ['Garlic', 3, 'clove'],
      ['Tomatoes', 400, 'g'],
      ['Olive oil', 2, 'tbsp'],
      ['Cumin', 1, 'tsp'],
      ['Salt', null, ''],
    ]);
    expect(r.steps.length, 5);
    expect(findDurations(r.steps.last), [60]);
  });

  test('Arabic AI prompt example imports into the same pantry names', () async {
    final p = aiPrompt(arabic: true);
    expect(p, contains('طلبي'));
    final r = (await parse(exampleAnswer(p))).single;
    expect([r.servings, r.minutes], [4, 90]);
    // Arabic text, but matched to the canonical (English) pantry names
    expect(r.ingredients.map((i) => [i.name, i.qty, i.unit]).toList(), [
      ['Lamb', 800, 'g'],
      ['Onions', 2, ''],
      ['Garlic', 3, 'clove'],
      ['Tomatoes', 400, 'g'],
      ['Olive oil', 2, 'tbsp'],
      ['Cumin', 1, 'tsp'],
      ['Salt', null, ''],
    ]);
    expect(r.ingredients.first.ar, 'لحم غنم');
    expect(findDurations(r.steps[2]), [10]);
    expect(findDurations(r.steps.last), [60]);
  });
}
