import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taranom_hamdeli/screens/apex_demo_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taranom_hamdeli/services/plan_reminders.dart';

void main() {
  test('one review date per source and day without assigning times to untimed tasks',(){
    final today = DateTime(2026,12,12);
    final rows = [
      {'date':'2026-12-12'}, {'date':'2026-12-12'},
      {'date':'2026-12-11'}, {'date':'2026-12-13','done':true},
      {'date':'2026-12-14','startMinute':'۱۷:۴۰','plannedMinutes':25},
      {'date':'2026-12-15','startMinute':900,'plannedMinutes':0},
      {'date':'2026-13-32'}
    ];
    expect(reviewDates(rows, now:today),['2026-12-12','2026-12-15']);
    expect(reviewDates([{'due':'2026-12-12'}, {'due':'2026-12-13','completed':true}],
        advisor:true, now:today),['2026-12-12']);
    expect(personalSlots(rows).single.minute,1060);
    expect(rows[4].containsKey('id'),false);
  });
  test('weekly portal minutes and legacy Persian times use local weekdays', () {
    final slots = counselorSlots({
      'id': 42,
      'schedule': [
        ['سه‌شنبه', 600, 645, 'علوم'],
        ['سه شنبه', '۱۶:۰۵', '١٦:٣٠', 'زبان'],
        ['شنبه', '۲۴:۳۰', '۲۵:۰۰', 'نامعتبر']
      ]
    });
    expect(slots.map((s) => s.duration), [45, 25]);
    final day = DateTime(2026, 12, 15);
    expect(slots.first.onDay(day), DateTime(2026, 12, 15, 10));
    expect(slots.first.onDay(day.add(const Duration(days: 7))),
        DateTime(2026, 12, 22, 10));
    expect(slots.first.onDay(day.add(const Duration(days: 1))), isNull);
    expect(slots.first.alarm.containsKey('subject'), false);
  });
  test(
      'a personal edit keeps identity, completion and untimed tasks remove alarms',
      () {
    final row = {
      'id': 'a',
      'title': 'درس',
      'date': '2026-12-15',
      'plannedMinutes': 25,
      'startMinute': 600
    };
    final initial = personalSlots([row]).single;
    final edited = personalSlots([
      {...row, 'startMinute': 800}
    ]).single;
    expect(edited.id, initial.id);
    expect(edited.minute, 800);
    expect(
        personalSlots([
          {...row, 'done': true},
          {...row, 'startMinute': null}
        ]),
        isEmpty);
    expect(unusualStudyPace(15, 60), true);
    expect(unusualStudyPace(45, 15), false);
  });
  testWidgets(
      'a first-time offline student starts from home and can save an unusual report',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: ApexDemoScreen()));
    await tester.pumpAndSettle();
    expect(find.text('شروع مطالعه'), findsOneWidget);
    await tester.tap(find.text('ثبت گزارش'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'نام درس'), 'علوم');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'دقیقه مطالعه'), '۱۵');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'تعداد تست'), '۶۰');
    await tester.pump();
    expect(find.textContaining('اگر عددها درست‌اند'), findsOneWidget);
    final save = find.text('ذخیره گزارش روی گوشی');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save.hitTestable());
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    final report =
        jsonDecode(prefs.getString('apex360_offline_v1')!)['reports'].single;
    expect([report['minutes'], report['tests']], [15, 60]);
  });
  testWidgets('report follows the timed task even when an untimed task was added last', (tester) async {
    final now = DateTime.now();
    final task = {'date': now.toIso8601String().substring(0, 10), 'done': false, 'plannedMinutes': 25};
    SharedPreferences.setMockInitialValues({
      'apex360_offline_v1': jsonEncode({
        'tasks': [
          {...task, 'title': 'زبان'},
          {...task, 'title': 'زیست', 'id': 'bio', 'startMinute': now.hour * 60 + now.minute},
        ],
        'reports': [],
      })
    });
    await tester.pumpWidget(const MaterialApp(home: ApexDemoScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ثبت گزارش'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.widgetWithText(TextField, 'نام درس')).controller!.text, 'زیست');
  });

}
