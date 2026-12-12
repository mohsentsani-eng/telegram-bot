import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taranom_hamdeli/screens/advisor_screen.dart';
import 'package:taranom_hamdeli/services/advisor_inbox.dart';

void main() {
  testWidgets('local advisor demo exchanges a message without writing the personal inbox', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: AdvisorScreen(onPlan: () {})));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('تنظیمات مشاور'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('آزمایش با دادهٔ ساختگی'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'پیام تمرینی');
    await tester.tap(find.byTooltip('ارسال آزمایشی'));
    await tester.pumpAndSettle();
    expect(find.text('پیام تمرینی'), findsOneWidget);
    expect(find.text('پاسخ نمونه: پیام تمرینی‌ات رسید.'), findsOneWidget);
    await tester.tap(find.text('جلسات مشاوره'));
    await tester.pumpAndSettle();
    expect(find.text('زمان ساختگی برای تمرین'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('پیام تمرینی'), findsNothing);
    expect(await AdvisorInbox('personal_voice').load(), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
