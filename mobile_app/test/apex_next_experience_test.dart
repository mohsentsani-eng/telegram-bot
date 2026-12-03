import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taranom_hamdeli/screens/apex_dashboard.dart';
import 'package:taranom_hamdeli/screens/focus_screen.dart';
import 'package:taranom_hamdeli/screens/preferences_screen.dart';
import 'package:taranom_hamdeli/services/focus_session.dart';
import 'package:taranom_hamdeli/services/study_momentum.dart';
import 'package:taranom_hamdeli/theme/appearance.dart';

void main() {
  test('the focus mission uses recent personal days without counting today',
      () {
    final today = DateTime(2026, 12, 3);
    StudyEntry entry(int daysAgo, int minutes) => (
          day: today.subtract(Duration(days: daysAgo)),
          minutes: minutes,
          tests: 0,
        );
    expect(StudyMomentum([], today).suggestedFocus, 5);
    expect(
      StudyMomentum(
        [entry(0, 60), entry(1, 21), entry(5, 16), entry(8, 120)],
        today,
      ).suggestedFocus,
      15,
    );
    expect(StudyMomentum([entry(1, 90)], today).suggestedFocus, 25);
  });

  testWidgets('a quick start opens a real timer and preserves a saved pause',
      (tester) async {
    const key = 'apex360_focus_v1_quick_fixture';
    SharedPreferences.setMockInitialValues({});
    const room = MaterialApp(
      home: FocusScreen(
        scope: 'quick_fixture',
        challenge: true,
        autoStart: true,
      ),
    );
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(room);
    await tester.pumpAndSettle();
    expect(FocusSession.decode(prefs.getString(key)!).total, 300);
    expect(find.byTooltip('مکث'), findsOneWidget);

    await tester.tap(find.byTooltip('مکث'));
    await tester.pumpAndSettle();
    final paused = prefs.getString(key);
    expect(FocusSession.decode(paused!).endsAt, isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(room);
    await tester.pumpAndSettle();
    expect(prefs.getString(key), paused);
    expect(find.byTooltip('ادامهٔ تمرکز'), findsOneWidget);
  });

  testWidgets('hiding the guide keeps the five-minute action available',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final initial = ApexAppearance.current.value;
    addTearDown(() => ApexAppearance.current.value = initial);
    var started = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StudyLaunch(
          detail: 'یک موضوع آشنا انتخاب کن.',
          active: false,
          onStart: () => started = true,
        ),
      ),
    ));
    ApexAppearance.current.value =
        (style: ApexStyle.minimal, guide: ApexGuide.hidden);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('آوا، همراه مطالعه'), findsNothing);
    await tester.tap(find.text('شروع ۵ دقیقه مطالعه'));
    expect(started, isTrue);
  });
  testWidgets('appearance controls persist the chosen style and guide',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'apex360_offline_v1': 'existing-profile',
    });
    final initial = ApexAppearance.current.value;
    addTearDown(() => ApexAppearance.current.value = initial);
    await tester.pumpWidget(MaterialApp(
      home: PreferencesScreen(dark: false, onThemeChanged: (_) {}),
    ));
    await tester.tap(find.text('آرامش‌بخش'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<ApexGuide>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بدون شخصیت').last);
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('apex360_appearance_v1'), ['calm', 'hidden']);
    expect(prefs.getString('apex360_offline_v1'), 'existing-profile');
  });
}
