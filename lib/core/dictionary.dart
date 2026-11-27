/// English ⇄ Arabic food dictionary.
///
/// Items are always stored with an English canonical `name` when we know it,
/// so the whole family matches pantry ⇄ recipes ⇄ shopping regardless of the
/// language they typed in. Display picks the viewer's language.
///
/// Sources, in priority order:
///   1. words the family taught the app (synced `data/dictionary.json`)
///   2. the built-in list below
library;

// "english | arabic (shown) | more arabic spellings / dialect words…"
const _builtin = <String>[
  // staples
  'flour|طحين|دقيق|طحين ابيض',
  'whole wheat flour|طحين أسمر|طحين اسمر|دقيق قمح كامل',
  'sugar|سكر|سكر ابيض',
  'brown sugar|سكر بني',
  'powdered sugar|سكر بودرة|سكر ناعم',
  'salt|ملح',
  'rice|أرز|رز|ارز',
  'basmati rice|رز بسمتي|ارز بسمتي',
  'pasta|معكرونة|مكرونة|معكرونه|باستا',
  'spaghetti|سباغيتي|اسباجيتي|سباجيتي',
  'noodles|نودلز|شعيرية صينية',
  'vermicelli|شعيرية|شعيريه',
  'bulgur|برغل',
  'freekeh|فريكة|فريكه',
  'couscous|كسكس|كسكسي',
  'oats|شوفان',
  'semolina|سميد|سميدة',
  'cornstarch|نشا|نشاء|نشا ذرة',
  'baking powder|بيكنج باودر|بيكينج باودر|خميرة كيميائية',
  'baking soda|بيكربونات|كربونات الصوديوم|بيكنج صودا',
  'yeast|خميرة|خميره',
  'breadcrumbs|بقسماط|فتات الخبز',
  'bread|خبز|عيش',
  'pita bread|خبز عربي|خبز كماج|خبز شراك',
  'toast bread|خبز توست|توست',
  'tortilla|تورتيلا',
  'cereal|كورن فليكس|حبوب الافطار',
  'crackers|بسكويت مالح|كراكرز',
  'biscuits|بسكويت',
  // oils & condiments
  'olive oil|زيت زيتون|زيت الزيتون',
  'oil|زيت|زيت نباتي|زيت قلي',
  'vegetable oil|زيت نباتي',
  'ghee|سمنة|سمن|سمن بلدي',
  'butter|زبدة|زبده',
  'vinegar|خل',
  'lemon juice|عصير ليمون|عصير الليمون',
  'tomato paste|معجون طماطم|معجون بندورة|رب البندورة|صلصة طماطم',
  'tomato sauce|صلصة طماطم|صلصة بندورة',
  'ketchup|كاتشب|كتشب',
  'mayonnaise|مايونيز|مايونيزا',
  'mustard|خردل|مسطردة',
  'soy sauce|صويا صوص|صلصة الصويا',
  'hot sauce|شطة|صوص حار|صلصة حارة',
  'tahini|طحينة|طحينه|طحينية',
  'pomegranate molasses|دبس رمان|دبس الرمان',
  'honey|عسل',
  'jam|مربى|مربة',
  'molasses|دبس',
  'chocolate|شوكولاتة|شوكولاته|شوكولا',
  'cocoa powder|كاكاو|بودرة كاكاو',
  'vanilla|فانيلا|فانيليا',
  'stock cube|مكعب مرق|ماجي|مكعبات مرق',
  'chicken stock|مرق دجاج|مرقة دجاج',
  'peanut butter|زبدة فول سوداني|زبدة الفول السوداني',
  'nutella|نوتيلا',
  'coffee|قهوة|قهوه|بن',
  'tea|شاي|شاى',
  'green tea|شاي اخضر|شاي أخضر',
  // dairy & eggs
  'eggs|بيض|بيضة|بيضه|بيضات',
  'milk|حليب|لبن حليب',
  'cream|قشطة|كريمة|قشطه',
  'cooking cream|كريمة طبخ|كريمه طبخ',
  'whipping cream|كريمة خفق|كريمة شانتيه',
  'yogurt|لبن|زبادي|لبن رايب|روب',
  'labneh|لبنة|لبنه',
  'cheese|جبنة|جبن|جبنه',
  'white cheese|جبنة بيضاء|جبنة بيضا|جبنة بلدية',
  'mozzarella|موزاريلا|موتزاريلا|جبنة موزاريلا',
  'cheddar|شيدر|جبنة شيدر',
  'feta|فيتا|جبنة فيتا',
  'halloumi|حلوم|حلومي|جبنة حلوم',
  'cream cheese|جبنة كريمية|جبنة كريمي|جبنة مثلثات',
  'parmesan|بارميزان|جبنة بارميزان',
  'condensed milk|حليب مكثف|حليب مكثف محلى',
  'evaporated milk|حليب مبخر|حليب بقرة',
  'powdered milk|حليب بودرة|حليب مجفف',
  // meat & fish
  'chicken|دجاج|فراخ|جاج',
  'chicken breast|صدر دجاج|صدور دجاج',
  'chicken thighs|افخاذ دجاج|فخذ دجاج',
  'chicken wings|اجنحة دجاج|جوانح',
  'beef|لحم بقر|لحمة بقر|لحم عجل',
  'lamb|لحم غنم|لحم خروف|غنم',
  'meat|لحم|لحمة|لحمه',
  'minced meat|لحم مفروم|لحمة مفرومة|مفروم',
  'steak|ستيك|شريحة لحم',
  'sausage|نقانق|سجق',
  'hot dog|هوت دوغ|هوت دوج',
  'turkey|ديك رومي|حبش',
  'fish|سمك',
  'salmon|سلمون|سالمون',
  'tuna|تونة|تونه|تن',
  'shrimp|جمبري|روبيان|قريدس',
  'liver|كبدة|كبد',
  // vegetables
  'tomatoes|طماطم|بندورة|بندوره|طماطة',
  'potatoes|بطاطا|بطاطس',
  'sweet potatoes|بطاطا حلوة|بطاطا حلوه',
  'onions|بصل|بصلة|بصله',
  'green onions|بصل اخضر|بصل أخضر',
  'garlic|ثوم|توم',
  'carrots|جزر',
  'cucumbers|خيار',
  'lettuce|خس',
  'cabbage|ملفوف|كرنب',
  'cauliflower|زهرة|قرنبيط|قرنبيط|زهره',
  'broccoli|بروكلي|بروكلى',
  'spinach|سبانخ',
  'zucchini|كوسا|كوسة',
  'eggplant|باذنجان|بتنجان',
  'bell pepper|فلفل حلو|فليفلة|فلفل رومي|فليفله',
  'chili pepper|فلفل حار|شطة خضراء|فلفل اخضر حار',
  'mushrooms|فطر|مشروم|عيش الغراب',
  'corn|ذرة|ذره',
  'peas|بازلاء|بازيلا|بسلة',
  'green beans|فاصوليا خضراء|فاصولياء خضراء|لوبيا',
  'okra|بامية|باميه',
  'pumpkin|يقطين|قرع',
  'beetroot|شمندر|بنجر',
  'radish|فجل',
  'celery|كرفس',
  'leeks|كراث',
  'artichoke|خرشوف|أرضي شوكي',
  'molokhia|ملوخية|ملوخيه',
  'grape leaves|ورق عنب|ورق دوالي',
  'avocado|أفوكادو|افوكادو',
  'olives|زيتون',
  'pickles|مخلل|مخللات|كبيس',
  // herbs & spices
  'parsley|بقدونس|بقدونسي',
  'coriander|كزبرة|كزبره',
  'cilantro|كزبرة خضراء|كزبره خضرا',
  'mint|نعناع|نعنع',
  'dill|شبت|شبث',
  'basil|ريحان',
  'thyme|زعتر|صعتر',
  'zaatar|زعتر|زعتر مطحون',
  'rosemary|اكليل الجبل|روزماري',
  'oregano|اوريغانو|أوريغانو',
  'bay leaves|ورق غار|ورق الغار|ورق لورا',
  'black pepper|فلفل اسود|فلفل أسود|بهار اسود',
  'pepper|فلفل',
  'cumin|كمون',
  'paprika|بابريكا|فلفل احمر حلو|فلفل احمر',
  'chili powder|فلفل احمر حار|شطة مطحونة',
  'turmeric|كركم|كركم مطحون',
  'cinnamon|قرفة|قرفه',
  'cardamom|هيل|حب الهال|حبهان|هال',
  'cloves|قرنفل|مسمار',
  'nutmeg|جوزة الطيب|جوزه الطيب',
  'ginger|زنجبيل|جنزبيل',
  'sumac|سماق',
  'seven spices|سبع بهارات|بهارات مشكلة|بهارات',
  'curry|كاري',
  'sesame|سمسم',
  'saffron|زعفران',
  'anise|يانسون',
  'mixed spices|بهارات مشكلة',
  // fruit
  'apples|تفاح|تفاحة',
  'bananas|موز|موزة',
  'oranges|برتقال|برتقالة',
  'clementines|كلمنتينا|يوسفي|مندلينا|افندي',
  'lemons|ليمون|ليمونة|حامض',
  'limes|ليمون اخضر|لايم',
  'grapes|عنب',
  'strawberries|فراولة|فراوله|فريز',
  'blueberries|توت ازرق|بلوبيري',
  'watermelon|بطيخ|بطيخ احمر',
  'melon|شمام|بطيخ اصفر',
  'mango|مانجو|مانجا|منجا',
  'pineapple|اناناس|أناناس',
  'peaches|دراق|خوخ',
  'apricots|مشمش',
  'pears|اجاص|إجاص|كمثرى',
  'pomegranate|رمان',
  'figs|تين',
  'dates|تمر|تمور|بلح',
  'kiwi|كيوي',
  'cherries|كرز',
  'coconut|جوز الهند|جوز هند',
  'raisins|زبيب',
  // nuts, legumes
  'chickpeas|حمص|حمص حب',
  'hummus|حمص|حمص بطحينة',
  'lentils|عدس',
  'red lentils|عدس احمر|عدس مجروش',
  'fava beans|فول|فول مدمس',
  'white beans|فاصوليا بيضاء|فاصوليا بيضا',
  'kidney beans|فاصوليا حمراء|فاصوليا حمرا',
  'almonds|لوز',
  'walnuts|جوز|عين الجمل',
  'pistachios|فستق حلبي|فستق',
  'peanuts|فول سوداني|فستق عبيد',
  'cashews|كاجو',
  'pine nuts|صنوبر',
  // drinks & misc
  'water|ماء|مي|مياه',
  'juice|عصير',
  'orange juice|عصير برتقال',
  'soda|مشروب غازي|كولا|بيبسي',
  'ice cream|بوظة|ايس كريم|آيس كريم|جيلاتي',
  'frozen vegetables|خضار مجمدة|خضروات مجمدة',
  'french fries|بطاطا مقلية|بطاطس مقلية|بطاطا فرايز',
  'tuna can|علبة تونة',
  'corn flakes|كورن فليكس',
  'popcorn|فشار|بوشار',
  'chips|شيبس|بطاطا شيبس',
  // common dishes (recipe titles)
  'pancakes|بان كيك|فطائر',
  'omelette|عجة|اومليت|أومليت',
  'salad|سلطة|سلطه',
  'soup|شوربة|شوربه',
  'lentil soup|شوربة عدس|شوربة العدس',
  'pizza|بيتزا',
  'burger|برجر|برغر',
  'sandwich|ساندويتش|سندويش|ساندويش',
  'shawarma|شاورما',
  'falafel|فلافل',
  'kabsa|كبسة|كبسه',
  'maqluba|مقلوبة|مقلوبه',
  'mansaf|منسف',
  'mujaddara|مجدرة|مجدره',
  'tabbouleh|تبولة|تبوله',
  'fattoush|فتوش',
  'kibbeh|كبة|كبه',
  'stuffed grape leaves|ورق عنب محشي|يالنجي',
  'stuffed zucchini|كوسا محشي|محشي كوسا',
  'musakhan|مسخن',
  'shakshuka|شكشوكة|شكشوكه',
  'manakish|مناقيش|مناقيش زعتر|منقوشة',
  'fatteh|فتة|فته',
  'kofta|كفتة|كفته',
  'shish tawook|شيش طاووق|شيش طاوق',
  'kebab|كباب',
  'biryani|برياني',
  'koshari|كشري',
  'baba ghanoush|بابا غنوج|متبل',
  'muhammara|محمرة|محمره',
  'sfiha|صفيحة|صفيحه|لحم بعجين',
  'qatayef|قطايف',
  'basbousa|بسبوسة|هريسة حلوة',
  'umm ali|ام علي|أم علي',
  'rice pudding|رز بحليب|ارز بالحليب|مهلبية',
  'pasta bechamel|مكرونة بشاميل|معكرونة بالبشاميل',
  'sayadieh|صيادية|صياديه',
  'mulukhiyah stew|ملوخية بالدجاج',
  'freekeh soup|شوربة فريكة',
  'harira|حريرة',
  'tagine|طاجين',
  'kunafa|كنافة|كنافه',
  'cake|كيك|كعكة|كيكة',
  'cookies|كوكيز|بسكويت',
  'lasagna|لازانيا',
  'fried rice|رز مقلي|ارز مقلي',
  'grilled chicken|دجاج مشوي|جاج مشوي',
  'roast chicken|دجاج بالفرن|دجاج محمر',
  'fries|بطاطا مقلية',
  'breakfast|فطور|ريوق',
  'leftovers|بقايا|بواقي|اكل امبارح',
  'eating out|اكل برا|مطعم',
];

