/// Cute emoji + pantry category guessing from an ingredient name.
library;

import 'dictionary.dart';

String _english(String name) => (isArabic(name) ? (dict.toEn(name) ?? name) : name).toLowerCase();

const _emoji = <String, String>{
  // fruit
  'apple': '🍎', 'banana': '🍌', 'orange': '🍊', 'clementine': '🍊',
  'mandarin': '🍊', 'tangerine': '🍊', 'lemon': '🍋', 'lime': '🍋',
  'grape': '🍇', 'strawberr': '🍓', 'blueberr': '🫐', 'cherr': '🍒',
  'peach': '🍑', 'pear': '🍐', 'pineapple': '🍍', 'mango': '🥭',
  'melon': '🍈', 'watermelon': '🍉', 'kiwi': '🥝', 'coconut': '🥥',
  'avocado': '🥑', 'date': '🌴',
  // veg
  'tomato': '🍅', 'potato': '🥔', 'sweet potato': '🍠', 'carrot': '🥕',
  'corn': '🌽', 'bell pepper': '🫑', 'chili': '🌶️', 'chilli': '🌶️',
  'cucumber': '🥒', 'lettuce': '🥬', 'spinach': '🥬', 'cabbage': '🥬',
  'kale': '🥬', 'broccoli': '🥦', 'garlic': '🧄', 'onion': '🧅',
  'mushroom': '🍄', 'eggplant': '🍆', 'aubergine': '🍆', 'zucchini': '🥒',
  'bean': '🫘', 'lentil': '🫘', 'chickpea': '🫘', 'pea': '🫛',
  'ginger': '🫚', 'olive': '🫒', 'pumpkin': '🎃',
  // grains & bakery
  'bread': '🍞', 'toast': '🍞', 'baguette': '🥖', 'croissant': '🥐',
  'bagel': '🥯', 'pancake': '🥞', 'waffle': '🧇', 'flour': '🌾',
  'rice': '🍚', 'pasta': '🍝', 'spaghetti': '🍝', 'macaroni': '🍝',
  'noodle': '🍜', 'ramen': '🍜', 'oat': '🥣', 'cereal': '🥣', 'tortilla': '🫓',
  'pita': '🫓', 'cracker': '🍘',
  // dairy & eggs
  'cheese': '🧀', 'egg': '🥚', 'butter': '🧈', 'milk': '🥛', 'cream': '🥛',
  'yogurt': '🥛', 'yoghurt': '🥛', 'ice cream': '🍨',
  // meat & fish
  'chicken': '🍗', 'turkey': '🍗', 'beef': '🥩', 'steak': '🥩', 'meat': '🥩',
  'mince': '🥩', 'pork': '🥓', 'bacon': '🥓', 'ham': '🍖', 'lamb': '🍖',
  'sausage': '🌭', 'fish': '🐟', 'salmon': '🐟', 'tuna': '🐟', 'cod': '🐟',
  'shrimp': '🦐', 'prawn': '🦐', 'crab': '🦀', 'tofu': '🧈',
  // pantry
  'salt': '🧂', 'sugar': '🍬', 'honey': '🍯', 'jam': '🍯', 'chocolate': '🍫',
  'cocoa': '🍫', 'cookie': '🍪', 'biscuit': '🍪', 'cake': '🍰', 'nut': '🥜',
  'peanut': '🥜', 'almond': '🥜', 'walnut': '🥜', 'oil': '🫗',
  'vinegar': '🫗', 'sauce': '🥫', 'ketchup': '🥫', 'mayo': '🥫',
  'mustard': '🥫', 'canned': '🥫', 'stock': '🥣', 'broth': '🥣', 'soup': '🥣',
  'popcorn': '🍿',
  // drinks
  'coffee': '☕', 'tea': '🍵', 'juice': '🧃', 'water': '💧', 'wine': '🍷',
  'beer': '🍺', 'soda': '🥤',
  // herbs & spices
  'herb': '🌿', 'basil': '🌿', 'parsley': '🌿', 'cilantro': '🌿',
  'coriander': '🌿', 'mint': '🌿', 'thyme': '🌿', 'rosemary': '🌿',
  'oregano': '🌿', 'dill': '🌿', 'bay': '🍃', 'cinnamon': '🌰',
  'nutmeg': '🌰', 'cumin': '🌰', 'spice': '🌶️', 'paprika': '🌶️',
  'pepper': '🌶️', 'curry': '🍛', 'vanilla': '🍦',
  // dishes
  'pizza': '🍕', 'burger': '🍔', 'taco': '🌮', 'burrito': '🌯',
  'sandwich': '🥪', 'salad': '🥗', 'sushi': '🍣', 'pie': '🥧',
  'lasagna': '🍝', 'lasagne': '🍝', 'omelette': '🍳', 'omelet': '🍳',
  'fried egg': '🍳', 'stew': '🍲', 'dumpling': '🥟', 'falafel': '🧆',
  'hummus': '🫘', 'smoothie': '🥤', 'muffin': '🧁', 'cupcake': '🧁',
  'donut': '🍩', 'doughnut': '🍩', 'pudding': '🍮', 'fries': '🍟',
};

