/// English / Arabic UI strings, names and dates.
///
/// Usage: `tx('Pantry', 'المؤونة')`. The whole widget tree is rebuilt when
/// [appLang] changes (see app.dart), so plain calls are enough.
library;

import 'package:flutter/foundation.dart';

import 'core/dictionary.dart';

final appLang = ValueNotifier<String>('en');
bool get isAr => appLang.value == 'ar';

String tx(String en, String ar) => isAr ? ar : en;

/// Name of a food in the viewer's language.
/// [name] is the stored (English when known) name, [ar] an optional Arabic one.
String showName(String name, [String? ar]) {
  if (isAr) {
    if (ar != null && ar.trim().isNotEmpty) return ar;
    if (isArabic(name)) return name;
    return dict.toAr(name) ?? name;
  }
  if (!isArabic(name)) return name;
  final en = dict.toEn(name);
  return en == null ? name : _cap(en);
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

// ------------------------------------------------------------------ dates

const _wdEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _wdLongEn = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _wdAr = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
const _wdLetterEn = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const _wdLetterAr = ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'];
const _monEn = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
  'September', 'October', 'November', 'December'
];
const _monAr = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس',
  'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
];

/// weekday: 1 = Monday … 7 = Sunday (DateTime.weekday)
String weekdayShort(int weekday) => (isAr ? _wdAr : _wdEn)[weekday - 1];
String weekdayLong(int weekday) => (isAr ? _wdAr : _wdLongEn)[weekday - 1];
List<String> get weekdayLetters => isAr ? _wdLetterAr : _wdLetterEn;
String monthName(int month) => (isAr ? _monAr : _monEn)[month - 1];
String monthShort(int month) => isAr ? _monAr[month - 1] : _monEn[month - 1].substring(0, 3);

// ------------------------------------------------------------------ units

const _unitAr = {
  'g': 'غ',
  'kg': 'كغ',
  'ml': 'مل',
  'l': 'لتر',
  'pcs': 'حبة',
  'tsp': 'م.ص',
  'tbsp': 'م.ك',
  'cup': 'كوب',
  'lb': 'رطل',
  'oz': 'أونصة',
  'can': 'علبة',
  'pack': 'كيس',
  'clove': 'فص',
  'slice': 'شريحة',
  'bunch': 'ربطة',
  'pinch': 'رشة',
  'bottle': 'زجاجة',
  'jar': 'مرطبان',
  'serving': 'حصة',
};

/// Unit as shown next to a number.
String unitShort(String unit) => isAr ? (_unitAr[unit] ?? unit) : unit;

/// Unit name for pickers ('' = plain count).
String unitLabel(String unit) {
  if (unit.isEmpty) return tx('count', 'عدد');
  if (isAr) {
    return switch (unit) {
      'tsp' => 'ملعقة صغيرة',
      'tbsp' => 'ملعقة كبيرة',
      _ => _unitAr[unit] ?? unit,
    };
  }
  return unit;
}

// ------------------------------------------------------------------ misc labels

String slotLabel(String slot) => switch (slot) {
      'breakfast' => tx('Breakfast', 'فطور'),
      'lunch' => tx('Lunch', 'غداء'),
      'snack' => tx('Snack', 'سناك'),
      _ => tx('Dinner', 'عشاء'),
    };

String categoryLabel(String c) => switch (c) {
      'Fridge' => tx('Fridge', 'الثلاجة'),
      'Freezer' => tx('Freezer', 'الفريزر'),
      'Produce' => tx('Produce', 'خضار وفواكه'),
      'Pantry' => tx('Pantry', 'المؤونة'),
      'Spices' => tx('Spices', 'بهارات'),
      _ => tx('Other', 'أخرى'),
    };
