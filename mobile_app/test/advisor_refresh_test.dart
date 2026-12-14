import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:record_platform_interface/record_platform_interface.dart';
import 'package:taranom_hamdeli/screens/advisor_screen.dart';
import 'package:taranom_hamdeli/services/advisor_inbox.dart';
import 'package:taranom_hamdeli/services/mobile_auth_service.dart';

import 'record_fixture.dart';

void main() {
  test('retry feedback only for the same authenticated account and lesson', () async {
    final origin = Uri.parse(const String.fromEnvironment('API_BASE_URL')).origin;
    FlutterSecureStorage.setMockInitialValues({
      'mobile_session_origin':origin, 'mobile_access_token':'test', 'cached_student_id':'41',
    });
    var calls=0;
    final auth=MobileAuthService(client:MockClient((request)async{
      expect(request.url.queryParameters,{'day':'2026-12-14','ref':'c-2-3'});
      if(++calls==1) throw TimeoutException('network changed');
      return http.Response('{"feedback":[]}',200);
    }));
    expect(await auth.fetchReportFeedback(41,day:'2026-12-14',ref:'c-2-3'),isEmpty);
    expect(calls,2);
    await expectLater(auth.fetchReportFeedback(42),throwsStateError);
    expect(calls,2);
  },skip:const String.fromEnvironment('API_BASE_URL').isEmpty);

  testWidgets('advisor draft restores for its own assignment only',
      (tester) async {
    final origin =
        Uri.parse(const String.fromEnvironment('API_BASE_URL')).origin;
    FlutterSecureStorage.setMockInitialValues({
      'mobile_session_origin': origin,
      'mobile_access_token': 'fixture',
      'cached_student_id': '41',
    });
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var assignment = 7;
    final auth = MobileAuthService(client: MockClient((req) async {
      expect(req.method, 'GET');
      return http.Response(
          jsonEncode(req.url.path.endsWith('/counselor')
              ? {
                  'assignment': {'id': assignment, 'name': 'Fixture'},
                  'plan': null
                }
              : {'assignment_id': assignment, 'messages': []}),
          200);
    }));
    Future<void> open() async {
      await tester.pumpWidget(MaterialApp(
        home: AdvisorScreen(auth: auth, studentId: 41, onPlan: () {}),
      ));
      await tester.pumpAndSettle();
    }

    await open();
    await tester.tap(find.text('قدم بعدی'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ذخیرهٔ پیش‌نویس'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await open();
    await tester.tap(find.text('باز کردن پیش‌نویس'));
    await tester.pumpAndSettle();
    expect(
        find.text('برای ادامهٔ مطالعه از کدام قدم شروع کنم؟'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    assignment = 8;
    await open();
    expect(find.text('باز کردن پیش‌نویس'), findsNothing);
    final data = await AdvisorInbox(auth.studyToolScope(41)).load();
    expect(data['draft_text']['assignment_id'], 7);
    expect(data['queue'], isNull);
  }, skip: const String.fromEnvironment('API_BASE_URL').isEmpty);

  testWidgets(
      'a slow counselor fetch permits recording and preserves the draft on refresh',
      (tester) async {
    final origin =
        Uri.parse(const String.fromEnvironment('API_BASE_URL')).origin;
    FlutterSecureStorage.setMockInitialValues({
      'mobile_session_origin': origin,
      'mobile_access_token': 'fixture',
      'cached_student_id': '41',
    });
    final previous = RecordPlatform.instance;
    final recorder = RecorderFixture();
    RecordPlatform.instance = recorder;
    addTearDown(() => RecordPlatform.instance = previous);
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final gate = Completer<http.Response>();
    final auth = MobileAuthService(client: MockClient((req) async {
      if (req.url.path.endsWith('/counselor')) return gate.future;
      return http.Response('{"assignment_id":7,"messages":[]}', 200);
    }));
    await tester.pumpWidget(MaterialApp(
      home: AdvisorScreen(auth: auth, studentId: 41, onPlan: () {}),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.tap(find.byTooltip('ضبط صدا، تا ۳ دقیقه'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byTooltip('پایان ضبط'), findsOneWidget);
    final aac = base64Decode('//FgQAOf/N4CAExhdmM2MS4xOS4xMDEAAjBADg==');
    recorder.samples.add(aac);
    await tester.pump();
    gate.complete(http.Response(
      '{"assignment":{"id":7,"name":"Fixture"},"plan":{"id":5,"title":"Fixture plan"}}',
      200,
    ));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byTooltip('پایان ضبط'));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
    await tester.pumpAndSettle();
    expect(find.text('پیش‌نمایش'), findsOneWidget);
    expect(find.text('Fixture plan'), findsOneWidget);
    final stored = await AdvisorInbox(auth.studyToolScope(41)).load();
    expect(stored['assignment_id'], 7);
    expect(base64Decode(stored['draft_audio'] as String), aac);
  }, skip: const String.fromEnvironment('API_BASE_URL').isEmpty);
}
