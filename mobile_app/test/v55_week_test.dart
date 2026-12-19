import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taranom_hamdeli/screens/live_plan_sheet.dart';
import 'package:taranom_hamdeli/services/active_curriculum.dart';
import 'package:taranom_hamdeli/services/live_plan.dart';

void main() {
  final now = DateTime(2026, 12, 14, 12),
      day = dayKey(now),
      first = weekStart(now);
  test('alarm action only resumes the current matching occurrence',(){
    final rows=dailyPlan(now,[{'id':'one','title':'شیمی','date':day,
      'plannedMinutes':25,'startMinute':720}],null,[]);
    final request={'id':'p-one','start':now.millisecondsSinceEpoch};
    expect(alarmTarget(rows,request,now),same(rows.single));
    expect(alarmTarget(rows,{...request,'id':'p-wrong'},now),isNull);
    expect(alarmTarget(rows,{...request,'start':0},now),isNull);
    expect(alarmTarget(rows,request,now.add(const Duration(minutes:25))),isNull);
    rows.single.studied=25;
    expect(alarmTarget(rows,request,now),isNull);
  });
  test(
      'Saturday to Friday excludes a legacy subject even on earlier days of this week',
      () {
    final curriculum = ActiveCurriculum('دهم', 'تجربی', now: now);
    final old = shiftDay(first, -7);
    final tasks = [
      for (final d in [first, old])
        <String, dynamic>{
          'id': dayKey(d),
          'date': dayKey(d),
          'title': 'مطالعات اجتماعی ۹',
          'plannedMinutes': 60
        }
    ];
    final live = {'ref': 'p-${dayKey(first)}', 'day': dayKey(first)};
    final plan = {
      'id': 4,
      'schedule': [
        ['شنبه', 610, 640, 'اجتماعی'],
        ['شنبه', 700, 740, 'شیمی']
      ]
    };
    final rows = dailyPlan(
        first,
        tasks,
        plan,
        [
          {
            'subject': 'مطالعات اجتماعی',
            'event_id': 'old',
            'minutes': 12,
            'live': live
          }
        ],
        curriculum: curriculum);
    expect(rows.where((r) => !r.free).single.ref, 'c-4-1');
    expect(rows.singleWhere((r) => r.archived).studied, 12);
    expect(PlanTotals(rows).minutes, 40);
    expect(dailyPlan(old, tasks, plan, [], curriculum: curriculum).length, 3);
    expect(tasks.length, 2);
    expect(curriculum.allows('علوم و فنون ادبی'), false);
    expect(
        ActiveCurriculum('دهم', 'انسانی', now: now).allows('علوم و فنون ادبی'),
        true);
  });
  test(
      'actual, capped target credit and plan reconcile to 303, 243 and 499 with a replay',
      () {
    final lessons = [
      {'id': 'a', 'date': day, 'title': 'شیمی', 'plannedMinutes': 243},
      {'id': 'b', 'date': day, 'title': 'ریاضی', 'plannedMinutes': 256}
    ];
    final saved = {
      'event_id': 'e',
      'timer_id': 't',
      'duration_minutes': 273,
      'subject': 'شیمی',
      'live': {'day': day, 'ref': 'p-a', 'answered': 2}
    };
    final rows = dailyPlan(now, lessons, null, [
      saved,
      {...saved, 'event_id': 'other'},
      saved,
      {'date': day, 'minutes': 30, 'subject': 'فارسی'}
    ]);
    final t = PlanTotals(rows);
    expect((t.credited, t.studied, t.minutes), (243, 303, 499));
    expect((t.extra, t.freeMinutes, t.answered), (30, 30, 2));
    expect(t.extra + t.freeMinutes + t.credited, t.studied);
    expect(rows.singleWhere((r) => r.ref == 'p-a').eventIds, {'e'});
  });
  test(
      'overdue after the end, not at the start; partial credit stays below 100',
      () {
    final r = LiveRow(day, 'p-1', 'ریاضی',
        start: 700, minutes: 30, tests: 1000, written: 2);
    expect(r.stateAt(now), LessonState.upcoming);
    r
      ..studied = 30
      ..solved = 999
      ..answered = 2;
    expect(r.percent, 99);
    expect(r.stateAt(now), LessonState.partial);
    expect(r.stateAt(DateTime(2026, 12, 14, 12, 10)), LessonState.overdue);
    r.solved++;
    expect(r.stateAt(now), LessonState.done);
    expect(r.percent, 100);
  });
  testWidgets('a week spanning two Persian months leaves the first cell accessible',
      (tester) async {
    final start = DateTime(2026, 12, 19);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final size in [const Size(320, 420), const Size(640, 218)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: Directionality(
          textDirection: TextDirection.rtl,
          child: LivePlanSheet(
            days: {for(int i=0;i<7;i++) shiftDay(start,i): <LiveRow>[]},
            anchor: start, weekly: true, minimum: 4, onAdvisor: () {},
            onChange: (_, __) {}, onNew: () {}, onAdd: (_) async {},
            change: (_) async => true, onEdit: (_) {},
            onFocus: (_) {}, onReport: (_) {},
          ),
        )),
      ));
      await tester.pumpAndSettle();
      final cell = find.byKey(const ValueKey('cell-0-0'));
      await tester.ensureVisible(cell);
      await tester.pumpAndSettle();
      expect(cell.hitTestable(at: const Alignment(0, -.7)), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
      'one weekly cell opens focus, reporting and feedback for the exact lesson',
      (tester) async {
    final today = DateTime.now(), start = weekStart(today);
    final r = LiveRow(dayKey(today), 'c-4-1', 'شیمی',
        minutes: 30, tests: 12, written: 3)
      ..studied = 15;
    final days = {
      for (int i = 0; i < 7; i++)
        shiftDay(start, i): <LiveRow>[
          if (dayKey(shiftDay(start, i)) == r.day) r
        ]
    };
    final actions = <String>[];
    tester.view.physicalSize = const Size(1024, 840);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Directionality(
                textDirection: TextDirection.rtl,
                child: LivePlanSheet(
                    days: days,
                    anchor: today,
                    weekly: true,
                    minimum: 4,
                    onChange: (_, w) => actions.add('day'),
                    onNew: () {},
                    onAdd: (_) async {},
                    change: (_) async => true,
                    onEdit: (_) {},
                    onAdvisor: () => actions.add('advisor'),
                    onFocus: (row) => actions.add('start-${row.ref}'),
                    onReport: (row) => actions.add('report-${row.ref}'),
                    onFeedback: (row) =>
                        actions.add('feedback-${row.ref}'))))));
    for (final label in ['شروع مطالعه', 'ثبت مطالعه', 'بازخورد مشاور']) {
      await tester.tap(find.text('شیمی'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('برنامهٔ مشاور'));
    await tester.tap(find.text('برنامهٔ زنده'));
    expect(actions,
        ['start-c-4-1', 'report-c-4-1', 'feedback-c-4-1', 'advisor', 'day']);
  });
}
