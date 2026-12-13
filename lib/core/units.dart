/// Quantity parsing in English and Arabic, unit conversion and formatting.
///
///   "2 kg flour"  "flour 2kg"  "1 1/2 cups milk"  "half a kilo rice"
///   "٢ كيلو طحين"  "طحين 2 كيلو"  "نص كيلو رز"  "كيلوين سكر"  "3 بيضات"
library;

import '../i18n.dart';
import 'dictionary.dart';

class ParsedLine {
  const ParsedLine(this.qty, this.unit, this.name);
  final double? qty;
  final String unit;
  final String name;
  @override
  String toString() => 'ParsedLine($qty, "$unit", "$name")';
}

const Map<String, String> unitAliases = {
  'g': 'g', 'gr': 'g', 'gram': 'g', 'grams': 'g', 'gramm': 'g',
  'kg': 'kg', 'kilo': 'kg', 'kilos': 'kg', 'kilogram': 'kg', 'kilograms': 'kg',
  'ml': 'ml', 'milliliter': 'ml', 'milliliters': 'ml', 'millilitre': 'ml',
  'millilitres': 'ml',
  'l': 'l', 'lt': 'l', 'liter': 'l', 'liters': 'l', 'litre': 'l', 'litres': 'l',
  'tsp': 'tsp', 'teaspoon': 'tsp', 'teaspoons': 'tsp',
  'tbsp': 'tbsp', 'tbs': 'tbsp', 'tablespoon': 'tbsp', 'tablespoons': 'tbsp',
  'cup': 'cup', 'cups': 'cup',
  'lb': 'lb', 'lbs': 'lb', 'pound': 'lb', 'pounds': 'lb',
  'oz': 'oz', 'ounce': 'oz', 'ounces': 'oz',
  'pc': 'pcs', 'pcs': 'pcs', 'piece': 'pcs', 'pieces': 'pcs', 'x': 'pcs',
  'can': 'can', 'cans': 'can', 'tin': 'can', 'tins': 'can',
  'pack': 'pack', 'packs': 'pack', 'packet': 'pack', 'packets': 'pack',
  'package': 'pack', 'bag': 'pack', 'bags': 'pack',
  'clove': 'clove', 'cloves': 'clove',
  'slice': 'slice', 'slices': 'slice',
  'bunch': 'bunch', 'bunches': 'bunch',
  'pinch': 'pinch', 'pinches': 'pinch',
  'bottle': 'bottle', 'bottles': 'bottle',
  'jar': 'jar', 'jars': 'jar',
  'serving': 'serving', 'servings': 'serving', 'portion': 'serving', 'portions': 'serving',
};

/// Arabic units, keys already passed through [normAr].
const Map<String, String> _arUnits = {
  'كيلو': 'kg', 'كيلوغرام': 'kg', 'كيلوجرام': 'kg', 'كيلوغرامات': 'kg',
  'كيلوات': 'kg', 'كغ': 'kg', 'كجم': 'kg', 'كلغ': 'kg', 'كيلوهات': 'kg',
  'غرام': 'g', 'جرام': 'g', 'غم': 'g', 'غ': 'g', 'جم': 'g', 'غرامات': 'g',
  'جرامات': 'g', 'جرامه': 'g',
  'لتر': 'l', 'ليتر': 'l', 'لترات': 'l', 'ليترات': 'l',
  'مل': 'ml', 'ملي': 'ml', 'مليلتر': 'ml', 'ملليلتر': 'ml', 'مللي': 'ml', 'ملل': 'ml',
  'كوب': 'cup', 'كاس': 'cup', 'كاسه': 'cup', 'اكواب': 'cup', 'كوبات': 'cup', 'فنجان': 'cup',
  'ملعقه صغيره': 'tsp', 'معلقه صغيره': 'tsp', 'م.ص': 'tsp', 'ملاعق صغيره': 'tsp',
  'ملعقه كبيره': 'tbsp', 'معلقه كبيره': 'tbsp', 'م.ك': 'tbsp', 'ملاعق كبيره': 'tbsp',
  'ملعقه': 'tbsp', 'معلقه': 'tbsp', 'ملاعق': 'tbsp', 'معالق': 'tbsp',
  'حبه': 'pcs', 'حبات': 'pcs', 'حب': 'pcs', 'قطعه': 'pcs', 'قطع': 'pcs', 'عدد': 'pcs',
  'علبه': 'can', 'علب': 'can', 'تنكه': 'can',
  'كيس': 'pack', 'اكياس': 'pack', 'باكيت': 'pack', 'باكو': 'pack', 'عبوه': 'pack',
  'ظرف': 'pack', 'باكيتات': 'pack',
  'فص': 'clove', 'فصوص': 'clove',
  'شريحه': 'slice', 'شرائح': 'slice', 'شرايح': 'slice',
  'ربطه': 'bunch', 'حزمه': 'bunch', 'ضمه': 'bunch',
  'رشه': 'pinch',
  'زجاجه': 'bottle', 'قنينه': 'bottle', 'قزازه': 'bottle', 'قاروره': 'bottle',
  'مرطبان': 'jar', 'برطمان': 'jar', 'قطرميز': 'jar',
  'رطل': 'lb', 'باوند': 'lb', 'اونصه': 'oz',
  'حصه': 'serving', 'حصص': 'serving', 'صحن': 'serving', 'صحون': 'serving',
};

