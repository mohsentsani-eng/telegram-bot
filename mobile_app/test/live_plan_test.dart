import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:taranom_hamdeli/services/live_plan.dart';
import 'package:taranom_hamdeli/services/live_pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final d = DateTime(2026, 12, 12);
  final plan = {
    'id': 73,
    'schedule': [
      ['شنبه', 540, 585, 'ریاضی', 'معادله درجه دوم', 10, 3],
      ['شنبه', 630, 690, 'ریاضی', 'تابع', 20, 2],
      ['یکشنبه', 800, 845, 'فیزیک', 'حرکت روی خط راست', 7, 2],
    ],
    'tasks': [
      {
        'due': '2026-12-13',
        'title': 'بررسی اشتباهات آزمون',
        'index': 0,
        'completed': true
      }
    ]
  };
  final tasks = [
    <String, dynamic>{
      'date': dayKey(d),
      'title': 'زیست',
      'topic': 'دستگاه گردش خون',
      'plannedMinutes': 35,
      'id': '321',
      'plannedTests': 12,
      'plannedWritten': 2,
      'startMinute': 780
    }
  ];
  final reports = [
    <String, dynamic>{
      'subject': 'ریاضی',
      'event_id': 'a',
      'live': {'day': dayKey(d), 'ref': 'c-73-0', 'answered': 3},
      'duration_minutes': 45,
      'test_count': 10,
      'sync_state': 'pending'
    },
    <String, dynamic>{
      'subject': 'زیست',
      'live': {'day': dayKey(d), 'ref': 'p-321', 'answered': 1},
      'date': dayKey(d),
      'minutes': 20,
      'tests': 6,
      'answered': 1
    }
  ];
  test(
      'weekly slots and personal targets compose without guessing or duplicate credit',
      () {
    final rows = dailyPlan(d, tasks, plan, [
      ...reports,
      reports.first,
      {'subject': 'ریاضی', 'minutes': 10, 'date': dayKey(d)}
    ]);
    expect(rows.length, 4);
    expect(rows[0].studied, 45);
    expect(rows[0].pending && rows[0].complete, isTrue);
    expect(rows[1].studied, 0);
    expect(rows[2].fraction, closeTo(.524, 0.001));
    expect(rows[3].free, true);
    expect(PlanTotals(rows).labels,
        ['75 از 140 دقیقه', '16 از 42 تست', '4 از 7 تشریحی']);
    expect(weekStart(shiftDay(d, 6)), d);
    expect(dailyPlan(shiftDay(d, 7), tasks, plan, reports).first.studied, 0);
    final revised = dailyPlan(d, tasks, plan, [
      {...reports.first, 'test_count': 9}
    ]);
    expect(revised.first.complete, false);
    expect(revised.last.studied, 0);
  });
  test('weeks retain the latest valid publication without backdating it', () {
    final dated = {
      ...plan,
      'from_week': dayKey(d),
      'history': [
        {'id': 72, 'from_week': dayKey(shiftDay(d, -14))},
        {'id': 71, 'from_week': dayKey(shiftDay(d, -21))},
      ]
    };
    expect(publishedForWeek(dated, shiftDay(d, -22)), isNull);
    expect(publishedForWeek(dated, shiftDay(d, -15))!['id'], 71);
    expect(publishedForWeek(dated, shiftDay(d, -1))!['id'], 72);
    expect(publishedForWeek(dated, d)!['id'], 73);
    expect(publishedForWeek(dated, shiftDay(d, 14))!['id'], 73);
    expect(publishedForWeek(plan, shiftDay(d, -14)), same(plan));
  });
  test('A4 daily and weekly offline export with Persian font and pagination',
      () async {
    for (final n in [1, 7, 60]) {
      final days = {
        for (int i = 0; i < (n == 1 ? 1 : 7); i++)
          shiftDay(d, i): dailyPlan(shiftDay(d, i), tasks, plan, reports)
      };
      if (n == 60)
        days[d]!.addAll(List.generate(
            60,
            (i) => LiveRow(dayKey(d), 'p-$i', 'درس شماره $i',
                topic: 'مرور و حل تمرین')));
      final bytes = await planPdf(days);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      if (const bool.fromEnvironment('CAPTURE_ATLAS')) {
        await Directory('test/captures').create(recursive: true);
        await File('test/captures/live-$n.pdf').writeAsBytes(bytes);
      }
    }
  });
}
