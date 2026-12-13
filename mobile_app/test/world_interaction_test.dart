import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taranom_hamdeli/screens/apex_demo_screen.dart';
import 'package:taranom_hamdeli/screens/learning_start.dart';
import 'package:taranom_hamdeli/theme/world_scene.dart';

void main() {
  testWidgets('a settled scene can light up and then stops scheduling frames',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: WorldScene(world: World.journal, title: 'گزارش'),
      ),
    ));
    await tester.pumpAndSettle();
    final artwork = find.descendant(
      of: find.byType(WorldScene),
      matching: find.byType(CustomPaint),
    );
    CustomPainter atmosphere() => tester
        .widgetList<CustomPaint>(artwork)
        .firstWhere((widget) => widget.painter != null)
        .painter!;
    await tester.tap(find.byTooltip('روشن کردن نور صحنه'));
    await tester.pump();
    final first = atmosphere();
    await tester.pump(const Duration(milliseconds: 300));
    expect(atmosphere().shouldRepaint(first), isTrue);
    await tester.pumpAndSettle();
    final settled = atmosphere();
    await tester.pump(const Duration(seconds: 2));
    expect(atmosphere().shouldRepaint(settled), isFalse);
    expect(tester.binding.transientCallbackCount, 0);
    expect(find.byTooltip('خاموش کردن نور صحنه'), findsOneWidget);
  });

  testWidgets('reduced motion keeps the scene light toggle functional',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: WorldScene(world: World.trail, title: 'مسیر'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('روشن کردن نور صحنه'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('خاموش کردن نور صحنه'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('low energy still gives a working five-minute start',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    int? selected;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: LearningStart(
          scope: 'short-start-fixture',
          grade: 'هفتم',
          track: '',
          plannedSubjects: const [],
          history: const [],
          lowEnergy: false,
          onFocus: (minutes) => selected = minutes,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('امروز انرژی کمی دارم'));
    await tester.pumpAndSettle();
    expect(find.text('همین یک قدم کافی است. پس از آن می‌توانی توقف کنی.'),
        findsOneWidget);
    await tester.tap(find.text('شروع پنج‌دقیقه‌ای'));
    expect(selected, 5);
  });

  testWidgets(
      'selecting today changes the motion event on the offline calendar',
      (tester) async {
    const profile =
        '{"studentName":"نمونه","studentGrade":"نهم","studentTrack":"","tasks":[],"reports":[]}';
    SharedPreferences.setMockInitialValues({'apex360_offline_v1': profile});
    await tester.pumpWidget(const MaterialApp(home: ApexDemoScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('برنامه من'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('امروز'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('برنامهٔ شخصی'));
    await tester.pumpAndSettle();
    final calendar = find.widgetWithText(WorldScene, 'برنامه شخصی روزانه');
    final initial = tester.widget<WorldScene>(calendar).event;
    await tester.tap(find.text('نمای امروز'));
    await tester.pump();
    expect(tester.widget<WorldScene>(calendar).event, isNot(initial));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('apex360_offline_v1'), profile);
  });

  testWidgets('offline settings changes appearance and keeps profile bytes',
      (tester) async {
    const profile =
        '{"studentName":"نمونه","studentGrade":"نهم","studentTrack":"","tasks":[],"reports":[]}';
    SharedPreferences.setMockInitialValues({'apex360_offline_v1': profile});
    await tester.pumpWidget(const MaterialApp(home: ApexDemoScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حساب'));
    await tester.pumpAndSettle();
    final settings = find.text('تنظیمات ظاهر');
    await tester.ensureVisible(settings);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(find.text('نمای روز'), findsOneWidget);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(find.text('نمای شب'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('apex360_offline_v1'), profile);
  });
}
