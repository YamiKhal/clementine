import 'dart:io';

import 'package:clementine/globals.dart';
import 'package:clementine/core/units.dart';
import 'package:clementine/models.dart';
import 'package:clementine/ui/adjust_sheet.dart';
import 'package:clementine/ui/pantry.dart';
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
  setUpAll(() async {
    final tmp = await Directory.systemTemp.createTemp('clementine_prod');
    PathProviderPlatform.instance = _FakePaths(tmp.path);
    SharedPreferences.setMockInitialValues({'onlineTranslate': false});
    await store.init();
  });

  test('two ketchup bottles: first scan asks once, later scans add the pack size', () {
    // first scans (the form) — big and small bottle, both named Ketchup
    final k = store.addScanned(code: '4000000000001', name: 'Ketchup', original: 'Heinz Ketchup 400 g', qty: 400, unit: 'g');
    store.addScanned(code: '4000000000002', name: 'Ketchup', original: 'Kania Ketchup 200 g', qty: 200, unit: 'g');
    expect(store.pantry.live.where((p) => p.name == 'Ketchup').length, 1);
    expect([k.qty, k.unit], [600, 'g']);
    expect(k.products.map((p) => [p.name, p.qty]).toList(), [
      ['Heinz Ketchup 400 g', 400],
      ['Kania Ketchup 200 g', 200],
    ]);
    // later scans: no form, just + pack size
    final again = store.scanKnown('4000000000002')!;
    expect([again.added, k.qty], [200, 800]);
    store.scanKnown('4000000000001');
    expect(k.qty, 1200);
    // unknown barcode -> null (shows the form)
    expect(store.scanKnown('5999999999999'), isNull);
  });

  test('UPC-A (12 digits) and its EAN-13 form are the same barcode', () {
    final it = store.addScanned(code: '012345678905', name: 'Peanut butter', qty: 1, unit: 'jar');
    expect(identical(store.findByBarcode('0012345678905'), it), isTrue);
    expect(store.scanKnown('0012345678905')!.added, 1);
    expect(it.qty, 2);
  });

  test('renaming into an existing item merges amounts and products', () {
    final butter = store.addScanned(code: '1111111111111', name: 'Butter', original: 'Kerrygold', qty: 250, unit: 'g');
    final other = store.addScanned(code: '2222222222222', name: 'Irish butter', original: 'Lurpak', qty: 0.25, unit: 'kg');
    store.mergeInto(other, butter);
    expect(store.pantry.get(other.id), isNull);
    expect(butter.qty, 500);
    expect(butter.barcodes, containsAll(['1111111111111', '2222222222222']));
  });

  test('old items with plain barcodes still load', () {
    final p = PantryItem.fromJson({'id': 'old', 'name': 'Milk', 'qty': 1, 'barcodes': ['4000000000999']});
    expect(p.barcodes, ['4000000000999']);
    expect(PantryItem.fromJson(p.toJson()).barcodes, ['4000000000999']);
  });

  testWidgets('undo toast disappears by itself', (tester) async {
    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: messengerKey,
      home: const Scaffold(body: SizedBox()),
    ));
    toast('Added flour', undo: store.snapshot());
    await tester.pump();
    expect(find.text('Added flour'), findsOneWidget);
    await tester.pumpAndSettle(); // show animation done -> 4 s timer starts
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Added flour'), findsNothing);
  });

  test('packs show as friendly fractions', () {
    expect(pretty(0.5, 'pack'), '½ pack');
    expect(pretty(1.25, ''), '1¼');
    expect(pretty(0.75, 'bottle'), '¾ bottle');
    expect(pretty(0.5, 'kg'), '0.5 kg'); // metric stays decimal
  });

  testWidgets('adjust window: ½ halves what you had', (tester) async {
    final chilies = PantryItem(name: 'Green chilies', qty: 1, unit: 'pack');
    store.savePantry(chilies);
    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: messengerKey,
      home: Builder(
        builder: (ctx) => Scaffold(
          body: TextButton(onPressed: () => showAdjust(ctx, chilies), child: const Text('open')),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('½'));
    await tester.pump();
    expect(chilies.qty, 0.5);
    await tester.tap(find.text('¼'));
    await tester.pump();
    expect(chilies.qty, 0.25);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.textContaining('¼ pack'), findsWidgets); // undo toast
    await tester.pump(const Duration(seconds: 6)); // let the store's sync/save timers run
  });

  test('removing keeps metadata; scanning or re-adding brings the item back', () {
    final mayo = store.addScanned(code: '4006040000000', name: 'Mayonnaise', original: 'Thomy Mayo 250 ml', qty: 250, unit: 'ml');
    mayo.photo = 'images/mayo.jpg';
    store.removePantry(mayo);
    expect(store.findPantry('mayonnaise'), isNull);

    // purge (sync clean-up) must not drop it
    store.pantry.items[mayo.id]!.updatedAt = 0;
    store.pantry.purge();
    expect(store.pantry.items.containsKey(mayo.id), isTrue);

    // scanning its barcode revives it with history
    final back = store.scanKnown('4006040000000')!;
    expect(identical(back.item, mayo), isTrue);
    expect([mayo.deleted, mayo.qty, mayo.unit, mayo.photo], [false, 250, 'ml', 'images/mayo.jpg']);

    // removed again, then typed by name: same item comes back
    store.removePantry(mayo);
    final typed = store.addPantryText('mayonnaise')!;
    expect(identical(typed, mayo), isTrue);
    expect(mayo.products.single.name, 'Thomy Mayo 250 ml');
  });

  test('items without metadata are still cleaned up normally', () {
    final tmp = PantryItem(name: 'Paper cups', qty: 1);
    store.savePantry(tmp);
    store.removePantry(tmp);
    store.pantry.items[tmp.id]!.updatedAt = 0;
    store.pantry.purge();
    expect(store.pantry.items.containsKey(tmp.id), isFalse);
  });

  testWidgets('items that ran out move to a foldable "Out" group', (tester) async {
    store.savePantry(PantryItem(name: 'Sumac', qty: 0, category: 'Spices'));
    store.savePantry(PantryItem(name: 'Cumin', qty: 50, unit: 'g', category: 'Spices'));
    await tester.pumpWidget(MaterialApp(scaffoldMessengerKey: messengerKey, home: const Scaffold(body: PantryScreen())));
    await tester.pumpAndSettle();
    final list = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(find.textContaining('Out ('), 200, scrollable: list);
    await tester.scrollUntilVisible(find.text('Sumac'), 200, scrollable: list);
    // Sumac (out) sits below the Out header
    expect(tester.getTopLeft(find.text('Sumac')).dy,
        greaterThan(tester.getTopLeft(find.textContaining('Out (')).dy));
    await tester.scrollUntilVisible(find.textContaining('Out ('), -200, scrollable: list);
    await tester.tap(find.textContaining('Out ('));
    await tester.pumpAndSettle();
    expect(find.text('Sumac'), findsNothing); // folded away
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });
}
