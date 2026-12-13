import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:taranom_hamdeli/screens/report_task_picker.dart';
import 'package:taranom_hamdeli/services/focus_session.dart';
import 'package:taranom_hamdeli/services/live_plan.dart';
import 'package:taranom_hamdeli/services/plan_insights.dart';
import 'package:taranom_hamdeli/services/study_activity_store.dart';
import 'package:taranom_hamdeli/theme/education_profile.dart';

void main() {
  test('center tenth grade overrides earlier profile without erasing history',
      () {
    final old = {'studentGrade': 'نهم', 'studentTrack': 'انسانی'};
    final (grade, track) = learningIdentity('پایه ۱۰', 'علوم تجربی', old);
    final choices = curriculumSubjects(grade, track);
    expect(choices, containsAll(['زیست‌شناسی', 'عربی', 'جغرافیای ایران']));
    expect(choices, isNot(contains('مطالعات اجتماعی')));
    expect(choices, isNot(contains('زمین‌شناسی')));
    expect(learningIdentity('۱۰', '', old).$2, isEmpty);
    expect(learningIdentity('', '', old).$1, 'نهم');
    expect(old['studentGrade'], 'نهم');
    expect(curriculumSubjects('دهم', 'ریاضی فیزیک'), isNot(contains('حسابان')));
    expect(curriculumSubjects('دهم', 'علوم انسانی'), contains('منطق'));
  });
  test(
      'school and personal targets use the same dated sheet and cap extra time per row',
      () {
    final date = DateTime(2026, 3, 21);
    final day = dayKey(date);
    final rows = dailyPlan(date, [
      {'date': day, 'title': 'ریاضی', 'id': 7, 'plannedMinutes': 20}
    ], {
      'id': 5,
      'schedule': [
        ['شنبه', '08:00', '08:30', 'ریاضی']
      ],
      'tasks': [
        {'title': 'زبان', 'index': 3, 'due': '۱۴۰۵/۱/۱', 'plannedMinutes': 10}
      ]
    }, [
      {
        'subject': 'ریاضی',
        'live': {'day': day, 'ref': 'c-5-0'},
        'minutes': 45
      },
      {'subject': 'مطالعات اجتماعی', 'date': day, 'minutes': 50},
      {'subject': 'عربی', 'date': '2026-03-20', 'minutes': 60},
    ]);
    final goal = PlanGoal(rows);
    expect([goal.advisor, goal.personal, goal.credited], [40, 20, 30]);
    expect(rows.singleWhere((r) => r.free).studied, 50);
    expect(rows.singleWhere((r) => r.ref == 'p-7').studied, 0);
    expect(rows.any((r) => r.subject == 'عربی'), false);
  });
  test('insights distinguish missed time, free work and future sessions', () {
    final now = DateTime(2026, 12, 12, 10);
    final data = PlanInsights(
        now,
        (date) => [
              if (date.isBefore(shiftDay(now, 0))) ...[
                LiveRow(dayKey(date), 'p-1', 'ریاضی', minutes: 30)
                  ..studied = 28,
                LiveRow(dayKey(date), 'p-2', 'شیمی', minutes: 20)..studied = 4,
              ] else
                LiveRow(dayKey(date), 'p-1', 'ریاضی', minutes: 90, start: 780),
              LiveRow(dayKey(date), '', 'شیمی')..studied = 10
            ]);
    expect(data.strong, ('ریاضی', 93));
    expect(data.behind, ('شیمی', 20));
    expect([data.minutes, data.previous, data.days], [262, 294, 7]);
  });
  test('paused timer can be transmitted once per student even after restore',
      () async {
    FlutterSecureStorage.setMockInitialValues({});
    final now = DateTime(2026, 12, 12, 9);
    final start = FocusSession.start(20, now, subject: 'علوم');
    final timer = FocusSession.decode(start.pause(now).encode())
        .resume(now)
        .withSubject('فیزیک');
    expect(timer.timerId, isNotNull);
    expect(timer.timerId, start.timerId);
    final store = StudyActivityStore();
    Future<void> record(int id, String? timerId) => store.add(
        studentId: id,
        subject: 'فیزیک',
        activityType: 'study',
        durationMinutes: 20,
        testCount: 0,
        timerId: timerId);
    await Future.wait([
      record(7, start.timerId),
      record(7, timer.timerId),
      record(8, timer.timerId)
    ]);
    await record(7, null);
    expect(await store.read(7), hasLength(2));
    expect(await store.read(8), hasLength(1));
  });
  testWidgets('small RTL phone can reach final long task and choose free study',
      (t) async {
    t.view.physicalSize = const Size(320, 530);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    LiveRow? choice;
    final rows = List.generate(
        16,
        (i) => LiveRow('2026-12-12', 'c-3-$i', 'ریاضی',
            topic: 'مرور و حل تمرین با توضیحات بلند · بخش $i',
            start: 500 + 10 * i));
    await t.pumpWidget(MaterialApp(
        home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
                body: ReportTaskPicker(
                    rows: rows,
                    selected: rows.first,
                    onChanged: (r) => choice = r)))));
    Future<void> open() async {
      await t.tap(find.text('اتصال گزارش به تکلیف برنامه'));
      await t.pumpAndSettle();
    }

    await open();
    final last = find.textContaining('بخش 15');
    await t.scrollUntilVisible(last, 250,
        scrollable: find.byType(Scrollable).last);
    await t.ensureVisible(last);
    await t.pumpAndSettle();
    await t.tap(last);
    await t.pumpAndSettle();
    expect(choice?.ref, 'c-3-15');
    await open();
    await t.tap(find.text('مطالعهٔ آزاد'));
    await t.pumpAndSettle();
    expect(choice, isNull);
    expect(t.takeException(), isNull);
  });
}
