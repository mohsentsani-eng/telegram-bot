import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taranom_hamdeli/screens/adventure_screen.dart';
import 'package:taranom_hamdeli/screens/learning_start.dart';
import 'package:taranom_hamdeli/services/equation_lesson.dart';
import 'package:taranom_hamdeli/services/study_coaching.dart';

void main() {
  testWidgets('adventure map opens the chosen skill offline', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: AdventureEntry(scope: 'map-fixture')),
    ));
    await tester.tap(find.text('نقشهٔ تمرین معادله'));
    await tester.pumpAndSettle();
    expect(find.text('پل تساوی'), findsOneWidget);
    await tester.tap(find.text('رصدخانهٔ پرانتز'));
    await tester.pumpAndSettle();
    expect(find.text('2(x − 4) = 12'), findsOneWidget);
  });

  test('review timing and mastery use independent variants and hint use', () {
    final at = DateTime.utc(2026, 12, 1);
    Map<String, dynamic> solve(String id, int hints) => {
          'question': id,
          'skill': 'balance',
          'solved': true,
          'mistakes': 0,
          'hints': hints,
          'at': at.toIso8601String(),
        };
    final assisted = EquationProgress({
      'attempts': [solve('balance-1', 1)]
    });
    expect(assisted.independentVariants(EquationSkill.balance), 0);
    expect(
        assisted.due(EquationSkill.balance), at.add(const Duration(days: 1)));
    expect(assisted.next(at).id, 'brackets-1');
    expect(assisted.next(at.add(const Duration(days: 1))).id, 'balance-2');
    final independent = EquationProgress({
      'attempts': [solve('balance-1', 0), solve('balance-2', 0)],
    });
    expect(independent.independentVariants(EquationSkill.balance), 2);
    expect(independent.due(EquationSkill.balance),
        at.add(const Duration(days: 7)));
  });

  test('plan and review take priority, with track and mood as context', () {
    ({String subject, bool gentle, bool equation}) recommend({
      String grade = 'دهم',
      List<String> plan = const [],
      List<Map<String, dynamic>> history = const [],
      bool low = false,
      bool due = false,
    }) =>
        recommendLearning(
            now: DateTime.utc(2026, 12, 1),
            grade: grade,
            track: 'تجربی',
            plannedSubjects: plan,
            history: history,
            lowEnergy: low,
            equationDue: due);
    expect(recommend().subject, 'زیست‌شناسی');
    expect(recommend(plan: ['فارسی']).subject, 'فارسی');
    expect(
        recommend(history: [
          {'subject': 'عربی', 'created_at': '2026-11-29'}
        ]).subject,
        'عربی');
    expect(recommend(grade: '۹', plan: ['فارسی'], due: true, low: true),
        (subject: 'معادلهٔ پایه نهم', gentle: true, equation: true));
  });

  testWidgets('offline home leads through diagnosis, hints, help and transfer',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const home = MaterialApp(
        home: Scaffold(
            body: LearningStart(
      scope: 'fixture',
      grade: 'نهم',
      track: '',
      plannedSubjects: [],
      history: [],
      lowEnergy: false,
      onFocus: ignoreFocus,
    )));
    Future<void> tap(String label) async {
      final target = find.text(label);
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(home);
    await tester.pumpAndSettle();
    expect(find.text('نوبت ۱۵ دقیقه‌ای'), findsOneWidget);
    expect(find.text('نوبت ۲۵ دقیقه‌ای'), findsOneWidget);
    await tap('شروع پنج‌دقیقه‌ای');
    await tester.enterText(find.byType(TextField), '۱۵');
    await tap('بررسی پاسخ');
    expect(find.textContaining('مقدار 3x است'), findsOneWidget);
    await tap('یک سرنخ بده');
    await tap('یک سرنخ بده');
    expect(find.text('از هر دو طرف ۵ کم کن.'), findsOneWidget);
    await tap('اینجاش گیر کردم');
    final saved = await EquationStore('fixture').load();
    expect(saved.requests.single['answer'], 15);
    expect(saved.requests.single['hint_count'], 2);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap('شروع پنج‌دقیقه‌ای');
    expect(find.text('3x + 5 = 20'), findsWidgets);
    expect(find.text('از هر دو طرف ۵ کم کن.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '۵');
    await tap('بررسی پاسخ');
    await tap('سؤال مشابه');
    expect(find.text('4x − 7 = 17'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '۶');
    await tap('بررسی پاسخ');
    await tap('دیدن نتیجه');
    expect(find.text('یک حل مستقل'), findsOneWidget);
    final finalProgress = await EquationStore('fixture').load();
    expect(finalProgress.mistakes, 1);
    expect(finalProgress.hints, 2);
    expect(finalProgress.history(EquationSkill.balance).length, 2);
    expect((await EquationStore('other').load()).attempts, isEmpty);
    await tap('پایان مطالعه');
    await tap('امروز انرژی کمی دارم');
    await tap('شروع پنج‌دقیقه‌ای');
    expect(find.textContaining('همین یک سؤال کافی است'), findsOneWidget);
  });
}

void ignoreFocus(int _) {}
