import 'package:shared_preferences/shared_preferences.dart';

/// Per-device settings. Stored in app-private preferences.
class Settings {
  SharedPreferences? _p;

  String token = '';
  String owner = '';
  String repo = '';
  String name = '';

  /// 'en' or 'ar'. Empty = follow the device language.
  String lang = '';

  /// Translate unknown food words online (MyMemory, free) when connected.
  bool onlineTranslate = true;

  /// How many days ahead the shopping list looks.
  int shopDays = 7;

  /// Meals this family plans (others are left out of planning & reminders).
  List<String> mealSlots = ['breakfast', 'lunch', 'dinner'];

  bool remindMeals = true;
  bool askCooked = true;
  bool digest = true;
  bool family = true;

  // minutes after midnight
  int breakfastAt = 7 * 60 + 30;
  int lunchAt = 11 * 60 + 30;
  int dinnerAt = 17 * 60;
  int snackAt = 15 * 60 + 30;
  int askAt = 21 * 60;
  int digestAt = 9 * 60;

  /// Windows: local MCP server for AI assistants (off by default).
  bool mcpEnabled = false;
  int mcpPort = 47231;
  String mcpKey = '';

  List<int> scheduledIds = [];
  bool trayHintShown = false;

  int slotTime(String slot) => switch (slot) {
        'breakfast' => breakfastAt,
        'lunch' => lunchAt,
        'snack' => snackAt,
        _ => dinnerAt,
      };

  Future<void> load() async {
    final p = _p = await SharedPreferences.getInstance();
    await p.reload();
    token = p.getString('token') ?? '';
    owner = p.getString('owner') ?? '';
    repo = p.getString('repo') ?? '';
    name = p.getString('name') ?? '';
    lang = p.getString('lang') ?? '';
    onlineTranslate = p.getBool('onlineTranslate') ?? true;
    shopDays = p.getInt('shopDays') ?? 7;
    final ms = p.getStringList('mealSlots');
    if (ms != null && ms.isNotEmpty) mealSlots = ms;
    remindMeals = p.getBool('remindMeals') ?? true;
    askCooked = p.getBool('askCooked') ?? true;
    digest = p.getBool('digest') ?? true;
    family = p.getBool('family') ?? true;
    breakfastAt = p.getInt('breakfastAt') ?? breakfastAt;
    lunchAt = p.getInt('lunchAt') ?? lunchAt;
    dinnerAt = p.getInt('dinnerAt') ?? dinnerAt;
    snackAt = p.getInt('snackAt') ?? snackAt;
    askAt = p.getInt('askAt') ?? askAt;
    digestAt = p.getInt('digestAt') ?? digestAt;
    scheduledIds = (p.getStringList('scheduledIds') ?? [])
        .map(int.tryParse)
        .whereType<int>()
        .toList();
    trayHintShown = p.getBool('trayHintShown') ?? false;
    mcpEnabled = p.getBool('mcpEnabled') ?? false;
    mcpPort = p.getInt('mcpPort') ?? 47231;
    mcpKey = p.getString('mcpKey') ?? '';
  }

  Future<void> save() async {
    final p = _p ??= await SharedPreferences.getInstance();
    await Future.wait([
      p.setString('token', token),
      p.setString('owner', owner),
      p.setString('repo', repo),
      p.setString('name', name),
      p.setString('lang', lang),
      p.setBool('onlineTranslate', onlineTranslate),
      p.setInt('shopDays', shopDays),
      p.setStringList('mealSlots', mealSlots),
      p.setBool('remindMeals', remindMeals),
      p.setBool('askCooked', askCooked),
      p.setBool('digest', digest),
      p.setBool('family', family),
      p.setInt('breakfastAt', breakfastAt),
      p.setInt('lunchAt', lunchAt),
      p.setInt('dinnerAt', dinnerAt),
      p.setInt('snackAt', snackAt),
      p.setInt('askAt', askAt),
      p.setInt('digestAt', digestAt),
      p.setStringList('scheduledIds', [for (final i in scheduledIds) '$i']),
      p.setBool('trayHintShown', trayHintShown),
      p.setBool('mcpEnabled', mcpEnabled),
      p.setInt('mcpPort', mcpPort),
      p.setString('mcpKey', mcpKey),
    ]);
  }
}