/// Arabic dual forms carry their own number: "كيلوين" = 2 kg.
const Map<String, String> _arDual = {
  'كيلوين': 'kg', 'لترين': 'l', 'ليترين': 'l', 'كوبين': 'cup', 'كاسين': 'cup',
  'علبتين': 'can', 'كيسين': 'pack', 'حبتين': 'pcs', 'ملعقتين': 'tbsp',
  'معلقتين': 'tbsp', 'رطلين': 'lb', 'زجاجتين': 'bottle', 'فصين': 'clove',
  'ربطتين': 'bunch', 'شريحتين': 'slice',
};

const Map<String, double> _numberWords = {
  'a': 1, 'an': 1, 'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5,
  'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10, 'twelve': 12,
  'dozen': 12, 'half': 0.5, 'quarter': 0.25,
  // Arabic (normalised)
  'واحد': 1, 'واحده': 1, 'اثنين': 2, 'اتنين': 2, 'ثنتين': 2, 'ثلاث': 3, 'ثلاثه': 3,
  'تلات': 3, 'تلاته': 3, 'اربع': 4, 'اربعه': 4, 'خمس': 5, 'خمسه': 5, 'ست': 6,
  'سته': 6, 'سبع': 7, 'سبعه': 7, 'ثمان': 8, 'ثماني': 8, 'ثمانيه': 8, 'تمن': 8,
  'تسع': 9, 'تسعه': 9, 'عشر': 10, 'عشره': 10, 'درزن': 12, 'دزينه': 12,
  'نص': 0.5, 'نصف': 0.5, 'ربع': 0.25, 'ثلث': 1 / 3,
};

/// Units offered in pickers ('' = plain count).
const commonUnits = [
  '', 'g', 'kg', 'ml', 'l', 'pcs', 'tsp', 'tbsp', 'cup', 'pack', 'can', 'bottle'
];

/// unit -> (dimension, factor to base unit)
const Map<String, (String, double)> _base = {
  'g': ('mass', 1.0),
  'kg': ('mass', 1000.0),
  'lb': ('mass', 453.592),
  'oz': ('mass', 28.3495),
  'ml': ('vol', 1.0),
  'l': ('vol', 1000.0),
  'tsp': ('vol', 4.929),
  'tbsp': ('vol', 14.787),
  'cup': ('vol', 240.0),
  '': ('count', 1.0),
  'pcs': ('count', 1.0),
};

/// Converts [amount] from one unit to another. null when incompatible.
double? convert(double amount, String from, String to) {
  if (from == to) return amount;
  final a = _base[from], b = _base[to];
  if (a == null || b == null || a.$1 != b.$1) return null;
  return amount * a.$2 / b.$2;
}