const categories = ['Fridge', 'Freezer', 'Produce', 'Pantry', 'Spices', 'Other'];
const categoryEmoji = {
  'Fridge': '🧊',
  'Freezer': '❄️',
  'Produce': '🥕',
  'Pantry': '🥫',
  'Spices': '🧂',
  'Other': '🧺',
};

const _catWords = <String, List<String>>{
  'Freezer': ['frozen', 'ice cream', 'popsicle', 'ice cube'],
  'Fridge': [
    'milk', 'cheese', 'butter', 'yogurt', 'yoghurt', 'cream', 'egg', 'ham',
    'bacon', 'sausage', 'chicken', 'beef', 'pork', 'lamb', 'mince', 'meat',
    'fish', 'salmon', 'shrimp', 'prawn', 'tofu', 'juice', 'labneh',
    'halloumi', 'mozzarella', 'feta', 'kefir', 'hummus',
  ],
  'Spices': [
    'salt', 'paprika', 'cumin', 'cinnamon', 'oregano', 'thyme', 'curry',
    'spice', 'nutmeg', 'turmeric', 'vanilla', 'chili powder', 'black pepper',
    'cardamom', 'bay lea', 'sumac', 'zaatar', 'seasoning', 'dried',
  ],
  'Produce': [
    'apple', 'banana', 'orange', 'clementine', 'lemon', 'lime', 'grape', 'berr',
    'cherr', 'peach', 'pear', 'mango', 'melon', 'kiwi', 'avocado', 'tomato',
    'potato', 'carrot', 'corn', 'bell pepper', 'cucumber', 'lettuce',
    'spinach', 'cabbage', 'kale', 'broccoli', 'garlic', 'onion', 'mushroom',
    'eggplant', 'aubergine', 'zucchini', 'courgette', 'ginger', 'parsley',
    'cilantro', 'coriander', 'mint', 'basil', 'dill', 'herb', 'celery',
    'leek', 'pumpkin', 'squash',
  ],
  'Pantry': [
    'peanut butter', 'coconut milk', 'canned', 'flour', 'rice', 'pasta',
    'oil', 'vinegar', 'sugar', 'honey', 'oat', 'cereal', 'bread', 'bean',
    'lentil', 'chickpea', 'stock', 'sauce', 'condensed milk', 'powdered milk',
  ],
};

bool _isLetter(int c) =>
    (c >= 97 && c <= 122) || (c >= 65 && c <= 90) || c > 127;

/// True when [key] appears in [text] at the start of a word.
bool _wordStart(String text, String key) {
  var i = text.indexOf(key);
  while (i >= 0) {
    if (i == 0 || !_isLetter(text.codeUnitAt(i - 1))) return true;
    i = text.indexOf(key, i + 1);
  }
  return false;
}

final _emojiCache = <String, String?>{};

String emojiFor(String name, {String fallback = '🥄'}) {
  final n = _english(name);
  final hit = _emojiCache.putIfAbsent(n, () {
    String? best;
    var len = 0;
    for (final e in _emoji.entries) {
      if (e.key.length > len && _wordStart(n, e.key)) {
        best = e.value;
        len = e.key.length;
      }
    }
    return best;
  });
  return hit ?? fallback;
}

String guessCategory(String name) {
  final n = _english(name);
  var best = 'Pantry';
  var len = 0;
  _catWords.forEach((cat, words) {
    for (final w in words) {
      if (w.length > len && _wordStart(n, w)) {
        best = cat;
        len = w.length;
      }
    }
  });
  return best;
}
