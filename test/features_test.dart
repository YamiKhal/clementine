import 'dart:io';

import 'package:clementine/globals.dart';
import 'package:clementine/i18n.dart';
import 'package:clementine/theme.dart';
import 'package:clementine/ui/shop_line_sheet.dart';
import 'package:clementine/ui/shopping.dart';
import 'package:clementine/ui/shopping_mode.dart';
import 'package:clementine/ui/week_planner.dart';
import 'package:flutter/material.dart';
import 'package:clementine/models.dart';
import 'package:clementine/services/recipe_import.dart';
import 'package:clementine/ui/cook_mode.dart';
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
    final tmp = await Directory.systemTemp.createTemp('clementine_feat');
    PathProviderPlatform.instance = _FakePaths(tmp.path);
    SharedPreferences.setMockInitialValues({'onlineTranslate': false, 'mealSlots': ['lunch']});
    await store.init();
  });

  test('only essentials restock — listed without a forced amount', () {
    store.savePantry(PantryItem(name: 'Rice', qty: 0, unit: 'kg', essential: true, lowAt: 1, target: 5));
    store.savePantry(PantryItem(name: 'Chips', qty: 0));
    final lines = store.shoppingLines();
    final rice = lines.firstWhere((l) => l.name == 'Rice');
    expect(rice.qty, isNull, reason: 'you decide how much to buy');
    expect(rice.unit, 'kg');
    expect(lines.any((l) => l.name == 'Chips'), isFalse);
    store.receive(rice, qty: 2, unit: 'kg');
    expect(store.findPantry('rice')!.qty, 2);
    expect(store.shoppingLines().any((l) => l.name == 'Rice'), isFalse);
  });

  test('Arabic bread: counted in pieces, bought in packs', () {
    final bread = PantryItem(name: 'Pita bread', qty: 1, unit: 'pcs', essential: true, lowAt: 2);
    store.savePantry(bread);
    var line = store.shoppingLines().firstWhere((l) => l.name == 'Pita bread');
    // on the list: 3 packs, 1 pack = 5 pcs (list-only; pantry untouched)
    expect(store.needsPackSize(bread, 'pack'), isTrue);
    store.setPackSize(bread, 'pack', 5);
    store.planPurchase(line, 3, 'pack');
    expect(bread.qty, 1);
    line = store.shoppingLines().firstWhere((l) => l.name == 'Pita bread');
    expect([line.qty, line.unit], [3, 'pack'], reason: 'the list remembers the choice');
    // bought: 3 packs -> +15 pcs
    store.receive(line);
    expect([bread.qty, bread.unit], [16, 'pcs']);
    expect(store.shoppingLines().any((l) => l.name == 'Pita bread'), isFalse);
    // next time it runs low, the list suggests packs
    store.setQty(bread, 1);
    expect(store.shoppingLines().firstWhere((l) => l.name == 'Pita bread').unit, 'pack');
    expect(store.toItemUnits(bread, 2, 'pack'), 10);
  });

  test('items saved with an old lowAt count as essential', () {
    final p = PantryItem.fromJson({'id': 'x', 'name': 'Salt', 'qty': 0, 'lowAt': 1});
    expect(p.essential, isTrue);
  });

  test('leftovers and table portions', () {
    final r = Recipe(name: 'Maqluba', servings: 4);
    store.saveRecipe(r);
    final left = store.addLeftovers(r, 2);
    expect([left.qty, left.unit, left.category], [2, 'serving', 'Fridge']);
    expect(store.tableItems().first.id, left.id);
    store.useTable(left);
    store.useTable(left);
    expect(store.pantry.get(left.id), isNull, reason: 'eaten leftovers disappear');

    final yogurt = PantryItem(name: 'Yogurt', qty: 1000, unit: 'g', everyday: true, portion: 150);
    store.savePantry(yogurt);
    store.useTable(yogurt);
    expect(store.findPantry('yogurt')!.qty, 850);
  });

  test('plan my week only fills the meals the family plans', () {
    store.saveRecipe(Recipe(name: 'Mujaddara', ingredients: [Ingredient(name: 'Lentils', qty: 1, unit: 'cup')]));
    store.saveRecipe(Recipe(name: 'Shakshuka', ingredients: [Ingredient(name: 'Eggs', qty: 4)]));
    final picks = store.suggestWeek(days: 3);
    expect(picks, isNotEmpty);
    expect(picks.every((p) => p.slot == 'lunch'), isTrue);
    // no recipe twice while alternatives exist
    final first3 = picks.take(3).map((p) => p.recipe.id).toList();
    expect(first3.toSet().length, first3.length);
  });

  test('timers found in step text', () {
    expect(findDurations('Bake for 20 minutes'), [20]);
    expect(findDurations('Simmer 10-15 min, then rest 1 hour'), [15, 60]);
    expect(findDurations('اطبخ ٢٠ دقيقة'), [20]);
    expect(findDurations('خليها نص ساعة'), [30]);
    expect(findDurations('Mix well'), isEmpty);
  });

  test('recipe from a page with schema.org JSON-LD', () async {
    const html = '''
<html><head><script type="application/ld+json">
{"@context":"https://schema.org","@graph":[{"@type":"WebPage"},{"@type":"Recipe",
 "name":"Easy Pancakes","recipeYield":"4 servings","totalTime":"PT25M",
 "recipeIngredient":["200 g flour","2 eggs","300 ml milk","1 tbsp sugar"],
 "recipeInstructions":[{"@type":"HowToStep","text":"Mix everything."},{"@type":"HowToStep","text":"Fry for 2 minutes each side."}]}]}
</script></head><body></body></html>''';
    final r = (await RecipeImport.fromHtml(html, 'https://example.com/pancakes'))!;
    expect(r.name, 'Easy Pancakes');
    expect(r.servings, 4);
    expect(r.minutes, 25);
    expect(r.ingredients.map((i) => [i.name, i.qty, i.unit]).toList(), [
      ['Flour', 200, 'g'],
      ['Eggs', 2, ''],
      ['Milk', 300, 'ml'],
      ['Sugar', 1, 'tbsp'],
    ]);
    expect(r.steps, ['Mix everything.', 'Fry for 2 minutes each side.']);
    expect(RecipeImport.findUrl('Look! https://example.com/x?y=1 yum'), 'https://example.com/x?y=1');
  });

  for (final lang in ['en', 'ar']) {
    testWidgets('new screens render ($lang)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      appLang.value = lang;
      Widget app(Widget home) => MaterialApp(
            theme: buildTheme(),
            locale: Locale(lang),
            navigatorKey: navKey,
            scaffoldMessengerKey: messengerKey,
            home: home,
          );

      store.addShop('2 kg rice');
      await tester.pumpWidget(app(const ShoppingMode()));
      await tester.pump();
      await tester.tap(find.text(lang == 'en' ? 'Rice' : 'أرز').first);
      await tester.pump();

      final r = Recipe(name: 'Tea', steps: ['Boil water for 5 minutes', 'Steep 3 min']);
      await tester.pumpWidget(app(CookMode(recipe: r)));
      await tester.pump();
      await tester.tap(find.byType(FilledButton).last); // start cooking
      await tester.pumpAndSettle();
      expect(find.byType(ActionChip), findsWidgets); // timer chip

      await tester.pumpWidget(app(Builder(
        builder: (ctx) => Scaffold(
          body: Center(child: TextButton(onPressed: () => showWeekPlanner(ctx), child: const Text('go'))),
        ),
      )));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.byType(FilledButton), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
      appLang.value = 'en';
    });
  }

  testWidgets('shopping entry window: packs convert to pieces; circle only ticks', (tester) async {
    appLang.value = 'en';
    final cheese = PantryItem(name: 'Cheese slices', qty: 0, unit: 'pcs', essential: true, lowAt: 2);
    store.savePantry(cheese);
    store.setPackSize(cheese, 'pack', 10);
    final line = store.shoppingLines().firstWhere((l) => l.name == 'Cheese slices');
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      scaffoldMessengerKey: messengerKey,
      home: Builder(builder: (ctx) => Scaffold(body: TextButton(onPressed: () => showShopLine(ctx, line), child: const Text('open')))),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('pack'), findsOneWidget); // list unit defaults to how it's bought
    await tester.enterText(find.byType(TextField).first, '2');
    await tester.pump();
    expect(find.textContaining('+20 pcs'), findsOneWidget);
    await tester.tap(find.text('Add to pantry'));
    await tester.pumpAndSettle();
    expect(cheese.qty, 20);

    // the list's circle: in the cart, pantry untouched
    store.setQty(cheese, 0);
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), scaffoldMessengerKey: messengerKey, home: const Scaffold(body: ShoppingScreen())));
    await tester.pumpAndSettle();
    final row = find.ancestor(of: find.text('Cheese slices'), matching: find.byType(Row)).first;
    await tester.tap(find.descendant(of: row, matching: find.byType(GestureDetector)).first);
    await tester.pump();
    expect(cheese.qty, 0);
    expect(find.byIcon(Icons.check_rounded), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });
}
