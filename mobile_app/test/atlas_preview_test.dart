import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:taranom_hamdeli/screens/advisor_screen.dart';
import 'package:taranom_hamdeli/services/mobile_auth_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taranom_hamdeli/screens/apex_demo_screen.dart';
import 'package:taranom_hamdeli/screens/login_screen.dart';
import 'package:taranom_hamdeli/screens/focus_screen.dart';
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
        if (size.width == 320) {
          tester.view.padding = const FakeViewPadding(bottom: 32);
          tester.platformDispatcher.textScaleFactorTestValue = 1.4;
          addTearDown(tester.view.resetPadding);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        }
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final day = DateTime.now().toIso8601String().substring(0, 10);
        final fixture = jsonEncode({
          'studentName': 'رها', 'studentGrade': '۹', 'studentTrack': '',
          'tasks': [{'date': day, 'title': 'علوم','topic':'نیرو و حرکت','plannedTests':8,'plannedWritten':2, 'id':'science','startMinute':960,'done': false, 'plannedMinutes': 25},
            {'date': day, 'title': 'ریاضی','topic':'معادله','plannedTests':12,'plannedWritten':4, 'id':'math','startMinute':1020,'done': false, 'plannedMinutes': 20},
            {'date': day, 'title': 'ادبیات فارسی','id':'reading','startMinute':910, 'done': true, 'plannedMinutes': 15}],
          'reports': [{'date': day, 'subject': 'علوم','live':{'day':day,'ref':'p-science','answered':1}, 'minutes': 15, 'tests': 3, 'satisfaction': 7, 'mood': 3, 'stress': 2}],
        });
        FlutterSecureStorage.setMockInitialValues({});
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
          if (capture && (size.width == 390 || (size.width == 320 && ['home','focus','login','report','advisor-account','plan','week'].contains(page)))) {
            final context = tester.element(find.byType(Scaffold).first);
            for (final image in tester.widgetList<Image>(find.byType(Image))) {
              await tester.runAsync(() => precacheImage(image.image, context));
            }
            await tester.pumpAndSettle();
            await expectLater(find.byKey(boundary), matchesGoldenFile('captures/${size.width == 320 ? 'compact-' : ''}${dark ? "dark" : "light"}-$page.png'));
          }
        }
        await open(const FocusScreen(scope: 'atlas', transient: true, intendedTask: 'مرور علوم'));
        await check('focus');
        await open(LoginScreen(onAuthenticated: () {}));
        await check('login');
        await open(const ApexDemoScreen());
        await check('home');
        for (final (label, key) in [('برنامه من','plan'), ('گزارش','report'), ('پیشرفت','progress')]) {
          await tester.tap(find.descendant(of: find.byKey(const ValueKey('apex-offline-navigation')), matching: find.text(label)));
          await tester.pumpAndSettle();
          await check(key);
          if(key=='plan'){
            await tester.tap(find.text('هفته').first);
            await tester.pumpAndSettle();
            await check('week');
          }
        }
        final mission = find.text('نقشهٔ مأموریت‌های امروز');
        await Scrollable.ensureVisible(tester.element(mission), alignment: .04);
        await tester.pumpAndSettle();
        await check('mission');
        await Scrollable.ensureVisible(tester.element(find.text('اولین قدم')), alignment: .24);
        await tester.pumpAndSettle();
        await check('medals');
        await tester.tap(find.text('حساب'));
        await tester.pumpAndSettle();
        await check('account');
        await tester.tap(find.text('مشاور من'));
        await tester.pumpAndSettle();
        await check('advisor');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        if (const String.fromEnvironment('API_BASE_URL').isNotEmpty) {
          final origin = Uri.parse(const String.fromEnvironment('API_BASE_URL')).origin;
          FlutterSecureStorage.setMockInitialValues({
            'mobile_session_origin': origin, 'mobile_access_token': 'fixture', 'cached_student_id': '41',
          });
          final auth = MobileAuthService(client: MockClient((req) async {
            final data = switch (req.url.path.split('/').last) {
              'counselor' => {'assignment': {'id': 7, 'name': 'مشاور آزمایشی'},
                              'plan': {'id': 1, 'title': 'برنامهٔ مرور علوم'}},
              'messages' => {'assignment_id': 7, 'messages': [
                {'id': 11, 'author': 'counselor', 'text': 'تمرین امروز چطور پیش رفت؟', 'read_at': null,'created_at':'2026-12-10 15:10:00'},
                {'id':10,'author':'student','text':'با یک نوبت کوتاه شروع کردم. الان تمرکزم بهتره.','read_at':'2026-12-10 15:08:00','created_at':'2026-12-10 15:07:00'},
                {'id':9,'author':'counselor','text':'سلام رها، برنامهٔ این هفته رو فرستادم. امروز از مرور علوم شروع کنیم؟','read_at':'2026-12-10 15:05:00','created_at':'2026-12-10 15:04:00'}
              ]},
              'feedback' => {'feedback': [{'subject': 'علوم', 'message': 'مثال دوم را دوباره مرور کن.'}]},
              _ => throw StateError('Unexpected fixture request'),
            };
            return http.Response.bytes(utf8.encode(jsonEncode(data)), 200,
                headers: {'content-type': 'application/json; charset=utf-8'});
          }));
          await open(AdvisorScreen(auth: auth, studentId: 41, onPlan: () {}));
          expect(find.text('تمرین امروز چطور پیش رفت؟'), findsOneWidget);
          await check('advisor-account');
          await tester.tap(find.text('بازخوردهای مشاور'));
          await tester.pumpAndSettle();
          expect(find.text('مثال دوم را دوباره مرور کن.'), findsOneWidget);
          await check('feedback');
        }
        expect((await SharedPreferences.getInstance()).getString('apex360_offline_v1'), fixture);
      });
    }
  }
}