// ----------------------------------------------------------------- helpers

final _arabicRe = RegExp(r'[؀-ۿ]');
bool isArabic(String s) => _arabicRe.hasMatch(s);

final _tashkeel = RegExp(r'[ؐ-ًؚ-ٰٟۖ-ۭـ]');

/// Normalises Arabic for matching: no diacritics/tatweel, unified alef/yaa/taa
/// marbuta, and the article "ال" dropped from every word.
String normAr(String s) {
  var t = s.replaceAll(_tashkeel, '');
  t = t
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي');
  final words = t.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).map((w) {
    if (w.length > 3 && w.startsWith('ال')) return w.substring(2);
    if (w.length > 4 && (w.startsWith('بال') || w.startsWith('وال'))) return w.substring(3);
    return w;
  });
  return words.join(' ');
}

String _normEn(String s) => s.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');

/// Simple English singular of the last word: "tomatoes" -> "tomato".
String singularEn(String w) {
  if (w.length <= 3) return w;
  if (w.endsWith('ies')) return '${w.substring(0, w.length - 3)}y';
  if (w.endsWith('oes') || w.endsWith('ches') || w.endsWith('shes') || w.endsWith('xes') || w.endsWith('sses')) {
    return w.substring(0, w.length - 2);
  }
  if (w.endsWith('ss') || w.endsWith('us')) return w;
  if (w.endsWith('s')) return w.substring(0, w.length - 1);
  return w;
}

