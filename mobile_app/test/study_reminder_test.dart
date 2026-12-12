import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taranom_hamdeli/screens/study_reminder_screen.dart';

void main() {
  test('uses next meeting before unfinished tasks and missing reports', () {
    final now = DateTime(2026, 12, 11, 9);
    final first = now.add(const Duration(hours: 2));
    expect(suggestReminder(now, meetings: [now, first.add(const Duration(hours: 1)), first], unfinished: 2, reported: false).at,
      first.subtract(const Duration(minutes: 10)));
    expect(suggestReminder(now, meetings: [], unfinished: 2, reported: true).message, contains('تکلیف'));
    expect(suggestReminder(now, meetings: [], unfinished: 0, reported: false).message, contains('ثبت نکرده'));
  });

  testWidgets('sets and cancels a private scoped reminder with the selected device sound', (t) async {
    const channel = MethodChannel('apex360/focus');
    final updates = <Map>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'planOptions') return {'enabled':true,'allowed':true,'exact':true,'sound':'default'};
      if (call.method == 'studyStatus') return 0;
      updates.add(call.arguments as Map);
      return updates.last['at'] == null ? 'off' : 'scheduled';
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await t.pumpWidget(const MaterialApp(home: StudyReminderScreen(scope: 'fixture', suggestion: (message: 'یادآور', at: null))));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('تنظیم یادآور'));
    await t.tap(find.text('تنظیم یادآور'));
    await t.pumpAndSettle();
    expect(updates.single['scope'], 'fixture');
    expect(updates.single.containsKey('voice'), false);
    expect(updates.single['at'], greaterThan(DateTime.now().millisecondsSinceEpoch));
    await t.ensureVisible(find.text('لغو یادآور'));
    await t.tap(find.text('لغو یادآور'));
    await t.pumpAndSettle();
    expect(updates.last['at'], isNull);
  });
}
