import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'globals.dart';
import 'i18n.dart';
import 'theme.dart';
import 'ui/pantry.dart';
import 'ui/plan.dart';
import 'ui/recipes.dart';
import 'ui/setup.dart';
import 'ui/shopping.dart';
import 'ui/today.dart';
import 'ui/update_sheet.dart';
import 'services/updater.dart';

class ClementineApp extends StatelessWidget {
  const ClementineApp({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: appLang,
        builder: (context, lang, _) => MaterialApp(
          title: 'Clementine',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          locale: Locale(lang),
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          navigatorKey: navKey,
          scaffoldMessengerKey: messengerKey,
          scrollBehavior: const _AnyPointerScroll(),
          // Keyed by language so every screen rebuilds with the new strings.
          home: KeyedSubtree(
            key: ValueKey(lang),
            child: ListenableBuilder(
              listenable: store,
              builder: (context, _) => store.connected ? const Shell() : const SetupScreen(),
            ),
          ),
        ),
      );
}

/// Lets mouse users drag horizontal lists on desktop.
class _AnyPointerScroll extends MaterialScrollBehavior {
  const _AnyPointerScroll();
  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };
}

/// Five tabs, one bottom bar, same on phone and desktop.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  Timer? _poll;
  StreamSubscription<List<ConnectivityResult>>? _net;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Online: check GitHub every 3 min. Offline: everything keeps working
    // locally and we sync the moment the connection comes back.
    _poll = Timer.periodic(const Duration(minutes: 3), (_) => store.sync());
    try {
      _net = Connectivity().onConnectivityChanged.listen((r) {
        if (r.any((c) => c != ConnectivityResult.none)) store.sync();
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _net?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      store.sync();
      Updater.instance.check();
    }
  }

  static const _pages = [
    TodayScreen(),
    PlanScreen(),
    RecipesScreen(),
    PantryScreen(),
    ShoppingScreen(),
  ];

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: tabIndex,
        builder: (context, i, _) => Scaffold(
          body: SafeArea(
            bottom: false,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(children: [
                  const _OfflineBanner(),
                  const UpdateBanner(),
                  Expanded(child: IndexedStack(index: i, children: _pages)),
                ]),
              ),
            ),
          ),
          bottomNavigationBar: Material(
            color: Colors.white,
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListenableBuilder(
                  listenable: store,
                  builder: (context, _) {
                    final toBuy = store.shoppingLines().length;
                    Widget basket(IconData icon) => Badge(
                          isLabelVisible: toBuy > 0,
                          backgroundColor: C.caramel,
                          label: Text('$toBuy'),
                          child: Icon(icon),
                        );
                    return NavigationBar(
                      selectedIndex: i,
                      onDestinationSelected: (v) => tabIndex.value = v,
                      destinations: [
                        NavigationDestination(
                          icon: const Icon(Icons.wb_sunny_outlined),
                          selectedIcon: const Icon(Icons.wb_sunny_rounded),
                          label: tx('Today', 'اليوم'),
                        ),
                        NavigationDestination(
                          icon: const Icon(Icons.calendar_month_outlined),
                          selectedIcon: const Icon(Icons.calendar_month_rounded),
                          label: tx('Plan', 'الخطة'),
                        ),
                        NavigationDestination(
                          icon: const Icon(Icons.menu_book_outlined),
                          selectedIcon: const Icon(Icons.menu_book_rounded),
                          label: tx('Recipes', 'الوصفات'),
                        ),
                        NavigationDestination(
                          icon: const Icon(Icons.kitchen_outlined),
                          selectedIcon: const Icon(Icons.kitchen_rounded),
                          label: tx('Pantry', 'المؤونة'),
                        ),
                        NavigationDestination(
                          icon: basket(Icons.shopping_basket_outlined),
                          selectedIcon: basket(Icons.shopping_basket_rounded),
                          label: tx('Shop', 'التسوق'),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
}

/// Small pill shown while GitHub can't be reached.
class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final offline = !store.online && store.syncError != null;
          return AnimatedSize(
            duration: const Duration(milliseconds: 250),
            child: !offline
                ? const SizedBox(width: double.infinity)
                : GestureDetector(
                    onTap: store.sync,
                    child: Container(
                      width: double.infinity,
                      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: C.latte,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(children: [
                        const Icon(Icons.cloud_off_rounded, size: 18, color: C.brown),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            store.pendingChanges > 0
                                ? tx('Offline mode · your changes will sync later',
                                    'وضع بدون إنترنت · التعديلات بتتزامن لاحقاً')
                                : tx('Offline mode · showing saved data',
                                    'وضع بدون إنترنت · عم نعرض البيانات المحفوظة'),
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 12.5, color: C.brown),
                          ),
                        ),
                      ]),
                    ),
                  ),
          );
        },
      );
}
