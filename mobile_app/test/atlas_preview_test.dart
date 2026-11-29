import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taranom_hamdeli/screens/apex_demo_screen.dart';
import 'package:taranom_hamdeli/screens/login_screen.dart';
import 'package:taranom_hamdeli/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final entry in {
      'Vazirmatn': ['Vazirmatn-Regular', 'Vazirmatn-Bold'],
      'MaterialIcons': ['MaterialIcons-Regular'],
    }.entries) {
      final loader = FontLoader(entry.key);
      for (final file in entry.value) {
        final path = entry.key == 'MaterialIcons' ? 'fonts/$file.otf' : 'assets/fonts/$file.ttf';
        loader.addFont(rootBundle.load(path));
      }
      await loader.load();
    }
  });

  const capture = bool.fromEnvironment('CAPTURE_ATLAS');
  const baseline = bool.fromEnvironment('BASELINE_ATLAS');
  for (final size in baseline ? const [Size(390, 844)] : const [Size(320, 640), Size(390, 844), Size(480, 900)]) {
    for (final dark in [false, true]) {
      testWidgets('RTL screens at ${size.width} in ${dark ? "dark" : "light"}', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final day = DateTime.now().toIso8601String().substring(0, 10);
        final fixture = jsonEncode({
          'studentName': 'رها', 'studentGrade': '۹', 'studentTrack': '',
          'tasks': [{'date': day, 'title': 'مرور علوم', 'done': false, 'plannedMinutes': 25}],
          'reports': [{'date': day, 'subject': 'علوم', 'minutes': 15, 'tests': 3, 'satisfaction': 7, 'mood': 3, 'stress': 2}],
        });
        SharedPreferences.setMockInitialValues({'apex360_offline_v1': fixture, 'apex360_dark_mode': dark});
        const boundary = ValueKey('atlas-capture');
        Future<void> open(Widget page) async {
          await tester.pumpWidget(RepaintBoundary(key: boundary, child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: dark ? AppTheme.dark : AppTheme.light,
            locale: const Locale('fa'), supportedLocales: const [Locale('fa')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates, home: page,
          )));
          await tester.pumpAndSettle();
        }
        Future<void> check(String page) async {
          expect(tester.takeException(), isNull);
          if (capture && size.width == 390) {
            await expectLater(find.byKey(boundary), matchesGoldenFile('captures/${dark ? "dark" : "light"}-$page.png'));
          }
        }
        await open(LoginScreen(onAuthenticated: () {}));
        await check('login');
        await open(const ApexDemoScreen());
        await check('home');
        final mission = find.text('نقشهٔ مأموریت‌های امروز');
        await Scrollable.ensureVisible(tester.element(mission), alignment: .04);
        await tester.pumpAndSettle();
        await check('mission');
        for (final (label, key) in [('برنامه شخصی','plan'), ('گزارش','report'), ('پیشرفت','progress'), ('حساب','account')]) {
          await tester.tap(find.descendant(of: find.byKey(const ValueKey('apex-offline-navigation')), matching: find.text(label)));
          await tester.pumpAndSettle();
          await check(key);
        }
        expect((await SharedPreferences.getInstance()).getString('apex360_offline_v1'), fixture);
      });
    }
  }
}
