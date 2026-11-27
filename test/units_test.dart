import 'package:clementine/core/dictionary.dart';
import 'package:clementine/core/units.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void expectLine(String input, double? qty, String unit, String name) {
    final p = parseLine(input);
    expect([p.qty, p.unit, p.name], [qty, unit, name], reason: input);
  }

  test('english', () {
    expectLine('2 kg flour', 2, 'kg', 'flour');
    expectLine('2kg flour', 2, 'kg', 'flour');
    expectLine('1 1/2 cups milk', 1.5, 'cup', 'milk');
    expectLine('3 eggs', 3, '', 'eggs');
    expectLine('milk 1l', 1, 'l', 'milk');
    expectLine('eggs 6', 6, '', 'eggs');
    expectLine('half a kilo rice', 0.5, 'kg', 'rice');
    expectLine('a pinch of salt', 1, 'pinch', 'salt');
    expectLine('salt', null, '', 'salt');
    expectLine('2 kilograms flour', 2, 'kg', 'flour');
  });

  test('arabic', () {
    expectLine('٢ كيلو طحين', 2, 'kg', 'طحين');
    expectLine('2 كيلو طحين', 2, 'kg', 'طحين');
    expectLine('طحين 2 كيلو', 2, 'kg', 'طحين');
    expectLine('نص كيلو رز', 0.5, 'kg', 'رز');
    expectLine('كيلوين سكر', 2, 'kg', 'سكر');
    expectLine('سكر كيلوين', 2, 'kg', 'سكر');
    expectLine('3 بيضات', 3, '', 'بيضات');
    expectLine('ملعقة صغيرة ملح', 1, 'tsp', 'ملح');
    expectLine('2 ملعقة كبيرة زيت زيتون', 2, 'tbsp', 'زيت زيتون');
    expectLine('لتر حليب', 1, 'l', 'حليب');
    expectLine('2كيلو طحين', 2, 'kg', 'طحين');
  });

  test('dictionary', () {
    expect(dict.toEn('طحين'), 'flour');
    expect(dict.toEn('الطحين'), 'flour');
    expect(dict.toEn('بيضات'), 'eggs');
    expect(dict.toAr('Flour'), 'طحين');
    expect(dict.toAr('tomato'), 'طماطم');
    expect(dict.key('طماطم'), dict.key('Tomatoes'));
    expect(dict.key('بندورة'), dict.key('tomato'));
    expect(dict.key('أرز'), dict.key('Rice'));
  });

  test('convert', () {
    expect(convert(1, 'kg', 'g'), 1000);
    expect(convert(1, 'kg', 'l'), isNull);
    expect(pretty(1500, 'g'), '1.5 kg');
  });
}
