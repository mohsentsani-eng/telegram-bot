import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taranom_hamdeli/screens/apex_dashboard.dart';
import 'package:taranom_hamdeli/screens/focus_screen.dart';
import 'package:taranom_hamdeli/services/plan_reminders.dart';
import 'package:taranom_hamdeli/services/study_momentum.dart';
import 'package:taranom_hamdeli/theme/apex_components.dart';
import 'package:taranom_hamdeli/theme/appearance.dart';
import 'package:taranom_hamdeli/theme/day_timeline.dart';

void main() {
  testWidgets(
      'timeline orders sources, handles midnight and leaves untimed work open',
      (tester) async {
    var opened = false;
    var toggled = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DayTimeline(
      now: DateTime(2026, 12, 12, 23, 55),
      personal: const [
        {'title': 'ادبیات', 'startMinute': '۲۳:۵۰', 'plannedMinutes': 25},
        {
          'title': 'علوم',
          'startMinute': 540,
          'plannedMinutes': 20,
          'done': true
        },
      ],
      slots: const [
        StudySlot('p-1', 'ادبیات', 1430, 25),
        StudySlot('a-2', 'جبر', 600, 40, weekday: 6),
      ],
      homework: const [
        {'title': 'زبان'}
      ],
      onToggle: (task, value) => toggled = task['title'] == 'علوم' && !value,
      onAdvisor: () => opened = true,
    ))));
    expect(find.text('ادبیات'), findsOneWidget);
    expect(find.text('۰۰:۱۵'), findsOneWidget);
    expect(find.text('فردا'), findsOneWidget);
    expect(find.textContaining('نوبت الآن'), findsOneWidget);
    expect(find.textContaining('مشاور · بدون ساعت'), findsOneWidget);
    expect(find.textContaining('انجام شد'), findsOneWidget);
    final positions = ['علوم', 'جبر', 'ادبیات', 'زبان']
        .map((t) => tester.getCenter(find.text(t)).dy)
        .toList();
    expect(positions, orderedEquals(positions.toList()..sort()));
    await tester.tap(find.text('جبر'));
    await tester.tap(find.text('علوم'));
    expect(opened && toggled, isTrue);
  });
  test('lesson identity follows the subject and display numerals are Persian',
      () {
    expect(Lesson.of('مرور علوم'), Lesson.science);
    expect(Lesson.of('آزمون رياضي'), Lesson.math);
    expect(Lesson.of('فیزیک'), isNot(Lesson.of('شیمی')));
    expect(fa('۱2:٠٤'), '۱۲:۰۴');
    expect(latinDigits(fa('45')), '45');
  });

  testWidgets(
      'personal slots count once, advisor adds to the goal, companions respond gently',
      (tester) async {
    final guide = ValueNotifier<Appearance>(
        (style: ApexStyle.energetic, guide: ApexGuide.arman));
    addTearDown(guide.dispose);
    final now = DateTime(2026, 12, 12);
    final entries = StudyMomentum([(day: now, minutes: 12, tests: 0)], now);
    var opened = false;
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: [ScopedAppearance(guide)]),
        home: Scaffold(
            body: ListView(children: [
          ApexDashboard(
            studentName: 'رها',
            dateLabel: '۱۴۰۵/۰۹/۲۱',
            recentMood: 2,
            tasks: const [
              {'title': 'علوم', 'startMinute': 540, 'plannedMinutes': 25}
            ],
            slots: const [
              StudySlot('p-1', 'علوم', 540, 25),
              StudySlot('c-1', 'فارسی', 670, 15, weekday: 6)
            ],
            nextMinutes: 25,
            centralMinutes: 8,
            momentum: entries,
            onQuickStart: () {},
            onPlan: () {},
            onFocus: () {},
            onReport: () {},
            onToggleTask: (_, __) {},
            onMood: () {
              opened = true;
            },
          )
        ]))));
    await tester.pumpAndSettle();
    expect(find.textContaining('۲۰ از ۴۰ دقیقه'), findsOneWidget);
    expect(
        tester
            .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator))
            .value,
        .5);
    expect(find.byKey(const ValueKey('assets/guides/arman_tired.webp')),
        findsOneWidget);
    await tester.tap(find.byType(AvaCompanion));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('assets/guides/arman_serene.webp')),
        findsOneWidget);
    await tester.tap(find.text('حال امروز'));
    await tester.pumpAndSettle();
    expect(opened, true);
    guide.value = (style: ApexStyle.calm, guide: ApexGuide.hidden);
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets(
      'focus action clears the gesture area with large text on a short phone',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    tester.view.padding = const FakeViewPadding(bottom: 34);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const MaterialApp(
        home: Directionality(
            textDirection: TextDirection.rtl,
            child: FocusScreen(scope: 'narrow', transient: true))));
    await tester.pumpAndSettle();
    final action = find.widgetWithText(FilledButton, 'شروع تمرکز');
    expect(tester.getRect(action).bottom, lessThanOrEqualTo(534));
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.byTooltip('مکث'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
