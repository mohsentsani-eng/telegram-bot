import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taranom_hamdeli/screens/apex_dashboard.dart';
import 'package:taranom_hamdeli/screens/focus_screen.dart';
import 'package:taranom_hamdeli/services/live_plan.dart';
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
      rows: dailyPlan(DateTime(2026, 12, 12), [
        {
          'title': 'ادبیات',
          'date': '2026-12-12',
          'startMinute': '۲۳:۵۰',
          'plannedMinutes': 25
        },
        {
          'title': 'علوم',
          'date': '2026-12-12',
          'startMinute': 540,
          'plannedMinutes': 20,
          'done': true,
          'id': '1'
        },
      ], {
        'id': 2,
        'schedule': [
          ['شنبه', 600, 640, 'جبر']
        ],
        'tasks': [
          {'title': 'زبان', 'due': '2026-12-12', 'index': 0}
        ]
      }, [
        {
          'date': '2026-12-12',
          'live': {'ref': 'p-1'},
          'minutes': 20
        }
      ]),
      onToggle: (task, value) => toggled = task['title'] == 'ادبیات' && value,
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
    await tester.tap(find.text('ادبیات'));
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
    final entries = StudyMomentum(
        [(day: now, minutes: 12, tests: 0), (day: now, minutes: 8, tests: 0)],
        now);
    var opened = false;
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData(extensions: [ScopedAppearance(guide)]),
        home: Scaffold(
            body: ListView(children: [
          ApexDashboard(
            studentName: 'رها',
            dateLabel: '۱۴۰۵/۰۹/۲۱',
            recentMood: 2,
            rows: dailyPlan(now, [
              {
                'id':7, 'title': 'علوم',
                'date': '2026-12-12',
                'startMinute': 540,
                'plannedMinutes': 25
              }
            ], {
              'id': 1,
              'schedule': [
                ['شنبه', 670, 685, 'فارسی']
              ]
            }, [
              {'subject':'علوم','minutes':12,'live':{'day':dayKey(now),'ref':'p-7'}},
              {'subject':'فارسی','minutes':8,'live':{'day':dayKey(now),'ref':'c-1-0'}},
            ]),
            nextMinutes: 25,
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
    expect(find.text('مشاور ۱۵ + شخصی ۲۵'),findsOneWidget);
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
