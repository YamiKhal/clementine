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

  test('scaling servings', () {
    (double?, String) sc(double? q, String u, double f) => scaleAmount(q, u, f);
    expect(sc(450, 'g', 0.5), (225.0, 'g'));
    expect(sc(450, 'g', 2), (900.0, 'g'));
    expect(sc(1, 'cup', 0.5), (0.5, 'cup'));
    expect(prettyScaled(1, 'cup', 0.5), '½ cup');
    expect(sc(1, 'cup', 1 / 3), (1 / 3, 'cup'));
    expect(sc(2, 'tsp', 3), (2.0, 'tbsp')); // 6 tsp
    expect(sc(2, 'tbsp', 2), (0.25, 'cup')); // 4 tbsp
    expect(sc(1, 'tbsp', 0.5), (1.5, 'tsp'));
    expect(sc(0.25, 'cup', 0.5), (2.0, 'tbsp'));
    expect(sc(0.5, 'kg', 0.5), (250.0, 'g'));
    expect(sc(3, '', 0.5), (1.5, '')); // eggs
    expect(prettyScaled(3, '', 0.5), '1½');
    expect(sc(1, 'pinch', 0.5), (1.0, 'pinch'));
    expect(sc(333, 'g', 1 / 3), (110.0, 'g')); // ≥100 g: nearest 5
    expect(sc(null, '', 2), (null, ''));
    expect(sc(200, 'ml', 1), (200.0, 'ml'));
    expect(servingsStep(1, up: false), 0.5);
    expect(servingsStep(0.5, up: false), 0.5);
    expect(servingsStep(2, up: true), 3);
    expect(servingsStep(3, up: false), 2);
    expect(parseAmount('½'), 0.5);
    expect(parseAmount('1½'), 1.5);
    expect(parseAmount('٢'), 2);
  });
}
