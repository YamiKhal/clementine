import 'dart:io';

import 'package:clementine/globals.dart';
import 'package:clementine/models.dart';
import 'package:clementine/services/receipt.dart';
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

  test('two brands named "Ketchup" share one pantry item', () {
    final a = store.addScanned(code: '4000000000001', name: 'Ketchup', original: 'Heinz Tomato Ketchup 500ml');
    final b = store.addScanned(code: '4000000000002', name: 'Ketchup', original: 'Kania Ketchup 750ml');
    expect(identical(a, b), isTrue);
    expect(a.barcodes, ['4000000000001', '4000000000002']);
    expect(a.products.map((p) => p.name), ['Heinz Tomato Ketchup 500ml', 'Kania Ketchup 750ml']);
    // known barcode: straight into the same item
    final before = a.qty;
    store.addScanned(code: '4000000000002', name: 'whatever');
    expect(store.findByBarcode('4000000000002')!.qty, greaterThan(before));
    expect(store.pantry.live.where((p) => p.name == 'Ketchup').length, 1);
  });

  test('renaming into an existing item merges amounts and products', () {
    final butter = store.addScanned(code: '111', name: 'Butter', original: 'Kerrygold', qty: 250, unit: 'g');
    final other = store.addScanned(code: '222', name: 'Irish butter', original: 'Lurpak', qty: 0.25, unit: 'kg');
    store.mergeInto(other, butter);
    expect(store.pantry.get(other.id), isNull);
    expect(butter.qty, 500);
    expect(butter.barcodes, containsAll(['111', '222']));
  });

  test('old items with plain barcodes still load', () {
    final p = PantryItem.fromJson({'id': 'old', 'name': 'Milk', 'qty': 1, 'barcodes': ['999']});
    expect(p.barcodes, ['999']);
    expect(PantryItem.fromJson(p.toJson()).barcodes, ['999']);
  });

  test('receipt rows: price lines, quantities, totals skipped', () {
    final rows = ReceiptParser.rows([
      OcrLine('TOMATEN KETCHUP 500ML', const Rect.fromLTRB(10, 100, 300, 120)),
      OcrLine('1,99 A', const Rect.fromLTRB(400, 102, 460, 121)),
      OcrLine('BIO VOLLMILCH 3,8%', const Rect.fromLTRB(10, 130, 300, 150)),
      OcrLine('1,29 A', const Rect.fromLTRB(400, 131, 460, 150)),
      OcrLine('2 x 1,29', const Rect.fromLTRB(30, 160, 200, 180)),
      OcrLine('SUMME EUR', const Rect.fromLTRB(10, 200, 200, 220)),
      OcrLine('4,57', const Rect.fromLTRB(400, 201, 460, 220)),
    ]);
    expect(rows.first, 'TOMATEN KETCHUP 500ML  1,99 A');
    final items = ReceiptParser.parse(rows);
    expect(items.map((i) => [i.name, i.count]).toList(), [
      ['TOMATEN KETCHUP 500ML', 1],
      ['BIO VOLLMILCH 3,8%', 2],
    ]);
    expect(ReceiptParser.cleanName('TOMATEN KETCHUP 500ML'), 'Tomaten ketchup');
  });

  test('receipt names are learned and matched next time', () {
    final ketchup = store.findPantry('ketchup')!;
    // contains the item's own name -> matched even before learning
    expect(identical(store.matchProduct('TOMATEN KETCHUP 500ML'), ketchup), isTrue);
    // a receipt abbreviation is unknown until assigned once
    expect(store.matchProduct('HNZ TOM.SAUCE 500ML'), isNull);
    final q = ketchup.qty;
    store.addFromReceipt(receiptName: 'HNZ TOM.SAUCE 500ML', item: ketchup);
    expect(ketchup.qty, greaterThan(q));
    expect(identical(store.matchProduct('HNZ TOM.SAUCE 500 ML'), ketchup), isTrue);
    // product metadata remembers the receipt name
    expect(ketchup.products.any((p) => p.name == 'HNZ TOM.SAUCE 500ML'), isTrue);
    // a name containing an item's own name matches too
    store.savePantry(PantryItem(name: 'Rice', qty: 0, unit: 'kg'));
    expect(store.matchProduct('BASMATI RICE 1KG')?.name, 'Rice');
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
}
