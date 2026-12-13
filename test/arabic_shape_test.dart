import 'package:clementine/core/arabic_shape.dart';
import 'package:flutter_test/flutter_test.dart';

String hex(String s) => s.runes.map((c) => c.toRadixString(16).toUpperCase()).join(' ');

void main() {
  test('letters take their joined forms', () {
    // بصل: initial beh, medial sad, final lam
    expect(hex(shapeArabic('بصل')), 'FE91 FEBC FEDE');
    // رز: neither joins forward, so both stay plain
    expect(shapeArabic('رز'), 'رز');
    // دقيقة: dal plain, then qaf initial, yeh medial, qaf medial, teh marbuta final
    expect(hex(shapeArabic('دقيقة')), '62F FED7 FEF4 FED8 FE94');
  });

  test('lam-alef is one letter; marks stay with their letter', () {
    expect(hex(shapeArabic('لا')), 'FEFB');
    expect(hex(shapeArabic('الأرز')), '627 FEF7 631 632'); // alef, lam-hamza-alef, reh, zain
    expect(hex(shapeArabic('سلام')), 'FEB3 FEFC 645');
    // shadda doesn't break the joining: قلّب
    expect(hex(shapeArabic('قلّب')), 'FED7 FEE0 651 FE90');
  });

  test('drawing order: reversed, numbers and Latin kept, brackets mirrored', () {
    expect(visualRtl('رز'), 'زر');
    expect(hex(visualRtl('بصل')), 'FEDE FEBC FE91');
    final quick = String.fromCharCodes(shapeArabic('سريعة').runes.toList().reversed);
    expect(visualRtl('(سريعة)'), '($quick)');
    expect(visualRtl('ب20'), '20${shapeArabic('ب')}');
    // the mark is drawn just before its letter
    expect(hex(visualRtl('قلّ')), '651 FEDE FED7');
  });

  test('paragraph direction and runs', () {
    final ar = bidiRuns('نترك الرز نحو 12 إلى 15 دقيقة');
    expect(ar.rtl, isTrue);
    expect(ar.runs.length, 1); // numbers inside Arabic stay in the Arabic run

    final mixed = bidiRuns('المصدر: Dana Can Cook، https://x.y عدد الحصص');
    expect(mixed.rtl, isTrue);
    expect(mixed.runs.map((r) => r.rtl), [true, false, true]);
    expect(mixed.runs[1].words, ['Dana', 'Can', 'Cook،', 'https://x.y']);

    final en = bidiRuns('Add the زعتر and stir');
    expect(en.rtl, isFalse);
    expect(en.runs.map((r) => r.rtl), [false, true, false]);

    expect(bidiRuns('12', fallbackRtl: true).rtl, isTrue);
    expect(hasArabic('Cook،'), isFalse);
  });
}