String _enKey(String s) {
  final words = _normEn(s).replaceAll(RegExp(r'''[.,;:!?()"'’]'''), ' ').split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return '';
  words[words.length - 1] = singularEn(words.last);
  return words.join(' ');
}

// ----------------------------------------------------------------- lookup

class Dictionary {
  Dictionary._() {
    for (final line in _builtin) {
      final parts = line.split('|').map((p) => p.trim()).toList();
      _add(parts.first, parts.sublist(1), learned: false);
    }
  }
  static final instance = Dictionary._();

  final _arToEn = <String, String>{}; // normAr -> english
  final _enToAr = <String, String>{}; // enKey -> arabic (display)
  final _enDisplay = <String, String>{}; // enKey -> english as written

  void _add(String en, List<String> ars, {required bool learned}) {
    if (en.isEmpty || ars.isEmpty) return;
    final k = _enKey(en);
    _enDisplay[k] = en;
    if (learned || !_enToAr.containsKey(k)) _enToAr[k] = ars.first;
    for (final a in ars) {
      final n = normAr(a);
      if (n.isEmpty) continue;
      if (learned || !_arToEn.containsKey(n)) _arToEn[n] = en;
    }
  }

  /// Bumped whenever a word is learned (lets callers drop caches).
  int rev = 0;
  final _keyCache = <String, String>{};

