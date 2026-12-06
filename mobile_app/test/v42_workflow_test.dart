import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taranom_hamdeli/screens/conference_screen.dart';
import 'package:taranom_hamdeli/screens/login_screen.dart';

void main() {
  testWidgets('offline student opens the hub, compares reports and revisits a synthetic conversation', (tester) async {
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    FlutterSecureStorage.setMockInitialValues({'protected': 'original'});
    SharedPreferences.setMockInitialValues({'apex360_offline_v1': 'original'});
    await tester.pumpWidget(MaterialApp(home: LoginScreen(onAuthenticated: () => fail('Unexpected central session'))));
    Future<void> tap(String label) async {
      final target = find.text(label).last;
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    await tester.enterText(find.byType(TextField).first, ConferenceScreen.demoCode);
    await tester.enterText(find.byType(TextField).at(1), 'invalid');
    await tap('ورود با کد دانش‌آموزی');
    expect(find.text('رمز حساب نمونه درست نیست.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), ConferenceScreen.demoPassword);
    await tap('ورود با کد دانش‌آموزی');
    expect(find.text('برنامه و عملکرد امروز'), findsOneWidget);
    expect(find.text('آزمایشگاه یادگیری'), findsNothing);
    await tap('دریافت کردم');
    await tap('مرور لغت‌های زبان');
    await tap('افزودن گزارش عملکرد');
    await tester.enterText(find.byType(TextField), '۵');
    await tester.pumpAndSettle();
    await tap('ثبت گزارش نمونه');
    expect(find.text('برنامه ۲۰ دقیقه · عملکرد ۲۰ دقیقه'), findsOneWidget);
    await tap('مشاور نمونه · تمرین ضبط');
    await tap('برنامهٔ امروز و هفته');
    expect(find.textContaining('امروز · مشاور'), findsOneWidget);
    await back();
    await tap('جلسات مشاوره');
    expect(find.text('زمان ساختگی برای تمرین'), findsOneWidget);
    await back();
    await tap('بازخوردهای مشاور');
    expect(find.text('ریاضی · نمونه'), findsOneWidget);
    await back();
    await tester.enterText(find.byType(TextField), 'جلسه بعد');
    await tap('ارسال آزمایشی');
    await back();
    await tap('مشاور نمونه · تمرین ضبط');
    expect(find.text('جلسه بعد'), findsOneWidget);
    await back();
    await tap('بازتاب خصوصی مطالعه');
    await back();
    await tap('پیش‌نمایش خلاصهٔ خانواده');
    await back();
    await tap('آزمودن حرکت نقشه و تایمر');
    await tap('ثبت تمرین نمونه');
    await tap('زمان‌سنج نمونه');
    await tap('راهنمای زمان‌سنج');
    await tap('شروع تمرکز');
    expect(find.byTooltip('مکث'), findsOneWidget);
    await back();
    await back();
    await back();
    await tap('نمایش همایش · دادهٔ ساختگی');
    expect(find.text('برنامه ۲۰ دقیقه · عملکرد ۱۵ دقیقه'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('apex360_offline_v1'), 'original');
    expect(await const FlutterSecureStorage().readAll(), {'protected': 'original'});
  });

  testWidgets('lab selectors constrain the available exercise and explain a wrong answer', (tester) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: ConferenceScreen()));
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    await tap(find.text('شروع تمرین نمونه'));
    await tap(find.text('نقشهٔ تمرین معادله'));
    await tap(find.text('رصدخانهٔ پرانتز'));
    expect(find.text('2(x − 4) = 12'), findsOneWidget);
    for (var index = 0; index < 2; index++) {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    await tap(find.text('انتخاب تمرین'));
    for (final (index, option) in [(0,'فارسی'), (1,'زبان و ادبیات'), (2,'دستور'), (3,'پایه')]) {
      await tap(find.byType(DropdownButton<String>).at(index));
      await tap(find.text(option).last);
    }
    await tap(find.text('آزمون کوتاه'));
    await tap(find.text('بارید'));
    expect(find.textContaining('دربارهٔ باران خبری'), findsOneWidget);
    await tap(find.text('ادامه'));
    expect(find.text('۰ پاسخ درست از ۱'), findsOneWidget);
    await tap(find.textContaining('تمرین دوبارهٔ'));
    await tap(find.text('باران'));
    await tap(find.text('ادامه'));
    expect(find.text('۱ پاسخ درست از ۱'), findsOneWidget);
  });
}
