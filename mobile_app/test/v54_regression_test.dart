import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taranom_hamdeli/screens/apex_demo_screen.dart';
import 'package:taranom_hamdeli/screens/apex_dashboard.dart';
import 'package:taranom_hamdeli/services/active_curriculum.dart';
import 'package:taranom_hamdeli/services/live_plan.dart';
import 'package:taranom_hamdeli/theme/education_profile.dart';

void main() {
  final now = DateTime(2026, 12, 12, 23, 59);
  final day = dayKey(now);
  final next = now.add(const Duration(minutes: 1));
  final tasks = <PlanMap>[
    for (final (i, name) in [
      'مطالعات اجتماعی',
      'علوم عمومی',
      'زیست‌شناسی',
      'هندسه',
      'مرور آزاد'
    ].indexed)
      {
        'date': day,
        'title': name,
        'startMinute': 720 + i * 30,
        'plannedMinutes': 25,
        'done': false
      }
  ];
  final plan = {
    'id': 91,
    'schedule': [
      ['شنبه', 500, 520, 'علوم'],
      ['شنبه', 520, 540, 'شیمی'],
      ['یکشنبه', 510, 530, 'فیزیک']
    ],
    'tasks': [
      {'index': 1, 'title': 'اجتماعی', 'due': day},
      {'index': 2, 'title': 'عربی', 'due': day}
    ]
  };
  final profile = ActiveCurriculum('پایه ۱۰', 'علوم تجربی', now: now);
  test('grade 10 switches track without reindexing personal or counselor slots',
      () {
    final original = jsonEncode([tasks, plan]);
    final rows = dailyPlan(now, tasks, plan, [], curriculum: profile);
    expect(rows.map((r) => r.subject),
        unorderedEquals(['زیست‌شناسی', 'مرور آزاد', 'شیمی', 'عربی']));
    final linked = rows.singleWhere((r) => r.subject == 'شیمی');
    expect(linked.ref, 'c-91-1');
    expect(PlanGoal(rows).total, 70);
    final alarms = reminderAgenda(profile, personal: tasks);
    expect(alarms.slots.map((s) => s.id),
        rows.where((r) => r.task != null).map((r) => r.ref));
    final central = reminderAgenda(profile, advisor: plan);
    expect(central.slots.map((s) => s.id), ['c-91-1', 'c-91-2']);
    expect(central.reviews, [day]);
    final maths = ActiveCurriculum('دهم', 'ریاضی فیزیک', now: now);
    expect(
        dailyPlan(now, tasks, plan, [], curriculum: maths)
            .map((r) => r.subject),
        unorderedEquals(['هندسه', 'مرور آزاد', 'شیمی', 'عربی']));
    expect(jsonEncode([tasks, plan]), original);
  });
  test('legacy minutes remain visible outside the goal and at midnight', () {
    final report = {
      'subject': 'علوم عمومی',
      'minutes': 20,
      'date': day,
      'live': {'day': day, 'ref': 'p-legacy-$day-750-1'}
    };
    final rows = dailyPlan(now, tasks, plan, [report], curriculum: profile);
    expect(rows.singleWhere((r) => r.free).studied, 20);
    expect(PlanGoal(rows).credited, 0);
    final tomorrow = ActiveCurriculum('دهم', 'تجربی', now: next);
    expect(
        dailyPlan(next, tasks, plan, [report], curriculum: tomorrow)
            .single
            .subject,
        'فیزیک');
    expect(reminderAgenda(tomorrow, personal: tasks).slots, isEmpty);
    final old = dailyPlan(now, tasks, plan, [report], curriculum: tomorrow);
    expect(old.singleWhere((r) => r.subject == 'علوم عمومی').studied, 20);
  });
  test('explicit free is respected, stale and ambiguous matches are rejected',
      () {
    final rows = [LiveRow(day, 'p-1', 'شیمی'), LiveRow(day, 'c-2-0', 'شیمی')];
    expect(reportTarget(rows, day, 'شیمی', ''), isNull);
    expect(reportTarget(rows, day, 'شیمی', 'p-1'), same(rows.first));
    expect(() => reportTarget(rows, day, 'شیمی', null), throwsArgumentError);
    expect(() => reportTarget(rows, day, 'شیمی', 'p-2'), throwsArgumentError);
    expect(() => reportTarget(rows, dayKey(next), 'شیمی', 'p-1'),
        throwsArgumentError);
  });
  test('school aliases, compound names and custom topics remain distinct', () {
    expect(learningIdentity('۱۰', 'ریاضی', {'studentGrade': 'نهم'}).$1, 'دهم');
    for (final n in [
      'اجتماعي',
      'علوم تجربی',
      'علوم فصل ۳',
      'مطالعات‌ اجتماعی نهم',
      'علوم · فیزیک'
    ]) {
      expect(profile.allows(n), false, reason: n);
    }
    expect(profile.allows('زبان انگلیسی'), true);
    expect(ActiveCurriculum('دهم', 'انسانی').allows('علوم و فنون ادبی'), true);
    expect(ActiveCurriculum('نهم', '').allows('علوم'), true);
  });
  testWidgets('v53 old subjects cannot leak from home into the report',
      (t) async {
    final today = dayKey(DateTime.now());
    final seed = jsonEncode({
      'studentName': 'رها',
      'studentGrade': '۱۰',
      'studentTrack': 'تجربی',
      'tasks': [
        for (final task in tasks) {...task, 'date': today, 'priority': 1}
      ],
      'reports': [
        {
          'subject': 'علوم',
          'date': today,
          'minutes': 9,
          'tests': 2,
          'mood': 3,
          'stress': 2,
          'satisfaction': 6
        }
      ]
    });
    SharedPreferences.setMockInitialValues({'apex360_offline_v1': seed});
    await t.pumpWidget(const MaterialApp(home: ApexDemoScreen()));
    await t.pumpAndSettle();
    final home = t.widget<ApexDashboard>(find.byType(ApexDashboard));
    expect(home.rows.map((r) => r.subject), ['زیست‌شناسی', 'مرور آزاد']);
    expect(home.momentum.todayMinutes, 9);
    await t.tap(find.text('گزارش'));
    await t.pumpAndSettle();
    await t.tap(find.text('اتصال گزارش به تکلیف برنامه'));
    await t.pumpAndSettle();
    expect(find.textContaining('علوم عمومی'), findsNothing);
    expect(find.textContaining('مطالعات اجتماعی'), findsNothing);
    expect(find.textContaining('زیست‌شناسی'), findsWidgets);
    expect(
        (await SharedPreferences.getInstance()).getString('apex360_offline_v1'),
        seed);
  });
}
