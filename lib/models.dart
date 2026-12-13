import 'dart:math';

import 'core/emoji.dart';
import 'i18n.dart';

// ---------------------------------------------------------------------------
// Small helpers
// ---------------------------------------------------------------------------

int nowMs() => DateTime.now().millisecondsSinceEpoch;

final _rng = Random();
String newId() =>
    DateTime.now().microsecondsSinceEpoch.toRadixString(36) +
    _rng.nextInt(1 << 30).toRadixString(36);

String cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

double? _d(Object? v) => v is num ? v.toDouble() : null;
int? _i(Object? v) => v is num ? v.toInt() : null;
List<String> _strs(Object? v) =>
    v is List ? v.map((e) => e.toString()).toList() : <String>[];

// ---------------------------------------------------------------------------
// Dates
// ---------------------------------------------------------------------------

DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

String _two(int v) => v.toString().padLeft(2, '0');
String dayKey(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

DateTime parseDay(String s) {
  final p = s.split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

/// Whole calendar days from [a] to [b] (DST safe).
int daysBetween(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day)
    .difference(DateTime.utc(a.year, a.month, a.day))
    .inDays;

String friendlyDay(DateTime d, {bool long = false}) {
  final base = long
      ? '${weekdayLong(d.weekday)}, ${d.day} ${monthShort(d.month)}'
      : '${weekdayShort(d.weekday)} ${d.day} ${monthShort(d.month)}';
  return switch (daysBetween(DateTime.now(), d)) {
    0 => long ? '${tx('Today', 'اليوم')} · $base' : tx('Today', 'اليوم'),
    1 => long ? '${tx('Tomorrow', 'بكرة')} · $base' : tx('Tomorrow', 'بكرة'),
    -1 => long ? '${tx('Yesterday', 'مبارح')} · $base' : tx('Yesterday', 'مبارح'),
    _ => base,
  };
}

String fmtTime(int minutes) => '${_two(minutes ~/ 60)}:${_two(minutes % 60)}';

// ---------------------------------------------------------------------------
// Meal slots
// ---------------------------------------------------------------------------

const slots = ['breakfast', 'lunch', 'dinner', 'snack'];
const slotEmoji = {
  'breakfast': '🥐',
  'lunch': '🥗',
  'dinner': '🍲',
  'snack': '🍪',
};
String slotForNow([DateTime? t]) {
  final h = (t ?? DateTime.now()).hour;
  return h < 10 ? 'breakfast' : (h < 15 ? 'lunch' : 'dinner');
}

// ---------------------------------------------------------------------------
// Entities (everything synced to GitHub). Merge rule: newest updatedAt wins,
// deletions are kept as tombstones so they propagate to other devices.
// ---------------------------------------------------------------------------

abstract class Entity {
  Entity({String? id, int? updatedAt, this.deleted = false, this.by = ''})
      : id = id ?? newId(),
        updatedAt = updatedAt ?? nowMs();

  final String id;
  int updatedAt;
  bool deleted;

  /// Name of the family member who last touched it.
  String by;

  Map<String, dynamic> toJson();

  Map<String, dynamic> get baseJson => {
        'id': id,
        'updatedAt': updatedAt,
        if (deleted) 'deleted': true,
        if (by.isNotEmpty) 'by': by,
      };
}

class PantryItem extends Entity {
  PantryItem({
    super.id,
    super.updatedAt,
    super.deleted,
    super.by,
    required this.name,
    this.ar,
    this.qty = 0,
    this.unit = '',
    this.category = 'Pantry',
    this.lowAt,
    this.expires,
    this.lastBuy,
    bool? essential,
    this.target,
    this.icon,
    this.photo,
    List<ProductRef>? products,
    List<String>? barcodes,
    this.everyday = false,
    this.portion,
    this.leftoverOf,
    this.buyUnit,
    this.buyFactor,
  })  : essential = essential ?? (lowAt != null),
        products = [
          ...?products,
          for (final c in barcodes ?? const <String>[]) ProductRef(code: c),
        ];

  String name;

  /// Arabic name (optional — the English `name` is canonical when known).
  String? ar;

  /// Name in the viewer's language.
  String get label => showName(name, ar);
  double qty;
  String unit;
  String category;

  /// Warn when qty drops to or below this.
  double? lowAt;

  /// yyyy-MM-dd
  String? expires;

  /// Amount usually bought (learned from the shopping list).
  double? lastBuy;

  /// ⭐ Always keep stocked: shows up on the shopping list when at/below
  /// [lowAt] (or out). Non-essentials are allowed to run out quietly.
  bool essential;

  /// Older versions: 'buy up to' amount. No longer used.
  double? target;

  /// Picked preset icon (emoji) — overrides the automatic one.
  String? icon;

  /// Own photo (repo path, like recipe photos).
  String? photo;

  /// Store products that count as this item ("metadata"): each with its
  /// barcode, original package name and pack size. Two
  /// ketchup brands can both point at one "Ketchup" item.
  List<ProductRef> products;

  List<String> get barcodes => [for (final p in products) if (p.code != null) p.code!];

  /// "On the table" item (yogurt, za'atar, cheese…): one tap on Today
  /// takes a [portion] out.
  bool everyday;
  double? portion;

  /// Recipe id when this item is leftovers of a cooked meal.
  String? leftoverOf;

  /// How it's bought when different from how it's counted, e.g. bread
  /// counted in pieces but bought by the pack: buyUnit 'pack', buyFactor 5
  /// (1 pack = 5 pcs). Learned from the shopping list.
  String? buyUnit;
  double? buyFactor;

  bool get isOut => qty <= 0;
  bool get isLow => !isOut && lowAt != null && qty <= lowAt!;

  /// Essential and needs buying.
  bool get needsRestock => essential && (isOut || isLow);
  bool get isLeftover => leftoverOf != null;
  int? get expiresIn =>
      expires == null ? null : daysBetween(DateTime.now(), parseDay(expires!));

  factory PantryItem.fromJson(Map<String, dynamic> j) => PantryItem(
        id: j['id'] as String,
        updatedAt: _i(j['updatedAt']) ?? 0,
        deleted: j['deleted'] == true,
        by: j['by'] as String? ?? '',
        name: j['name'] as String? ?? '',
        ar: j['ar'] as String?,
        qty: _d(j['qty']) ?? 0,
        unit: j['unit'] as String? ?? '',
        category: j['category'] as String? ?? 'Pantry',
        lowAt: _d(j['lowAt']),
        expires: j['expires'] as String?,
        lastBuy: _d(j['lastBuy']),
        essential: j['essential'] as bool?,
        target: _d(j['target']),
        icon: j['icon'] as String?,
        photo: j['photo'] as String?,
        products: [
          if (j['products'] is List)
            for (final m in (j['products'] as List).whereType<Map>()) ProductRef.fromJson(Map<String, dynamic>.from(m)),
        ],
        barcodes: j['products'] is List ? const [] : _strs(j['barcodes']),
        everyday: j['everyday'] == true,
        portion: _d(j['portion']),
        leftoverOf: j['leftoverOf'] as String?,
        buyUnit: j['buyUnit'] as String?,
        buyFactor: _d(j['buyFactor']),
      );

  @override
  Map<String, dynamic> toJson() => {
        ...baseJson,
        'name': name,
        if (ar != null) 'ar': ar,
        'qty': qty,
        if (unit.isNotEmpty) 'unit': unit,
        'category': category,
        if (lowAt != null) 'lowAt': lowAt,
        if (expires != null) 'expires': expires,
        if (lastBuy != null) 'lastBuy': lastBuy,
        'essential': essential,
        if (target != null) 'target': target,
        if (icon != null) 'icon': icon,
        if (photo != null) 'photo': photo,
        if (products.isNotEmpty) 'products': [for (final p in products) p.toJson()],
        if (everyday) 'everyday': true,
        if (portion != null) 'portion': portion,
        if (leftoverOf != null) 'leftoverOf': leftoverOf,
        if (buyUnit != null) 'buyUnit': buyUnit,
        if (buyFactor != null) 'buyFactor': buyFactor,
      };

  PantryItem copy() => PantryItem.fromJson(toJson());
}

/// One store product linked to a pantry item ("metadata").
class ProductRef {
  ProductRef({String? code, this.name = '', this.qty, this.unit = ''}) : code = normalizeBarcode(code);

  /// Barcode (EAN/UPC), if known — always stored as EAN-13 digits.
  String? code;

  /// Original name as printed on the package.
  String name;

  /// Pack size: what one scan adds (e.g. 400 g). null = unknown.
  double? qty;
  String unit;

  factory ProductRef.fromJson(Map<String, dynamic> j) => ProductRef(
        code: j['code'] as String?,
        name: j['name'] as String? ?? '',
        qty: _d(j['qty']),
        unit: j['unit'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        if (code != null) 'code': code,
        if (name.isNotEmpty) 'name': name,
        if (qty != null) 'qty': qty,
        if (unit.isNotEmpty) 'unit': unit,
      };
}

/// Same barcode, same text: scanners report a UPC-A as 12 digits one time
/// and as EAN-13 (leading 0) the next. Store/compare the 13-digit form.
String? normalizeBarcode(String? code) {
  if (code == null) return null;
  final d = code.replaceAll(RegExp(r'\D'), '');
  if (d.isEmpty) return null;
  return d.length == 12 ? '0$d' : d;
}

class Ingredient {
  Ingredient({required this.name, this.ar, this.qty, this.unit = '', this.icon, this.pantryId});

  String name;

  /// Arabic name (optional — the English `name` is canonical when known).
  String? ar;

  /// Name in the viewer's language.
  String get label => showName(name, ar);

  /// null = "to taste" (only checked for presence, never subtracted).
  double? qty;
  String unit;

  /// Picked emoji; null = guessed from the name.
  String? icon;

  /// Pantry item this ingredient is taken from, when linked by hand
  /// (otherwise it is matched by name).
  String? pantryId;

  /// Emoji to show: picked one, else guessed from the name.
  String get emoji => icon ?? emojiFor(name);

  factory Ingredient.fromJson(Map<String, dynamic> j) => Ingredient(
        name: j['name'] as String? ?? '',
        ar: j['ar'] as String?,
        qty: _d(j['qty']),
        unit: j['unit'] as String? ?? '',
        icon: j['icon'] as String?,
        pantryId: j['pantryId'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        if (ar != null) 'ar': ar,
        if (qty != null) 'qty': qty,
        if (unit.isNotEmpty) 'unit': unit,
        if (icon != null) 'icon': icon,
        if (pantryId != null) 'pantryId': pantryId,
      };

  Ingredient copy() => Ingredient.fromJson(toJson());
}

class Recipe extends Entity {
  Recipe({
    super.id,
    super.updatedAt,
    super.deleted,
    super.by,
    required this.name,
    this.nameAr,
    this.emoji = '',
    List<String>? photos,
    this.servings = 2,
    this.minutes,
    List<Ingredient>? ingredients,
    List<String>? steps,
    List<String>? tags,
    this.notes = '',
    this.fav = false,
  })  : photos = photos ?? [],
        ingredients = ingredients ?? [],
        steps = steps ?? [],
        tags = tags ?? [];

  String name;

  /// Arabic name (optional — the English `name` is canonical when known).
  String? nameAr;

  /// Name in the viewer's language.
  String get label => showName(name, nameAr);
  String emoji;

  /// Repo paths, e.g. images/abc.jpg
  List<String> photos;
  int servings;
  int? minutes;
  List<Ingredient> ingredients;
  List<String> steps;
  List<String> tags;
  String notes;
  bool fav;

  String get icon => emoji.isNotEmpty ? emoji : emojiFor(name, fallback: '🍲');

  String get searchText => [
        name,
        ...tags,
        ...ingredients.map((i) => i.name),
      ].join(' ').toLowerCase();

  factory Recipe.fromJson(Map<String, dynamic> j) => Recipe(
        id: j['id'] as String,
        updatedAt: _i(j['updatedAt']) ?? 0,
        deleted: j['deleted'] == true,
        by: j['by'] as String? ?? '',
        name: j['name'] as String? ?? '',
        nameAr: j['nameAr'] as String?,
        emoji: j['emoji'] as String? ?? '',
        photos: _strs(j['photos']),
        servings: _i(j['servings']) ?? 2,
        minutes: _i(j['minutes']),
        ingredients: (j['ingredients'] is List)
            ? (j['ingredients'] as List)
                .whereType<Map>()
                .map((m) => Ingredient.fromJson(Map<String, dynamic>.from(m)))
                .toList()
            : [],
        steps: _strs(j['steps']),
        tags: _strs(j['tags']),
        notes: j['notes'] as String? ?? '',
        fav: j['fav'] == true,
      );

  @override
  Map<String, dynamic> toJson() => {
        ...baseJson,
        'name': name,
        if (nameAr != null) 'nameAr': nameAr,
        if (emoji.isNotEmpty) 'emoji': emoji,
        'photos': photos,
        'servings': servings,
        if (minutes != null) 'minutes': minutes,
        'ingredients': [for (final i in ingredients) i.toJson()],
        'steps': steps,
        if (tags.isNotEmpty) 'tags': tags,
        if (notes.isNotEmpty) 'notes': notes,
        if (fav) 'fav': true,
      };

  Recipe copy() => Recipe.fromJson(toJson());
}

class PlanEntry extends Entity {
  PlanEntry({
    super.id,
    super.updatedAt,
    super.deleted,
    super.by,
    required this.date,
    this.slot = 'dinner',
    this.recipeId,
    this.title,
    this.servings,
    this.status = 'planned',
    this.cookedBy,
  });

  /// yyyy-MM-dd
  String date;
  String slot;
  String? recipeId;

  /// Free text meal ("Leftovers", "Eating out") when there is no recipe.
  String? title;

  /// Servings to cook (½ steps allowed); null = the recipe's own.
  double? servings;

  /// planned | cooked | skipped
  String status;
  String? cookedBy;

  double factor(Recipe r) => (servings ?? r.servings) / max(1, r.servings);

  factory PlanEntry.fromJson(Map<String, dynamic> j) => PlanEntry(
        id: j['id'] as String,
        updatedAt: _i(j['updatedAt']) ?? 0,
        deleted: j['deleted'] == true,
        by: j['by'] as String? ?? '',
        date: j['date'] as String? ?? dayKey(DateTime.now()),
        slot: j['slot'] as String? ?? 'dinner',
        recipeId: j['recipeId'] as String?,
        title: j['title'] as String?,
        servings: _d(j['servings']),
        status: j['status'] as String? ?? 'planned',
        cookedBy: j['cookedBy'] as String?,
      );

  @override
  Map<String, dynamic> toJson() => {
        ...baseJson,
        'date': date,
        'slot': slot,
        if (recipeId != null) 'recipeId': recipeId,
        if (title != null) 'title': title,
        // whole numbers stay ints: older app versions read them as before
        if (servings != null) 'servings': servings! % 1 == 0 ? servings!.toInt() : servings,
        'status': status,
        if (cookedBy != null) 'cookedBy': cookedBy,
      };
}

/// Manually added shopping list item.
class ShopItem extends Entity {
  ShopItem({
    super.id,
    super.updatedAt,
    super.deleted,
    super.by,
    required this.name,
    this.ar,
    this.qty,
    this.unit = '',
    this.forKey,
  });

  String name;

  /// Arabic name (optional — the English `name` is canonical when known).
  String? ar;

  /// Name in the viewer's language.
  String get label => showName(name, ar);
  double? qty;
  String unit;

  /// Set when this is not an extra but the amount/unit someone chose for an
  /// automatic line (restock or planned meal), e.g. `restock:<item id>`.
  String? forKey;

  factory ShopItem.fromJson(Map<String, dynamic> j) => ShopItem(
        id: j['id'] as String,
        updatedAt: _i(j['updatedAt']) ?? 0,
        deleted: j['deleted'] == true,
        by: j['by'] as String? ?? '',
        name: j['name'] as String? ?? '',
        ar: j['ar'] as String?,
        qty: _d(j['qty']),
        unit: j['unit'] as String? ?? '',
        forKey: j['forKey'] as String?,
      );

  @override
  Map<String, dynamic> toJson() => {
        ...baseJson,
        'name': name,
        if (ar != null) 'ar': ar,
        if (qty != null) 'qty': qty,
        if (unit.isNotEmpty) 'unit': unit,
        if (forKey != null) 'forKey': forKey,
      };
}

/// A translation the family taught the app (or fetched online once).
/// Synced in data/dictionary.json so every device benefits.
class Word extends Entity {
  Word({super.id, super.updatedAt, super.deleted, super.by, required this.en, required this.ar});

  String en;
  String ar;

  factory Word.fromJson(Map<String, dynamic> j) => Word(
        id: j['id'] as String,
        updatedAt: _i(j['updatedAt']) ?? 0,
        deleted: j['deleted'] == true,
        by: j['by'] as String? ?? '',
        en: j['en'] as String? ?? '',
        ar: j['ar'] as String? ?? '',
      );

  @override
  Map<String, dynamic> toJson() => {...baseJson, 'en': en, 'ar': ar};
}
