import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taranom_hamdeli/screens/apex_demo_screen.dart';
import 'package:taranom_hamdeli/screens/apex_dashboard.dart';
import 'package:taranom_hamdeli/services/live_plan.dart';
import 'package:taranom_hamdeli/services/plan_choice.dart';
import 'package:taranom_hamdeli/services/focus_session.dart';

void main() {
  final now = DateTime(2026, 12, 12, 12);
  final today = dayKey(now);
  test('Jalali date, Saturday cutoff, free results and repeated sync ids', () {
    expect(localDay('۱۴۰۵/۰۹/۲۱'), today);
    expect(localDay('1405/9/21'), today);
    expect(weekStart(now), now.copyWith(hour: 0));
    final r = {
      'live': {'day': today, 'ref': 'p-12'},
      'event_id': 'one',
      'duration_minutes': 20
    };
    final rows = dailyPlan(
        now,
        [
          {
            'title': 'زبان',
            'plannedMinutes': 20,
            'id': '12',
            'date': '۱۴۰۵/۰۹/۲۱'
          },
          {'title': 'املا', 'date': '2026-12-11'},
          {'title': 'شیمی', 'date': '2026-12-13'},
        ],
        null,
        [
          r,
          r,
          {'subject': 'زبان', 'minutes': 5, 'date': today}
        ]);
    expect(rows.length, 2);
    expect(rows.first.complete, true);
    expect(PlanTotals(rows).studied, 25);
    expect(chooseStudy(rows, now), isNull);
  });
  test('no guess, actual clock, overdue work, exam, review, advice and mood',
      () {
    final a = LiveRow(today, 'p-a', 'زبان', minutes: 30);
    final b = LiveRow(today, 'p-b', 'شیمی', minutes: 12);
    final coach = LiveRow(today, 'c-2-0', 'زیست',
        description: 'توصیه: اول این درس', minutes: 35);
    final late = LiveRow(today, 'p-c', 'هنر', start: 500, minutes: 20);
    final current = LiveRow(today, 'p-d', 'ورزش', start: 710, minutes: 30)
      ..studied = 12;
    expect(chooseStudy([], now), isNull);
    expect(chooseStudy([a, b], now, review: {'شیمی'})!.row, b);
    expect(
        chooseStudy([a, b], now,
                recent: [LiveRow('2026-12-11', 'p-old', 'شیمی', minutes: 20)])!
            .row,
        b);
    expect(
        chooseStudy([a, b], now,
                recent: [LiveRow('2026-11-11', 'p-old', 'شیمی', minutes: 20)])!
            .row,
        a);
    expect(
        chooseStudy([a, b], now,
                upcoming: [
                  LiveRow('2026-12-13', 'p-ex', 'شیمی', topic: 'امتحان')
                ])!
            .reason,
        contains('آزمون'));
    expect(chooseStudy([a, b], now, gentle: true)!.minutes, 5);
    expect(chooseStudy([a, b], now, gentle: true)!.row, b);
    expect(chooseStudy([a, b, coach], now)!.reason, contains('مشاورت'));
    expect(chooseStudy([coach, late], now)!.row, late);
    expect(chooseStudy([late, current], now)!.minutes, 18);
    current.studied = 30;
    expect(chooseStudy([late, current], now)!.row, late);
  });
  test(
      'timer keeps day and occurrence after restart; changing subject breaks link',
      () {
    final session =
        FocusSession.start(15, now, subject: 'علوم', day: today, ref: 'p-1');
    final restored =
        FocusSession.decode(session.pause(now).encode()).resume(now);
    expect((restored.day, restored.ref), (today, 'p-1'));
    expect(restored.withSubject('زبان').ref, isNull);
  });
  const key = 'apex360_offline_v1';
  Future<void> start(WidgetTester t, List<PlanMap> tasks) async {
    t.view.physicalSize = const Size(1024, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({
      key: jsonEncode({'tasks': tasks, 'reports': []})
    });
    await t.pumpWidget(const MaterialApp(home: ApexDemoScreen()));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f.first);
    await t.pumpAndSettle();
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

  testWidgets(
      'board edits, move, home, report and deletion use the same local day',
      (t) async {
    await start(t, []);
    final d = (DateTime.now().weekday + 1) % 7;
    final other = (d + 1) % 7;
    Future<void> click(String text) => tap(t, find.text(text));
    Future<void> cell(int col) => tap(t, find.byKey(ValueKey('cell-$col-0')));
    List<LiveRow> dashboard() =>
        t.widget<ApexDashboard>(find.byType(ApexDashboard)).rows;
    expect(dashboard(), isEmpty);
    await click('برنامه من');
    await cell(d);
    await t.enterText(find.byKey(const ValueKey('درس')), 'علوم');
    await click('ذخیره در جدول');
    await click('خانه');
    final id = dashboard().single.ref;
    await click('برنامه من');
    await cell(d);
    await t.enterText(find.byKey(const ValueKey('درس')), 'زبان');
    await click('ذخیره در جدول');
    await click('خانه');
    expect(dashboard().single.subject, 'زبان');
    await click('پیشرفت');
    await tap(t, find.textContaining('عملکرد امروز ·'));
    expect(find.text('زبان'), findsWidgets);
    await click('گزارش');
    await tap(t, find.textContaining('عملکرد امروز ·'));
    expect(find.text('زبان'), findsWidgets);
    await click('برنامه من');
    await cell(d);
    await click('جابه‌جایی');
    await cell(other);
    await click('انتقال به این خانه');
    await click('خانه');
    expect(dashboard(), isEmpty);
    await click('برنامه من');
    await cell(other);
    await click('جابه‌جایی');
    await cell(d);
    await click('انتقال به این خانه');
    await click('خانه');
    expect(dashboard().single.ref, id);
    await click('برنامه من');
    await cell(d);
    await click('حذف از برنامه');
    await click('حذف');
    await click('خانه');
    expect(dashboard(), isEmpty);
    expect(t.takeException(), isNull);
  });
  testWidgets(
      'suggestion starts the exact duplicate subject; resumed timer credits only it',
      (t) async {
    final day = dayKey(DateTime.now());
    await start(t, [
      for (final id in ['1', '2'])
        {
          'title': 'زبان',
          'topic': 'درس $id',
          'id': id,
          'plannedMinutes': 25,
          'priority': id == '2' ? 1 : 2,
          'date': day
        }
    ]);
    await tap(t, find.text('ابزارهای مطالعه و حال من'));
    await tap(t, find.text('شروع پنج‌دقیقه‌ای'));
    final prefs = await SharedPreferences.getInstance();
    const timer = 'apex360_focus_v1_challenge_personal';
    final session = FocusSession.decode(prefs.getString(timer)!);
    expect(session.ref, 'p-2');
    await t.pumpWidget(const SizedBox.shrink());
    await prefs.setString(
        timer,
        FocusSession(
                total: 300, paused: 0, subject: 'زبان', day: day, ref: 'p-2')
            .encode());
    await t.pumpWidget(const MaterialApp(home: ApexDemoScreen()));
    await t.pumpAndSettle();
    await tap(t, find.text('ابزارهای مطالعه و حال من'));
    await tap(t, find.text('شروع پنج‌دقیقه‌ای'));
    await tap(t, find.text('انتقال ۵ دقیقه به گزارش'));
    await tap(t, find.text('ذخیره گزارش روی گوشی'));
    await tap(t, find.text('خانه'));
    final board = t.widget<ApexDashboard>(find.byType(ApexDashboard));
    expect(board.momentum.todayMinutes, 5);
    expect(board.rows.singleWhere((r) => r.ref == 'p-2').studied, 5);
    expect(board.rows.singleWhere((r) => r.ref == 'p-1').studied, 0);
    expect(prefs.containsKey(timer), false);
  });
}
