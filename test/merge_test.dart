import 'dart:convert';

import 'package:clementine/data/store.dart';
import 'package:clementine/models.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> remoteFile(List<PantryItem> items) =>
    utf8.encode(jsonEncode({'version': 1, 'items': [for (final i in items) i.toJson()]}));

Collection<PantryItem> synced(List<PantryItem> items) {
  final c = Collection<PantryItem>('pantry', PantryItem.fromJson);
  c.mergeRemote(remoteFile(items));
  return c;
}

void main() {
  PantryItem flour() => PantryItem(id: 'flour', name: 'Flour', qty: 1000, unit: 'g', updatedAt: 1);

  test('both sides changed qty offline -> deltas add up (like git, but smarter)', () {
    final c = synced([flour()]);
    expect(c.dirty, isFalse);

    // Mom cooks offline: -200 g
    c.items['flour']!
      ..qty = 800
      ..updatedAt = 10;
    c.put(c.items['flour']!);

    // Dad bought 1 kg on his phone and synced first: +1000 g
    final remote = flour()
      ..qty = 2000
      ..updatedAt = 20;
    c.mergeRemote(remoteFile([remote]));

    expect(c.items['flour']!.qty, 1800);
    expect(c.dirty, isTrue, reason: 'merged result must be pushed');
  });

  test('different fields changed on each side are both kept', () {
    final c = synced([flour()]);
    c.items['flour']!
      ..lowAt = 300
      ..updatedAt = 10;
    c.put(c.items['flour']!);
    final remote = flour()
      ..category = 'Pantry'
      ..expires = '2030-01-01'
      ..updatedAt = 20;
    c.mergeRemote(remoteFile([remote]));
    final f = c.items['flour']!;
    expect(f.lowAt, 300);
    expect(f.expires, '2030-01-01');
  });

  test('remote-only change is taken, local-only change is kept for pushing', () {
    final rice = PantryItem(id: 'rice', name: 'Rice', qty: 1, unit: 'kg', updatedAt: 1);
    final c = synced([flour(), rice]);
    c.items['rice']!
      ..qty = 2
      ..updatedAt = 5;
    c.put(c.items['rice']!);
    final remoteFlour = flour()
      ..qty = 500
      ..updatedAt = 9;
    c.mergeRemote(remoteFile([remoteFlour, rice]));
    expect(c.items['flour']!.qty, 500);
    expect(c.items['rice']!.qty, 2);
    expect(c.dirty, isTrue);
  });

  test('items created on both sides are unioned; remote delete applies', () {
    final c = synced([flour()]);
    final sugar = PantryItem(id: 'sugar', name: 'Sugar', qty: 1, unit: 'kg');
    c.put(sugar);
    final salt = PantryItem(id: 'salt', name: 'Salt', qty: 1);
    final deletedFlour = flour()
      ..deleted = true
      ..updatedAt = 50;
    c.mergeRemote(remoteFile([deletedFlour, salt]));
    expect(c.get('flour'), isNull);
    expect(c.get('sugar'), isNotNull);
    expect(c.get('salt'), isNotNull);
    expect(c.dirty, isTrue);
  });

  test('nothing to push after a clean pull', () {
    final c = synced([flour()]);
    c.mergeRemote(remoteFile([flour()]));
    expect(c.dirty, isFalse);
  });
}
