import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taranom_hamdeli/screens/apex_dashboard.dart';
import 'package:taranom_hamdeli/screens/focus_screen.dart';
import 'package:taranom_hamdeli/services/focus_session.dart';
import 'package:taranom_hamdeli/theme/apex_motion.dart';
import 'package:taranom_hamdeli/theme/expedition.dart';

void main() {
  testWidgets('Ava changes painted pose when greeted and then stops moving',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: Center(child: AvaCompanion(celebrating: false))),
    ));
    final painted = find.descendant(
      of: find.byType(AvaCompanion),
      matching: find.byType(CustomPaint),
    );
    CustomPainter pose() =>
        tester.widget<CustomPaint>(painted.first).foregroundPainter!;
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AvaCompanion));
    await tester.pump();
    final greeting = pose();
    await tester.pump(const Duration(milliseconds: 205));
    expect(pose().shouldRepaint(greeting), isTrue);
    await tester.pumpAndSettle();
    final settled = pose();
    await tester.pump(const Duration(seconds: 2));
    expect(pose().shouldRepaint(settled), isFalse);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('reduced motion still greets without intermediate frames',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
          body: MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: Center(child: AvaCompanion(celebrating: false)),
      )),
    ));
    final painted = find.descendant(
      of: find.byType(AvaCompanion),
      matching: find.byType(CustomPaint),
    );
    CustomPainter pose() =>
        tester.widget<CustomPaint>(painted.first).foregroundPainter!;
    final before = pose();
    await tester.tap(find.byType(AvaCompanion));
    await tester.pump();
    final greeting = pose();
    expect(greeting.shouldRepaint(before), isTrue);
    await tester.pump(const Duration(milliseconds: 205));
    expect(pose().shouldRepaint(greeting), isFalse);
  });

  testWidgets('trail motion tracks earned progress and preserves tap targets',
      (tester) async {
    var visited = -1;
    Future<void> mount(List<bool> earned) => tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: ExpeditionMap(
                  completed: earned, onVisit: (index) => visited = index)),
        ));
    await mount([false, false, false]);
    await tester.pumpAndSettle();
    final trail = find.descendant(
      of: find.byType(TweenAnimationBuilder<double>),
      matching: find.byType(CustomPaint),
    );
    CustomPainter paintedTrail() =>
        tester.widget<CustomPaint>(trail.first).painter!;
    final empty = paintedTrail();
    await mount([true, true, false]);
    await tester.pump(const Duration(milliseconds: 300));
    final middle = paintedTrail();
    expect(middle.shouldRepaint(empty), isTrue);
    await tester.pumpAndSettle();
    expect(paintedTrail().shouldRepaint(middle), isTrue);
    await tester.tap(find.text('رصدخانه'));
    expect(visited, 1);
  });

  testWidgets('a restored focus gauge settles at recorded progress',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'apex360_focus_v1_motion':
          const FocusSession(total: 300, paused: 180).encode(),
    });
    await tester
        .pumpWidget(const MaterialApp(home: FocusScreen(scope: 'motion')));
    await tester.pump();
    final gauge = find.byWidgetPredicate((widget) =>
        widget is CircularProgressIndicator &&
        widget.semanticsLabel == 'پیشرفت نوبت تمرکز');
    final start = tester.widget<CircularProgressIndicator>(gauge).value!;
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.widget<CircularProgressIndicator>(gauge).value!,
        greaterThan(start));
    await tester.pumpAndSettle();
    expect(tester.widget<CircularProgressIndicator>(gauge).value!,
        closeTo(.4, .0001));
    expect(find.text('۰۳:۰۰'), findsOneWidget);
    expect(find.byType(MotionPress), findsWidgets);
  });
  testWidgets('in-room controls pause, persist and resume a focus session',
      (tester) async {
    const key = 'apex360_focus_v1_room';
    SharedPreferences.setMockInitialValues({
      key: const FocusSession(total: 300, paused: 180).encode(),
    });
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      const MaterialApp(home: FocusScreen(scope: 'room')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('روشن کردن نور صحنه'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('خاموش کردن نور صحنه'), findsOneWidget);

    await tester.tap(find.byTooltip('ادامهٔ تمرکز'));
    await tester.pump();
    expect(FocusSession.decode(prefs.getString(key)!).endsAt, isNotNull);
    await tester.tap(find.byTooltip('مکث'));
    await tester.pumpAndSettle();
    expect(FocusSession.decode(prefs.getString(key)!).endsAt, isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      const MaterialApp(home: FocusScreen(scope: 'room')),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('ادامهٔ تمرکز'), findsOneWidget);
  });
}
