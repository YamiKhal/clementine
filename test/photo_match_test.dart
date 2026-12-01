import 'dart:typed_data';

import 'package:clementine/services/photo_match.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  final recipes = [
    ('Chicken curry', 'كاري الدجاج'),
    ('Chicken soup', null),
    ('Spaghetti bolognese', 'سباغيتي بولونيز'),
    ('Mac & cheese', null),
    ('Crème brûlée', null),
    ('Pancakes', 'فطائر'),
    ('Fattoush', 'فتوش'),
  ];
  String? match(String file) =>
      PhotoMatch.best(file, recipes, (r) => r.$1, (r) => r.$2)?.item.$1;

  test('separators, case, camelCase, numbers and noise', () {
    expect(match('chicken_curry.jpg'), 'Chicken curry');
    expect(match('Chicken-Curry (2).PNG'), 'Chicken curry');
    expect(match('ChickenCurry.webp'), 'Chicken curry');
    expect(match('chicken   curry 1.jpeg'), 'Chicken curry');
    expect(match('IMG_chicken.curry_final.jpg'), 'Chicken curry');
    expect(match('chickencurry.jpg'), 'Chicken curry');
    expect(match(r'C:\photos\spaghetti_bolognese.jpg'), 'Spaghetti bolognese');
    expect(match('/sdcard/DCIM/pancakes2.jpg'), 'Pancakes');
  });

  test('plurals, accents, "&", little typos', () {
    expect(match('pancake.jpg'), 'Pancakes');
    expect(match('creme_brulee.jpg'), 'Crème brûlée');
    expect(match('mac_and_cheese.jpg'), 'Mac & cheese');
    expect(match('spagetti bolognese.jpg'), 'Spaghetti bolognese');
  });

  test('Arabic file names match the Arabic name', () {
    expect(match('كاري_الدجاج.jpg'), 'Chicken curry');
    expect(match('فتّوش.png'), 'Fattoush');
  });

  test('no match when unrelated or ambiguous', () {
    expect(match('IMG_20241103_123456.jpg'), isNull);
    expect(match('banana bread.jpg'), isNull);
    expect(match('chicken.jpg'), isNull); // curry or soup?
  });

  test('words() splits names', () {
    expect(PhotoMatch.words('My_ChickenCurry-v2 (copy)'), ['my', 'chicken', 'curry', 'v']);
  });

  test('optimizePhoto shrinks big images to JPEG and flattens transparency', () {
    final big = img.Image(width: 3000, height: 2000, numChannels: 4)..clear(img.ColorRgba8(0, 0, 0, 0));
    final out = optimizePhoto(Uint8List.fromList(img.encodePng(big)))!;
    expect(out[0], 0xFF); // JPEG
    final back = img.decodeJpg(out)!;
    expect(back.width, 1600);
    expect(back.height, 1067);
    expect(back.getPixel(10, 10).r, greaterThan(240)); // white, not black
    expect(optimizePhoto(Uint8List.fromList([1, 2, 3])), isNull);
  });
}