/// ٠١٢٣ / ۰۱۲۳ -> 0123, Arabic decimal/thousands marks -> . ,
String westernDigits(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    if (r >= 0x0660 && r <= 0x0669) {
      b.writeCharCode(0x30 + r - 0x0660);
    } else if (r >= 0x06F0 && r <= 0x06F9) {
      b.writeCharCode(0x30 + r - 0x06F0);
    } else if (r == 0x066B) {
      b.write('.');
    } else if (r == 0x066C || r == 0x060C) {
      b.write(',');
    } else {
      b.writeCharCode(r);
    }
  }
  return b.toString();
}

/// "1,5" / "1 1/2" / "3/4" / "٢" -> double
double? parseNum(String s) {
  final t = westernDigits(s).trim().replaceAll(',', '.');
  if (t.isEmpty) return null;
  double total = 0;
  for (final p in t.split(RegExp(r'\s+'))) {
    if (p.contains('/')) {
      final f = p.split('/');
      if (f.length != 2) return null;
      final a = double.tryParse(f[0]), b = double.tryParse(f[1]);
      if (a == null || b == null || b == 0) return null;
      total += a / b;
    } else {
      final v = double.tryParse(p);
      if (v == null) return null;
      total += v;
    }
  }
  return total;
}

const _fractions = {
  '½': ' 1/2', '¼': ' 1/4', '¾': ' 3/4', '⅓': ' 1/3', '⅔': ' 2/3', '⅛': ' 1/8'
};

/// Typed amount: "2", "1.5", "1 1/2", "½", "1½", "٢". null when not a number.
double? parseAmount(String s) {
  var t = s;
  _fractions.forEach((g, f) => t = t.replaceAll(g, f));
  return parseNum(t);
}

final _numTok = RegExp(r'^\d+(?:[.,]\d+)?$|^\d+/\d+$');
final _fracTok = RegExp(r'^\d+/\d+$');

String _tokKey(String t) {
  final l = t.toLowerCase().replaceAll(RegExp(r'\.$'), '');
  return isArabic(l) ? normAr(l) : l;
}

/// Unit at tokens[i] (one or two words). Returns (unit, tokens used, implied qty).
(String, int, double?)? _unitAt(List<String> toks, int i) {
  if (i >= toks.length) return null;
  if (i + 1 < toks.length) {
    final two = '${_tokKey(toks[i])} ${_tokKey(toks[i + 1])}';
    final u = _arUnits[two];
    if (u != null) return (u, 2, null);
  }
  final k = _tokKey(toks[i]);
  final dual = _arDual[k];
  if (dual != null) return (dual, 1, 2);
  final u = unitAliases[k] ?? _arUnits[k];
  if (u != null) return (u, 1, null);
  return null;
}

/// Number at tokens[i] (digits, "1 1/2", or a number word). Returns (value, tokens used).
(double, int)? _numberAt(List<String> toks, int i) {
  if (i >= toks.length) return null;
  final t = toks[i];
  if (_numTok.hasMatch(t)) {
    if (i + 1 < toks.length && _fracTok.hasMatch(toks[i + 1]) && !_fracTok.hasMatch(t)) {
      final v = parseNum('$t ${toks[i + 1]}');
      if (v != null) return (v, 2);
    }
    final v = parseNum(t);
    return v == null ? null : (v, 1);
  }
  final w = _numberWords[_tokKey(t)];
  if (w != null) {
    // "half a kilo" / "نص كيلو"
    if (i + 1 < toks.length && (toks[i + 1].toLowerCase() == 'a' || toks[i + 1].toLowerCase() == 'an')) {
      return (w, 2);
    }
    return (w, 1);
  }
  return null;
}

bool _filler(String t) {
  final k = _tokKey(t);
  return k == 'of' || k == 'من';
}

