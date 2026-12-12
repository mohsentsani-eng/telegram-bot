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
      final target = label == 'ارسال آزمایشی' ? find.byTooltip(label) : find.text(label).last;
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
    expect(find.text('حساب نمونه · آفلاین'), findsOneWidget);
    await tap('برنامهٔ ارسالی مشاور');
    await tap('دریافت کردم');
    await tap('حل دو تمرین معادله');
    await tap('برنامهٔ شخصی');
    expect(find.text('برنامه شخصی روزانه'), findsOneWidget);
    await tap('مقایسه با عملکرد');
    expect(find.text('برنامه ۲۰ دقیقه · عملکرد ۱۵ دقیقه'), findsOneWidget);
    await tap('ثبت عملکرد امروز');
    expect(find.text('ثبت گزارش روزانه'), findsOneWidget);
    await tap('مشاور من');
    await tap('جلسات مشاوره');
    expect(find.text('زمان ساختگی برای تمرین'), findsOneWidget);
    await back();
    await tap('بازخوردهای مشاور');
    expect(find.text('ریاضی · نمونه'), findsOneWidget);
    await back();
    await tester.enterText(find.byType(TextField), 'جلسه بعد');
    await tap('ارسال آزمایشی');
    await tap('خانه');
    await tap('مشاور من');
    expect(find.text('جلسه بعد'), findsOneWidget);
    await tap('خانه');
    await tap('خلاصه برای خانواده');
    expect(find.byType(SelectableText), findsNothing);
    await tap('پیشنهاد قابل اشتراک مشاور');
    expect(tester.widget<SelectableText>(find.byType(SelectableText)).data, contains('زمان مناسب مرور'));
    await back();
    await tap('پیشرفت');
    await tap('حساب');
    await tap('خانه');
    await back();
    await tester.tap(find.byTooltip('تنظیمات'));
    await tester.pumpAndSettle();
    await tap('نمایش همایش · دادهٔ ساختگی');
    await tap('برنامهٔ ارسالی مشاور');
    expect(find.text('دریافت برنامه تأیید شد'), findsOneWidget);
    await tap('مشاور من');
    expect(find.text('جلسه بعد'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('apex360_offline_v1'), 'original');
    final records = await const FlutterSecureStorage().readAll();
    expect(records['protected'], 'original');
    expect(records.keys.where((k) => k != 'protected'), everyElement(contains('conference_student_v1')));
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
    await tester.pumpAndSettle();
    await tap(find.text('ابزارهای مطالعه و حال من'));
    await tap(find.text('آزمون و تمرین'));
    await tap(find.text('نقشهٔ تمرین معادله'));
    await tap(find.text('رصدخانهٔ پرانتز'));
    expect(find.text('2(x − 4) = 12'), findsOneWidget);
    for (var index = 0; index < 2; index++) {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    await tap(find.text('پایه و رشته'));
    await tap(find.text('هفتم'));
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
    await tap(find.text('نقشه یادگیری من'));
    await tap(find.widgetWithText(ListTile, 'علوم تجربی'));
    expect(find.text('سؤال تألیفی ترنم همدلی · مجموعهٔ ۲'), findsOneWidget);
    await tap(find.text('فلش‌کارت'));
    expect(find.textContaining('علوم تجربی'), findsWidgets);
  });
}
