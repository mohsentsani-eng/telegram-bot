import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taranom_hamdeli/screens/focus_screen.dart';
import 'package:taranom_hamdeli/screens/study_companion_screen.dart';
import 'package:taranom_hamdeli/services/study_momentum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taranom_hamdeli/services/study_coaching.dart';

void main() {
  test('suggests a starting step when there is no study history', () {
    expect(recommendStudy([], DateTime.utc(2026, 11, 30)).topic, 'plan');
  });

  test('prioritizes the subject which has gone longest without practice', () {
    final advice = recommendStudy([
      {
        'subject': 'زیست',
        'test_count': 8,
        'created_at': '2026-11-30T00:00:00Z',
      },
      {
        'subject': 'ریاضی',
        'test_count': 0,
        'created_at': '2026-11-26T00:00:00Z',
      },
    ], DateTime.utc(2026, 11, 30));
    expect(advice.topic, 'review');
    expect(advice.title, contains('ریاضی'));
  });

  testWidgets('challenge has a fixed five-minute timer', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(
      home: FocusScreen(scope: 'challenge_student_1', challenge: true),
    ));
    await tester.pumpAndSettle();
    expect(find.text('۰۵:۰۰'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
  });

  testWidgets('avatar is saved separately for each student', (tester) async {
    SharedPreferences.setMockInitialValues({});
    Future<void> open(int id) async {
      await tester.pumpWidget(MaterialApp(
        home: StudyCompanionScreen(
          key: ValueKey(id),
          studentId: id,
          activities: const [],
          momentum: StudyMomentum([], DateTime.now()),
          onChallenge: () {},
          onReport: () {},
        ),
      ));
      await tester.pumpAndSettle();
    }

    await open(1);
    await tester.tap(find.text('موشک'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('آواتار من: موشک'), findsOneWidget);
    await open(2);
    expect(find.byTooltip('آواتار من: ستاره'), findsOneWidget);
    await open(1);
    expect(find.byTooltip('آواتار من: موشک'), findsOneWidget);
  });
}