/// Parses free text like "2 kg flour", "3 eggs", "milk 1l", "٢ كيلو طحين", "salt".
ParsedLine parseLine(String input) {
  var s = westernDigits(input).trim();
  _fractions.forEach((k, v) => s = s.replaceAll(k, v));
  s = s.replaceFirst(RegExp(r'^\s*[-•*]\s*'), '');
  // glue-split "2kg" -> "2 kg", "2كيلو" -> "2 كيلو"
  s = s.replaceAllMapped(RegExp(r'(\d)([^\d\s.,/])'), (m) => '${m[1]} ${m[2]}');
  final toks = s.trim().split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
  if (toks.isEmpty) return const ParsedLine(null, '', '');

  // 1) quantity / unit first: "2 kg flour", "نص كيلو رز", "كيلوين سكر", "kilo of rice"
  var i = 0;
  double? qty;
  var unit = '';
  final n = _numberAt(toks, 0);
  if (n != null) {
    qty = n.$1;
    i = n.$2;
  }
  final u = _unitAt(toks, i);
  if (u != null) {
    unit = u.$1;
    i += u.$2;
    qty ??= u.$3 ?? 1;
  }
  if (qty != null || unit.isNotEmpty) {
    while (i < toks.length && _filler(toks[i])) {
      i++;
    }
    if (i < toks.length && (n == null || n.$2 > 0)) {
      // a lone number word ("a", "one") with no unit is only a qty if digits
      final wordOnly = n != null && !_numTok.hasMatch(toks[0]) && u == null;
      if (!(wordOnly && (toks[0].toLowerCase() == 'a' || toks[0].toLowerCase() == 'an'))) {
        return ParsedLine(qty, unit, toks.sublist(i).join(' '));
      }
    }
  }

  // 2) quantity / unit last: "flour 2 kg", "طحين ٢ كيلو", "milk 1l", "سكر كيلوين", "eggs 6"
  if (toks.length >= 2) {
    final lastUnit = _unitAt(toks, toks.length - 1);
    if (lastUnit != null && lastUnit.$2 == 1) {
      final before = toks.length - 2;
      final num = before >= 1 ? _numberAt(toks, before) : null;
      if (num != null && num.$2 == 1) {
        return ParsedLine(num.$1, lastUnit.$1, toks.sublist(0, before).join(' '));
      }
      if (lastUnit.$3 != null) {
        return ParsedLine(lastUnit.$3, lastUnit.$1, toks.sublist(0, toks.length - 1).join(' '));
      }
    }
    if (toks.length >= 3) {
      final two = _unitAt(toks, toks.length - 2);
      if (two != null && two.$2 == 2) {
        final num = _numberAt(toks, toks.length - 3);
        if (num != null && num.$2 == 1 && toks.length > 3) {
          return ParsedLine(num.$1, two.$1, toks.sublist(0, toks.length - 3).join(' '));
        }
      }
    }
    final lastNum = _numberAt(toks, toks.length - 1);
    if (lastNum != null && _numTok.hasMatch(toks.last)) {
      return ParsedLine(lastNum.$1, '', toks.sublist(0, toks.length - 1).join(' '));
    }
  }
  return ParsedLine(null, '', toks.join(' '));
}

/// Language-independent matching key ("Tomatoes" == "tomato" == "طماطم").
String normName(String s) => dict.key(s);

