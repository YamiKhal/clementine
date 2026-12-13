import 'dart:io';

import 'package:clementine/globals.dart';
import 'package:clementine/i18n.dart';
import 'package:clementine/models.dart';
import 'package:clementine/services/recipe_pdf.dart';
import 'package:clementine/theme.dart';
import 'package:clementine/ui/cook_mode.dart';
import 'package:clementine/ui/recipe_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePaths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _FakePaths(this.dir);
  final String dir;
  @override
  Future<String?> getApplicationSupportPath() async => dir;
}

Widget _app(Widget child) => MaterialApp(
      theme: buildTheme(),
      scaffoldMessengerKey: messengerKey,
      home: child,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final tmp = await Directory.systemTemp.createTemp('clementine_recipe');
    PathProviderPlatform.instance = _FakePaths(tmp.path);
    SharedPreferences.setMockInitialValues({'onlineTranslate': false});
    await store.init();
  });

  test('ingredient linked by hand uses that pantry item', () {
    final basil = PantryItem(name: 'Basil', qty: 2, unit: 'bunch');
    store.savePantry(basil);
    final r = Recipe(name: 'Pesto', ingredients: [
      Ingredient(name: 'Fresh sweet basil leaves', qty: 1, unit: 'bunch', pantryId: basil.id, icon: '🌿'),
    ]);
    store.saveRecipe(r);
    final line = store.cookPreview(r, 1).single;
    expect(line.item?.id, basil.id);
    expect(line.ok, isTrue);
    expect(r.ingredients.single.emoji, '🌿');

    // JSON keeps the new fields
    final back = Recipe.fromJson(r.toJson()).ingredients.single;
    expect(back.pantryId, basil.id);
    expect(back.icon, '🌿');

    // planned for more than we have: the shopping list asks for Basil, not the long name
    final e = store.addPlan(DateTime.now(), 'dinner', recipeId: r.id)..servings = 6;
    store.saveRecipe(r);
    final shop = store.shoppingLines().where((l) => l.recipes.contains(r)).toList();
    expect(shop.map((l) => l.name), ['Basil']);
    store.removePlan(e);
  });

  test('half servings survive JSON; whole ones stay ints', () {
    final e = PlanEntry(date: '2026-12-13', servings: 0.5);
    expect(PlanEntry.fromJson(e.toJson()).servings, 0.5);
    e.servings = 3;
    expect(e.toJson()['servings'], isA<int>());
  });

  test('PDF of recipes builds (cover + one page each)', () async {
    final recipes = [
      Recipe(name: 'Lentil soup', nameAr: 'شوربة عدس', servings: 4, minutes: 40, tags: ['winter'], ingredients: [
        Ingredient(name: 'Red lentils', ar: 'عدس أحمر', qty: 1, unit: 'cup'),
        Ingredient(name: 'Onion', ar: 'بصل', qty: 1),
        Ingredient(name: 'Cumin', ar: 'كمون', qty: 1, unit: 'tsp'),
        Ingredient(name: 'Salt', ar: 'ملح'),
      ], steps: [
        'Rinse the lentils 🥣.',
        'Fry the onion until golden, about 8 minutes.',
        'Add lentils, cumin and 1.5 l water. Simmer 25 minutes, then blend.',
      ], notes: 'Lemon on the side.'),
      Recipe(name: 'Very long recipe', steps: [for (var i = 0; i < 60; i++) 'Step number $i with quite a lot of words so that it wraps onto a second line of text in the PDF.']),
    ];
    final bytes = await buildRecipesPdf(recipes);
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    final pages = RegExp(r'/Type\s*/Page[^s]').allMatches(String.fromCharCodes(bytes)).length;
    expect(pages, 3);
    final out = Platform.environment['CLEMENTINE_PDF_OUT'];
    if (out != null) await File(out).writeAsBytes(bytes);

    // with a photo, in Arabic
    final support = (await PathProviderPlatform.instance.getApplicationSupportPath())!;
    final photo = img.Image(width: 900, height: 600);
    img.fill(photo, color: img.ColorRgb8(230, 150, 80));
    await Directory('$support/images').create(recursive: true);
    await File('$support/images/soup.jpg').writeAsBytes(img.encodeJpg(photo));
    recipes.first.photos.add('images/soup.jpg');
    appLang.value = 'ar';
    addTearDown(() => appLang.value = 'en');
    final ar = await buildRecipesPdf([recipes.first]);
    expect(String.fromCharCodes(ar.take(4)), '%PDF');
    if (out != null) await File(out.replaceFirst('.pdf', '-ar.pdf')).writeAsBytes(ar);
 
  });

  test('PDF handles Arabic data in both languages (fractions first used to crash)', () async {
    final r = Recipe(name: 'Rice with vermicelli', nameAr: 'الرز بالشعيرية', tags: ['رز', 'أطباق جانبية'], ingredients: [
      Ingredient(name: 'Vermicelli', ar: 'شعيرية', qty: 0.25, unit: 'cup'),
      Ingredient(name: 'Rice', ar: 'رز', qty: 1.5, unit: 'cup'),
      Ingredient(name: 'Salt', ar: 'ملح', qty: 1 / 3, unit: 'tsp'),
    ], steps: [
      'نقلّب الشعيرية حتى يصبح لونها ذهبياً، ثم نضيف الرز (المصفّى).',
      'نترك الرز نحو 12 إلى 15 دقيقة.',
    ], notes: 'المصدر: Dana Can Cook، https://example.com');
    for (final lang in ['ar', 'en']) {
      appLang.value = lang;
      final bytes = await buildRecipesPdf([r]);
      expect(String.fromCharCodes(bytes.take(4)), '%PDF', reason: lang);
    }
    appLang.value = 'en';
  });

  testWidgets('editor: rows have a pen; the sheet edits amount and deletes', (tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final r = Recipe(name: 'Toast', ingredients: [
      Ingredient(name: 'Bread', qty: 2, unit: 'slice'),
      Ingredient(name: 'Butter', qty: 1, unit: 'tbsp'),
    ], steps: ['Toast the bread', 'Spread the butter']);
    store.saveRecipe(r);
    await tester.pumpWidget(_app(RecipeEditor(recipe: r)));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.close_rounded), findsNothing);
    expect(find.byIcon(Icons.edit_rounded), findsNWidgets(4));
    expect(find.byIcon(Icons.drag_indicator_rounded), findsNWidgets(4));

    // edit Bread: 2 → 3 slices
    await tester.tap(find.byIcon(Icons.edit_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('Ingredient'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, '2'), '3');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('3 slice'), findsOneWidget);

    // delete Butter (inside its sheet)
    await tester.tap(find.byIcon(Icons.edit_rounded).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Butter'), findsNothing);

    // edit a step
    await tester.tap(find.text('Spread the butter'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Spread the butter'), 'Spread the jam');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Spread the jam'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final saved = store.recipe(r.id)!;
    expect(saved.ingredients.map((i) => i.qty), [3]);
    expect(saved.steps, ['Toast the bread', 'Spread the jam']);
    await tester.pump(const Duration(seconds: 10)); // let save/sync timers run
  });

  testWidgets('cook mode: servings scale the ingredients', (tester) async {
    tester.view.physicalSize = const Size(700, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final r = Recipe(name: 'Rice', servings: 2, ingredients: [
      Ingredient(name: 'Rice', qty: 450, unit: 'g'),
      Ingredient(name: 'Water', qty: 1, unit: 'cup'),
    ], steps: ['Cook 20 minutes']);
    await tester.pumpWidget(_app(CookMode(recipe: r)));
    await tester.pump();
    expect(find.text('450 g'), findsOneWidget);
    expect(find.text('🍽 2 servings'), findsOneWidget);

    await tester.tap(find.byTooltip('Fewer')); // 2 → 1½
    await tester.pump();
    await tester.tap(find.byTooltip('Fewer')); // → 1
    await tester.pump();
    expect(find.text('🍽 1 serving'), findsOneWidget);
    expect(find.text('225 g'), findsOneWidget);
    expect(find.text('½ cup'), findsOneWidget);

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip('More')); // 1½, 2, 3
      await tester.pump();
    }
    expect(find.text('675 g'), findsOneWidget);
    expect(find.text('1½ cups'), findsNothing); // cups use the short label
    await tester.pumpWidget(const SizedBox()); // stop the timer
  });
}
