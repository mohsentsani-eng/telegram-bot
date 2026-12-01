import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:record_platform_interface/record_platform_interface.dart';
import 'package:taranom_hamdeli/screens/student_home_screen.dart';
import 'package:taranom_hamdeli/services/advisor_inbox.dart';

import 'record_fixture.dart';

void main() {
  testWidgets(
      'missing student ID opens voice studio and preserves a local draft',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final originalRecorder = RecordPlatform.instance;
    final recorder = RecorderFixture();
    RecordPlatform.instance = recorder;
    addTearDown(() => RecordPlatform.instance = originalRecorder);
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester
        .pumpWidget(MaterialApp(home: StudentHomeScreen(onLoggedOut: () {})));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مشاور من'));
    await tester.pumpAndSettle();
    expect(find.text('گزارش صوتی محلی'), findsOneWidget);
    expect(find.text('رفتن به ورود دانش‌آموز'), findsOneWidget);
    await tester.tap(find.text('شرایط ارسال به مشاور'));
    await tester.pumpAndSettle();
    expect(find.textContaining('برای ارسال با حساب دانش‌آموز وارد شو'),
        findsOneWidget);
    await tester.tap(find.text('ضبط صدا، تا ۳ دقیقه'));
    await tester.pumpAndSettle();
    final aac = base64Decode('//FgQAOf/N4CAExhdmM2MS4xOS4xMDEAAjBADg==');
    recorder.samples.add(aac);
    await tester.pump();
    await tester.tap(find.text('پایان ضبط'));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
    await tester.pumpAndSettle();
    expect(find.text('پیش‌نمایش'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('مشاور من'));
    await tester.pumpAndSettle();
    expect(find.text('پیش‌نمایش'), findsOneWidget);
    final local = await AdvisorInbox('personal_voice').load();
    expect(base64Decode(local['draft_audio'] as String), aac);
    expect(local['queue'], isNull);
    await tester.tap(find.text('حذف ضبط'));
    await tester.pumpAndSettle();
    expect(
        (await AdvisorInbox('personal_voice').load())['draft_audio'], isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
