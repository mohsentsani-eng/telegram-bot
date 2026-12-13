import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taranom_hamdeli/screens/live_plan_sheet.dart';
import 'package:taranom_hamdeli/services/live_plan.dart';
import 'package:taranom_hamdeli/services/live_pdf.dart';
import 'package:taranom_hamdeli/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const capture = bool.fromEnvironment('CAPTURE_ATLAS');
  setUpAll(() async {
    for (final entry in {
      'Vazirmatn': ['Vazirmatn-Regular', 'Vazirmatn-Bold'],
      'MaterialIcons': ['MaterialIcons-Regular']
    }.entries) {
      final loader = FontLoader(entry.key);
      for (final file in entry.value) {
        loader.addFont(rootBundle.load(entry.key == 'MaterialIcons'
            ? 'fonts/$file.otf'
            : 'assets/fonts/$file.ttf'));
      }
      await loader.load();
    }
  });
  final start = DateTime(2026, 12, 12);
  const lessons = [
    ('ریاضی', 'معادله'),
    ('زیست', 'گردش خون'),
    ('فیزیک', 'حرکت'),
    ('فارسی', 'آرایه‌ها'),
    ('شیمی', 'پیوند'),
    ('عربی', 'ترجمه'),
    ('انگلیسی', 'واژگان')
  ];
  for (final size in [
    const Size(1040, 660),
    const Size(844, 390),
    const Size(390, 844)
  ]) {
    testWidgets('seven columns, real targets, blank and filled $size',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final tasks = <PlanMap>[], reports = <PlanMap>[];
      final schedule = <List<dynamic>>[];
      Map<DateTime, List<LiveRow>> week() => {
            for (int d = 0; d < 7; d++)
              shiftDay(start, d): dailyPlan(shiftDay(start, d), tasks,
                  {'id': 2, 'schedule': schedule}, reports)
          };
      const key = ValueKey('matrix');
      Future<void> render(String name) async {
        final days = week();
        await tester.pumpWidget(RepaintBoundary(
            key: key,
            child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: AppTheme.light,
                locale: const Locale('fa'),
                supportedLocales: const [Locale('fa')],
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                home: Scaffold(
                    body: SafeArea(
                        child: LivePlanSheet(
                            days: days,
                            anchor: start,
                            weekly: true,
                            minimum: 4,
                            onChange: (_, w) {},
                            onNew: () {},
                            onAdd: (_) async {},
                            change: (_) async => true,
                            onReport: (_) {},
                            onFocus: (_) {},
                            onEdit: (_) {},
                            onAdvisor: () {}))))));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (capture) {
          await expectLater(find.byKey(key),
              matchesGoldenFile('captures/$name-${size.width.toInt()}.png'));
          if (size.width == 1040 && name != 'overview')
            await tester.runAsync(() async {
              await File('test/captures/$name.pdf')
                  .writeAsBytes(await planPdf(days));
            });
        }
      }

      await render('blank');
      expect(
          tester.getCenter(find.byKey(const ValueKey('cell-0-0'))).dx,
          greaterThan(
              tester.getCenter(find.byKey(const ValueKey('cell-6-0'))).dx));
      for (final (d, n) in [3, 4, 3, 3, 4, 3, 2].indexed) {
        final date = shiftDay(start, d), day = dayKey(date);
        for (int i = 0; i < n; i++) {
          final (subject, topic) = lessons[(d + i * 3) % 7];
          final at = [510, 640, 930, 1090][i],
              len = [45, 40, 30, 25][i],
              tests = [12, 10, 8, 6][i];
          final advisor = i == 0 && d % 2 == 0;
          final id = '$d-$i';
          final ref = advisor ? 'c-2-${schedule.length}' : 'p-$id';
          if (advisor) {
            schedule.add([
              dayNames[date.weekday - 1],
              at,
              at + len,
              subject,
              topic,
              tests,
              2,
              '',
              i
            ]);
          } else {
            tasks.add({
              'id': id,
              'weekRow': i,
              'date': day,
              'title': subject,
              'topic': topic,
              'plannedMinutes': len,
              'plannedTests': tests,
              'plannedWritten': 2,
              'startMinute': at
            });
          }
          if (d < 3 || (d == 3 && i == 0)) {
            final partial = (i == 1 && d == 0) || (i == 2 && d == 2) || d == 3;
            reports.add({
              'live': {'day': day, 'ref': ref, 'answered': partial ? 1 : 2},
              'minutes': partial ? 20 : len,
              'tests': partial ? 4 : tests,
              'subject': subject
            });
          }
        }
      }
      await render('filled');
      await tester.tap(find.text('جمع هفته'));
      await tester.pumpAndSettle();
      expect(find.text('۳۶۰ از ۸۲۵'), findsWidgets);
      expect(find.text('۹۰ از ۲۱۴'), findsWidgets);
      expect(find.text('۱۹ از ۴۴'), findsWidgets);
      if (capture)
        await expectLater(find.byKey(key),
            matchesGoldenFile('captures/totals-${size.width.toInt()}.png'));
      await tester.tap(find.byTooltip('بستن جمع‌ها'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('نمای کامل هفته'));
      await tester.pumpAndSettle();
      await render('overview');
      await tester.tap(find.byTooltip('نمای کامل هفته'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cell-1-0')));
      await tester.pumpAndSettle();
      expect(find.text('جابه‌جایی'), findsOneWidget);
      await tester.tap(find.text('بستن').first, warnIfMissed: false);
    });
  }

  test('manual mark without time stays separate from a recorded result', () {
    final row =
        LiveRow('2026-12-12', 'p-1', 'ریاضی', checked: true, minutes: 45);
    expect(row.complete, false);
    expect(row.status, 'زمان ثبت نشده');
    expect(row.fraction, 0);
  });
}
