import 'dart:io';

import 'package:clementine/app.dart';
import 'package:clementine/core/dictionary.dart';
import 'package:clementine/globals.dart';
import 'package:clementine/i18n.dart';
import 'package:clementine/models.dart';
import 'package:clementine/ui/bilingual.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePaths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _FakePaths(this.dir);
  final String dir;
  @override
  Future<String?> getApplicationSupportPath() async => dir;
}

void main() {
  setUpAll(() async {
    final tmp = await Directory.systemTemp.createTemp('clementine_bi');
    PathProviderPlatform.instance = _FakePaths(tmp.path);
    SharedPreferences.setMockInitialValues({'onlineTranslate': false});
    await store.init(); // not connected → shows the setup screen
  });

  group('resolveNames', () {
    test('Arabic typed, English known from dictionary', () {
      final n = store.resolveNames('طحين', '');
      expect([n.name, n.ar, n.teach], ['Flour', 'طحين', false]);
    });

    test('English typed fills Arabic from dictionary', () {
      final n = store.resolveNames('rice', '');
      expect([n.name, n.ar], ['Rice', 'أرز']);
    });

    test('user gives both names -> stored and taught', () {
      final n = store.resolveNames('كينوا', 'quinoa');
      expect([n.name, n.ar, n.teach], ['Quinoa', 'كينوا', true]);
    });

    test('unknown Arabic stays Arabic until translated', () {
      final n = store.resolveNames('خبيزة', '');
      expect([n.name, n.ar], ['خبيزة', 'خبيزة']);
    });

    test('rename without touching the translation drops the stale one', () {
      final n = store.resolveNames('Bread flour', 'طحين', mainInitial: 'Flour', otherInitial: 'طحين');
      expect(n.name, 'Bread flour');
      expect(n.ar, isNot('طحين'));
      expect(n.teach, isFalse);
    });
  });

  test('learning a word upgrades Arabic-only items to English + Arabic', () {
    final item = PantryItem(name: 'خبيزة', ar: 'خبيزة', qty: 1);
    store.savePantry(item);
    store.learnWord('Mallow', 'خبيزة');
    final p = store.findPantry('mallow')!;
    expect([p.name, p.ar], ['Mallow', 'خبيزة']);
    expect(dict.toEn('الخبيزة'), 'Mallow');
    expect(store.words.live.any((w) => w.en == 'Mallow'), isTrue);
  });

  testWidgets('language button opens a menu and switches to Arabic', (tester) async {
    appLang.value = 'en';
    await tester.pumpWidget(const ClementineApp());
    await tester.pumpAndSettle();
    expect(find.text('English'), findsOneWidget);
    expect(find.text('العربية'), findsNothing);

    await tester.tap(find.byType(LangButton));
    await tester.pumpAndSettle();
    expect(find.text('العربية'), findsOneWidget);

    await tester.tap(find.text('العربية'));
    await tester.pumpAndSettle();
    expect(appLang.value, 'ar');
    expect(find.text('كليمنتين'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('كليمنتين'))), TextDirection.rtl);
    appLang.value = 'en';
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('name field hides the other language until 🌐 is tapped', (tester) async {
    appLang.value = 'en';
    final f = NameFields.of('', null);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: BilingualNameField(fields: f, hint: 'Name')),
    ));
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Flour');
    await tester.tap(find.byIcon(Icons.translate_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('طحين'), findsOneWidget); // suggested translation as hint
  });
}
