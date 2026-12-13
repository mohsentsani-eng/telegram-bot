import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taranom_hamdeli/screens/lesson_time.dart';

void main() {
  testWidgets(
      '24-hour wheel handles midnight, touch, clear and read-only state',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    int? start = 23 * 60 + 45;
    int length = 30;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: StatefulBuilder(
                builder: (_, update) => LessonTime(
                    start: start,
                    minutes: length,
                    onChanged: (s, m) => update(() {
                          start = s;
                          length = m;
                        }))))));
    expect(find.text('۲۳:۴۵'), findsOneWidget);
    expect(find.text('۰۰:۱۵'), findsOneWidget);
    expect(find.text('پایان در روز بعد'), findsOneWidget);
    await tester.tap(find.text('پایان'));
    await tester.pumpAndSettle();
    expect(find.byType(EditableText), findsNothing);
    tester.view.physicalSize = const Size(640, 320);
    await tester.pumpAndSettle();
    final wheel = find.byKey(const ValueKey('clock-دقیقه'));
    await tester.timedDrag(
        wheel, const Offset(0, -65), const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأیید ساعت'));
    await tester.pumpAndSettle();
    expect(length, greaterThan(30));
    expect(start, 1425);
    await tester.tap(find.byTooltip('حذف ساعت'));
    await tester.pumpAndSettle();
    expect(start, isNull);
    expect(find.text('––:––'), findsNWidgets(2));
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: LessonTime(start: 0, minutes: 60, onChanged: null))));
    expect(
        tester
            .widget<OutlinedButton>(find.byKey(const ValueKey('شروع')))
            .onPressed,
        isNull);
    expect(find.byTooltip('حذف ساعت'), findsNothing);
  });
}