  /// A word the family taught us (or an online translation). Wins over built-ins.
  void learn(String en, String ar) {
    final e = en.trim(), a = ar.trim();
    if (e.isEmpty || a.isEmpty || isArabic(e) || !isArabic(a)) return;
    if (_arToEn[normAr(a)] == e && _enToAr[_enKey(e)] == a) return;
    _add(e, [a], learned: true);
    _keyCache.clear();
    rev++;
  }

  /// English for an Arabic text (null if unknown).
  String? toEn(String ar) {
    final n = normAr(ar);
    return _arToEn[n];
  }

  /// Arabic for an English name (null if unknown).
  String? toAr(String en) => _enToAr[_enKey(en)];

  /// Matching key, language independent: "طحين" and "Flour" give "flour".
  String key(String text) => _keyCache.putIfAbsent(text, () {
        if (text.trim().isEmpty) return '';
        if (isArabic(text)) {
          final en = toEn(text);
          return en != null ? _enKey(en) : 'ar:${normAr(text)}';
        }
        return _enKey(text);
      });

  /// Canonical English spelling (for storage), or null when unknown.
  String? canonicalEn(String text) {
    if (isArabic(text)) return toEn(text);
    return _enDisplay[_enKey(text)] ?? text.trim();
  }
}

final dict = Dictionary.instance;
