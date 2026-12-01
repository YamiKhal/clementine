import 'dart:io';

import 'package:clementine/app.dart';
import 'package:clementine/globals.dart';
import 'package:clementine/i18n.dart';
import 'package:clementine/models.dart';
import 'package:flutter/material.dart';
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
  late Directory tmp;

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('clementine_test');
    PathProviderPlatform.instance = _FakePaths(tmp.path);
    SharedPreferences.setMockInitialValues({
      'token': 'x',
      'owner': 'family',
      'repo': 'clementine-data',
      'name': 'Mom',
    });
    await store.init();

    // Mixed-language data, typed the way the family would.
    store.addPantryText('2 kg flour');
    store.addPantryText('٣ بيضات');
    store.addPantryText('لتر حليب');
    store.addPantryText('500 g quinoa');
    final r = Recipe(name: 'Pancakes', servings: 2, minutes: 20, ingredients: [
      Ingredient(name: 'Flour', qty: 200, unit: 'g'),
      Ingredient(name: 'Eggs', qty: 2),
      Ingredient(name: 'Milk', qty: 300, unit: 'ml'),
      Ingredient(name: 'Sugar', qty: 2, unit: 'tbsp'),
    ], steps: [
      'Mix everything',
      'Fry in a pan'
    ]);
    store.saveRecipe(r);
    store.addPlan(DateTime.now(), 'breakfast', recipeId: r.id);
    store.addPlan(addDays(DateTime.now(), 1), 'dinner', title: 'بواقي');
    store.addShop('٢ كيس رز');
  });

  tearDownAll(() async {
    try {
      await tmp.delete(recursive: true);
    } catch (_) {}
  });

  test('Arabic input is stored in English and shown in both languages', () {
    final eggs = store.findPantry('eggs')!;
    expect(eggs.name, 'Eggs');
    expect(eggs.qty, 3);
    appLang.value = 'en';
    expect(eggs.label, 'Eggs');
    appLang.value = 'ar';
    expect(eggs.label, 'بيضات');
    final flour = store.findPantry('طحين')!;
    expect(flour.label, 'طحين');
    expect(store.findPantry('milk')!.unit, 'l');
    final rice = store.shopping.live.first;
    expect([rice.name, rice.qty, rice.unit], ['Rice', 2, 'pack']);
    appLang.value = 'en';
  });

  test('automatic shopping list from the plan', () {
    final lines = store.shoppingLines();
    final names = lines.map((l) => l.name).toList();
    expect(names, contains('Sugar')); // needed for pancakes, not in pantry
    expect(names, isNot(contains('Flour'))); // enough flour at home
    expect(names, contains('Rice')); // manual extra
  });

  testWidgets('recipes: mass select, select all, favorite, undo', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    appLang.value = 'en';
    store.saveRecipe(Recipe(name: 'Fattoush'));
    await tester.pumpWidget(const ClementineApp());
    await tester.pump();
    tabIndex.value = 2;
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byTooltip('Select & edit many'));
    await tester.pump();
    expect(find.text('0 selected'), findsOneWidget);
    await tester.tap(find.byTooltip('Select all'));
    await tester.pump();
    final n = store.recipes.live.length;
    expect(find.text('$n selected'), findsOneWidget);

    await tester.tap(find.text('Favorite'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(store.recipes.live.every((r) => r.fav), isTrue);
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(store.recipes.live.any((r) => r.fav), isFalse);

    await tester.tap(find.byTooltip('Invert selection'));
    await tester.pump();
    expect(find.text('0 selected'), findsOneWidget);
    await tester.tap(find.byTooltip('Done'));
    await tester.pump();
    expect(find.byTooltip('Select & edit many'), findsOneWidget);

    tabIndex.value = 0;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  for (final lang in ['en', 'ar']) {
    testWidgets('all tabs render ($lang)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      appLang.value = lang;
      await tester.pumpWidget(const ClementineApp());
      await tester.pump();
      for (var i = 0; i < 5; i++) {
        tabIndex.value = i;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.text(lang == 'ar' ? 'المؤونة' : 'Pantry'), findsWidgets);
      tabIndex.value = 0;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }
}
