import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:taranom_hamdeli/screens/conference_screen.dart';
import 'package:taranom_hamdeli/screens/learning_lab.dart';
import 'package:taranom_hamdeli/services/mobile_auth_service.dart';

void main() {
  test(
      'task queue isolates plan assignments and only clears server-confirmed completion',
      () async {
    final origin =
        Uri.parse(const String.fromEnvironment('API_BASE_URL')).origin;
    FlutterSecureStorage.setMockInitialValues({
      'mobile_session_origin': origin,
      'mobile_access_token': 'fixture',
      'cached_student_id': '41',
    });
    final requestPaths = <String>[];
    var confirmed = false;
    var validAck = false;
    Map<String, dynamic> plan({int assignment = 4, int plan = 12}) => {
          'assignment': {'id': assignment},
          'plan': {
            'id': plan,
            'tasks': [
              {'index': 0, 'completed': confirmed}
            ]
          },
        };
    final auth = MobileAuthService(client: MockClient((request) async {
      requestPaths.add(request.url.path);
      if (request.method == 'GET')
        return http.Response(jsonEncode(plan()), 200);
      if (validAck) confirmed = true;
      return http.Response(
          jsonEncode({
            'plan_id': 12,
            'task_index': validAck ? 0 : 1,
            'completed': true,
          }),
          200);
    }));
    const current = (assignment: 4, plan: 12, index: 0);
    const previous = (assignment: 3, plan: 9, index: 0);
    await Future.wait([
      auth.queuePlanTask(41, current),
      auth.queuePlanTask(41, previous),
      auth.queuePlanTask(41, current),
    ]);
    expect(await auth.pendingPlanTasks(41), {current, previous});
    expect(await auth.syncPlanTasks(41, plan(assignment: 5, plan: 13)),
        {current, previous});
    expect(requestPaths, isEmpty);
    expect(await auth.syncPlanTasks(41, plan()), {current, previous});
    expect(requestPaths.single, endsWith('/plans/12/tasks/0/complete'));
    validAck = true;
    final active = plan();
    expect(await auth.syncPlanTasks(41, active), {previous});
    expect((await auth.cachedCounselor(41))?['plan']['tasks'][0]['completed'],
        true);
    expect(active['plan']['tasks'][0]['completed'], true);
    await expectLater(auth.pendingPlanTasks(42), throwsStateError);
  }, skip: const String.fromEnvironment('API_BASE_URL').isEmpty);

  testWidgets('quiz retries only missed questions', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: LearningLab()));
    Future<void> tap(String label) async {
      final target = find.text(label);
      if (target.evaluate().isEmpty) await tester.scrollUntilVisible(target, 180, scrollable: find.byType(Scrollable).first);
      await Scrollable.ensureVisible(tester.element(target), alignment: .42);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap('آزمون کوتاه');
    await tap('۱۰');
    await tap('ادامه');
    await tap('سه‌چهارم');
    await tap('ادامه');
    expect(find.text('۱ پاسخ درست از ۲'), findsOneWidget);
    final missed = find.textContaining('منفی سه');
    expect(missed, findsOneWidget);
    await tester.ensureVisible(missed);
    await tester.tap(missed);
    await tester.pumpAndSettle();
    expect(find.textContaining('هفت گام به راست'), findsOneWidget);
    await tap('تمرین دوبارهٔ ۱ سؤال');
    expect(find.textContaining('منفی سه'), findsOneWidget);
    await tap('۴');
    await tap('ادامه');
    expect(find.text('۱ پاسخ درست از ۱'), findsOneWidget);
    expect(find.textContaining('تمرین دوبارهٔ'), findsNothing);
  });

  testWidgets(
      'conference practice and synthetic tasks never touch real storage',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({'real-fixture': 'intact'});
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: ConferenceScreen()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('ابزارهای مطالعه و حال من'));
    await tester.tap(find.text('ابزارهای مطالعه و حال من'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('آزمون و تمرین'));
    await tester.tap(find.text('آزمون و تمرین'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('پایه و رشته'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('دهم'));
    await tester.pumpAndSettle();
    expect(find.textContaining('میانهٔ داده‌ها'), findsOneWidget);
    await tester.tap(find.text('آزمون کوتاه'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('۸'));
    await tester.pumpAndSettle();
    expect(find.textContaining('عضو سوم'), findsOneWidget);
    await tester.tap(find.text('ادامه'));
    await tester.pumpAndSettle();
    expect(find.textContaining('میانگین'), findsOneWidget);
    expect(await const FlutterSecureStorage().read(key: 'real-fixture'), 'intact');
  });
}