String fmtNum(double v) {
  if ((v - v.round()).abs() < 0.005) return v.round().toString();
  return v
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

const _metric = {'g', 'kg', 'ml', 'l', 'lb', 'oz'};

/// 0.5 -> "½", 1.25 -> "1¼", 0.3 -> "0.3"
String fmtFraction(double v) {
  final whole = v.floor();
  final frac = v - whole;
  const glyphs = [(0.25, '¼'), (0.5, '½'), (0.75, '¾'), (1 / 3, '⅓'), (2 / 3, '⅔')];
  for (final (f, g) in glyphs) {
    if ((frac - f).abs() < 0.01) return whole == 0 ? g : '$whole$g';
  }
  return fmtNum(v);
}

/// "1500 g" -> "1.5 kg" (or "1.5 كغ"), "3" -> "3".
String pretty(double? q, String unit) {
  if (q == null) return '';
  var v = q, u = unit;
  if (u == 'g' && v >= 1000) {
    v /= 1000;
    u = 'kg';
  } else if (u == 'ml' && v >= 1000) {
    v /= 1000;
    u = 'l';
  }
  // packs, pieces, cups…: "½ pack", "1¼ bottles" instead of 0.5 / 1.25
  final n = _metric.contains(u) ? fmtNum(v) : fmtFraction(v);
  if (u.isEmpty) return n;
  if (u == 'serving' && !isAr) return '$n ${v == 1 ? 'serving' : 'servings'}';
  return '$n ${unitShort(u)}';
}

/// Size of one tap on the pantry +/- buttons.
double stepFor(String unit) => switch (unit) {
      'g' || 'ml' => 100.0,
      'kg' || 'l' || 'cup' || 'lb' => 0.5,
      _ => 1.0,
    };

/// Default amount added when something is bought and we know nothing better.
double defaultBuy(String unit) => switch (unit) {
      'g' => 500.0,
      'ml' => 1000.0,
      'oz' => 8.0,
      _ => 1.0,
    };

double roundUpNice(double v, String unit) => switch (unit) {
      'g' || 'ml' => (v / 10).ceil() * 10.0,
      '' || 'pcs' || 'can' || 'pack' || 'clove' || 'slice' || 'bunch' ||
      'bottle' || 'jar' =>
        v.ceilToDouble(),
      _ => double.parse(v.toStringAsFixed(2)),
    };

// ---------------------------------------------------------------------------
// Scaling a recipe (2 servings → 3, ½ …)
// ---------------------------------------------------------------------------

/// Closest kitchen fraction (quarters or thirds) to [v], when it is close.
double? _niceFraction(double v, {double tolerance = 0.04}) {
  double? best;
  for (final grid in const [4.0, 3.0]) {
    final snapped = (v * grid).round() / grid;
    if ((snapped - v).abs() <= tolerance * (v < 1 ? 1 : v) && (best == null || (snapped - v).abs() < (best - v).abs())) {
      best = snapped;
    }
  }
  return best;
}

/// [q] [unit] times [factor], in a form a cook can measure:
/// ½ cup instead of 0.5 cup, 225 g instead of 224.6 g, 6 tsp → 2 tbsp,
/// ½ kg → 500 g, 1.5 eggs → 1½. null stays null ("to taste").
(double?, String) scaleAmount(double? q, String unit, double factor) {
  if (q == null) return (null, unit);
  var v = q * factor, u = unit;
  if ((factor - 1).abs() < 1e-9) return (v, u);

  // spoons ⇄ cups, only when the bigger unit gives a tidy number
  if (u == 'tsp' && v >= 3) {
    final tb = _niceFraction(v / 3, tolerance: 0.01);
    if (tb != null) (v, u) = (tb, 'tbsp');
  }
  if (u == 'tbsp' && v >= 4) {
    final c = _niceFraction(v / 16, tolerance: 0.01);
    if (c != null) (v, u) = (c, 'cup');
  }
  if (u == 'cup' && v < 0.25 - 1e-9) (v, u) = (v * 16, 'tbsp');
  if (u == 'tbsp' && v < 1 - 1e-9) (v, u) = (v * 3, 'tsp');

  // big metric unit below 1 → small one (0.25 kg → 250 g)
  if ((u == 'kg' || u == 'l') && v < 1) (v, u) = (v * 1000, u == 'kg' ? 'g' : 'ml');

  switch (u) {
    case 'g' || 'ml':
      v = v < 10 ? (v * 2).round() / 2 : (v < 100 ? v.roundToDouble() : (v / 5).round() * 5.0);
    case 'kg' || 'l' || 'lb' || 'oz':
      v = (v * 100).round() / 100;
    case 'pinch':
      v = v < 1 ? 1 : v.roundToDouble();
    default: // cups, spoons, pieces, packs…: kitchen fractions
      if (v >= 10) {
        v = v.roundToDouble();
      } else {
        v = _niceFraction(v, tolerance: 0.2) ?? (v * 100).round() / 100;
        if (v == 0) v = 0.25; // never "0" of something
      }
  }
  return (v, u);
}

/// 0.5 -> "½", 1.5 -> "1½", 2 -> "2" (servings).
String fmtServings(double v) => fmtFraction(v);

/// One tap on a servings stepper: ½ steps up to 2, then whole servings.
double servingsStep(double v, {required bool up}) {
  if (up) return v < 2 ? v + 0.5 : (v + 1).floorToDouble();
  if (v <= 0.5) return 0.5;
  return v <= 2 ? v - 0.5 : (v - 1).ceilToDouble();
}

/// [pretty] of a scaled amount.
String prettyScaled(double? q, String unit, double factor) {
  final (v, u) = scaleAmount(q, unit, factor);
  return pretty(v, u);
}
