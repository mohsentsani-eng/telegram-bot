import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taranom_hamdeli/screens/student_home_screen.dart';
import 'package:taranom_hamdeli/services/focus_session.dart';
import 'package:taranom_hamdeli/screens/student_sections.dart';
import 'package:taranom_hamdeli/services/personal_workspace.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:taranom_hamdeli/screens/login_screen.dart';
import 'package:taranom_hamdeli/screens/advisor_screen.dart';
import 'package:taranom_hamdeli/services/mobile_auth_service.dart';
import 'package:taranom_hamdeli/theme/apex_components.dart' show fa;

import 'package:record_platform_interface/record_platform_interface.dart';
import '../record_fixture.dart';

void main() {
  LiveTestWidgetsFlutterBinding().framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
  testWidgets('student signs into the login screen and exchanges a counselor message', (tester) async {
    const path = String.fromEnvironment('FIXTURE_DIR');
    final fixture = jsonDecode(await File('$path/account.json').readAsString());
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final network = _DeviceNetwork();
    const pilot = bool.fromEnvironment('STAGING_PILOT');
    final auth = await HttpOverrides.runZoned(() async {
      if (pilot) {
        expect(const String.fromEnvironment('API_BASE_URL'), anyOf('https://apex360-staging-staging.up.railway.app', MobileAuthService.conferenceUrl));
        final ca = Platform.environment['CODEX_PROXY_CERT'];
        if (ca != null) SecurityContext.defaultContext.setTrustedCertificates(ca);
      } else {
        await expectLater(MobileAuthService.connectConference(await File('$path/other/apex-conference.pem').readAsBytes()), throwsA(isA<HandshakeException>()));
        final raw = await File('$path/apex-center.json').readAsBytes();
        final code = await File('$path/pairing.txt').readAsString();
        await expectLater(MobileAuthService.pairCenter(raw, 'wrong'), throwsStateError);
        expect(MobileAuthService().needsCenter, isTrue);
        await MobileAuthService.pairCenter(raw, code);
        expect(MobileAuthService().center?.origin, MobileAuthService.conferenceUrl);
      }
      return MobileAuthService();
    }, createHttpClient: network.createHttpClient);
    expect(auth.conferenceId, isNull);
    addTearDown(MobileAuthService.leaveConference);
    tester.view.physicalSize = const Size(1024, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    int? account;
    await tester.pumpWidget(MaterialApp(home: StatefulBuilder(
      builder: (context, update) => account == null
        ? LoginScreen(onAuthenticated: () async {
            final id = await auth.cachedStudentId();
            update(() => account = id);
          })
        : SignedInDashboard(onLoggedOut: () {}),
    )));
    Future<void> waitWidget(Finder target, {int minimum = 1, int limit=80}) async {
      for (var i = 0; i < (pilot ? 200 : limit); i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (target.evaluate().length >= minimum) return;
      }
      final labels = tester.widgetList<Text>(find.byType(Text)).map((w) => w.data).join(' | ');
      fail(pilot ? 'Missing widget: $target' : 'Missing widget: $target; visible labels: $labels');
    }
    Future<void> click(String text) async {
      final target = ['ارسال به مشاور', 'ضبط صدا، تا ۳ دقیقه', 'پایان ضبط'].contains(text) ? find.byTooltip(text) : find.text(text);
      await waitWidget(target);
      await tester.ensureVisible(target);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(target);
      await tester.pump();
    }
    await tester.enterText(find.byType(TextField).at(0), fixture['code']);
    await tester.enterText(find.byType(TextField).at(1), fixture['temporary']);
    await click('ورود با کد دانش‌آموزی');
    await waitWidget(find.text('رمز تازه، حداقل ۱۲ نویسه'));
    await tester.enterText(find.widgetWithText(TextField, 'رمز تازه، حداقل ۱۲ نویسه'), fixture['password']);
    await click('ورود با کد دانش‌آموزی');
    await waitWidget(find.text('برنامه من'));
    for (final label in ['خانه', 'پیشرفت', 'گزارش', 'مشاور من', 'حساب']) {
      expect(find.text(label), findsOneWidget);
    }
    await waitWidget(find.text('برنامهٔ امروز'));
    await waitWidget(find.text('ریاضی · معادله'));
    await click('ثبت گزارش');
    await waitWidget(find.byType(DailyReportScreen));
    final current = DateTime.now();
    if (current.hour != 23 || current.minute != 59) {
      expect(find.widgetWithText(TextField, 'ریاضی'), findsOneWidget);
    }
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 400));
    await click('مشاور من');
    await waitWidget(find.text('Synthetic weekly plan'));
    await click('جلسات مشاوره');
    await waitWidget(find.text('به وقت دستگاه'));
    final meeting = DateTime.utc(2099, 12, 5, 13).toLocal();
    expect(find.textContaining(fa('${meeting.hour}:${meeting.minute.toString().padLeft(2, '0')}')), findsWidgets);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 400));
    await waitWidget(find.text('Synthetic counselor message'));
    await click('برای تأیید خواندن لمس کن');
    await waitWidget(find.text('خوانده شد'));
    final id = account!;
    final context = await auth.fetchCounselor(id);
    expect(context['plan']['family_advice'], 'Fixture family advice');
    await auth.confirmPlan(id, context['plan']['id']);
    if (!pilot) {
      final coach = (await auth.fetchAdvisorMessages(id))['messages'].first;
      expect(coach['has_audio'], anyOf(true, 1));
      expect(await auth.fetchAdvisorMedia(id, coach['id']),
        orderedEquals(await File('$path/coach.aac').readAsBytes()));
      final previous = RecordPlatform.instance;
      final recorder = RecorderFixture();
      RecordPlatform.instance = recorder;
      addTearDown(() => RecordPlatform.instance = previous);
      await click('ضبط صدا، تا ۳ دقیقه');
      await waitWidget(find.byTooltip('پایان ضبط'));
      recorder.samples.add(await File('$path/student.aac').readAsBytes());
      await tester.pump();
      await click('پایان ضبط');
      await waitWidget(find.text('پیش‌نمایش'));
    }
    await tester.enterText(find.byType(TextField), 'Synthetic student reply');
    await click('ارسال به مشاور');
    await click('تأیید ارسال');
    // The local queue renders the body before the request reaches the server.
    await waitWidget(find.text('شما · ثبت در سامانه'));
    await waitWidget(find.text('Synthetic student reply'));
    await tester.pumpWidget(const SizedBox.shrink());
    await const FlutterSecureStorage().write(key: personalWorkspaceKey(auth.studyToolScope(id)), value: jsonEncode({
      'tasks': [{'date': DateTime.now().toIso8601String().substring(0, 10), 'plannedMinutes': 25, 'title': 'Fixture personal task', 'done': false}],
      'reports': [{'date': DateTime.now().toIso8601String().substring(0, 10), 'minutes': 11}],
    }));
    await tester.pumpWidget(const MaterialApp(home: StudyPlanScreen()));
    await waitWidget(find.textContaining('برنامهٔ شخصی: ۲۵'));
    expect(find.textContaining('گزارش فضای شخصی: ۱۱'), findsOneWidget);
    if (find.text('Fixture personal task').evaluate().isEmpty) {
      await tester.scrollUntilVisible(find.text('Fixture personal task'), 180, scrollable: find.byType(Scrollable).first);
    }
    await waitWidget(find.text('Fixture personal task'));
    if (find.text('ریاضی').evaluate().isEmpty) {
      await tester.scrollUntilVisible(find.text('ریاضی'), 160, scrollable: find.byType(Scrollable).first);
    }
    await waitWidget(find.text('ریاضی'));
    expect(find.textContaining('شخصی ·'), findsOneWidget);
    expect(find.textContaining('مشاور · ${context['plan']['schedule'][0][0]}'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await File('$path/stop-request').create();
    Future<void> waitFor(String name) async {
      for (var i = 0; i < 300; i++) {
        if (await File('$path/$name').exists()) return;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      fail('Timed out waiting for $name');
    }
    await waitFor('offline');
    if (pilot) network.disconnected = true;
    expect(await auth.restoreSession(), true);
    final store = auth.activityStore();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('apex360_focus_v1_personal_${auth.studyToolScope(id)}',
      const FocusSession(total: 2400, paused: 540, subject: 'ریاضی').encode());
    await tester.pumpWidget(MaterialApp(home: SignedInDashboard(onLoggedOut: () {})));
    await click('زمان‌سنج تمرکز');
    await waitWidget(find.text('۰۹:۰۰'));
    await tester.scrollUntilVisible(find.text('انتقال ۳۱ دقیقه به گزارش'), 220, scrollable: find.byType(Scrollable).first);
    await click('انتقال ۳۱ دقیقه به گزارش');
    await waitWidget(find.text('ذخیره روی گوشی'));
    final fields = find.byType(TextField);
    expect(tester.widget<TextField>(fields.at(0)).controller!.text, 'ریاضی');
    expect(tester.widget<TextField>(fields.at(1)).controller!.text, '۳۱');
    await tester.enterText(fields.at(2), '6');
    await tester.enterText(fields.at(3), '۳');
    await click('ذخیره روی گوشی');
    await waitWidget(find.textContaining('در صف ارسال'));
    final justSaved=(await store.read(id)).single;
    expect(justSaved['live']['answered'],3);
    expect(justSaved['duration_minutes'],31);
    await waitWidget(find.textContaining('۳ تشریحی'));
    await tester.pumpWidget(const SizedBox.shrink());
    await expectLater(auth.syncStudyActivities(id, store), throwsException);
    final queued=(await store.read(id)).single;
    expect(queued['sync_state'], 'pending');
    expect(queued['live']['answered'],3);
    expect(queued['live']['ref'],'c-${context['plan']['id']}-0');
    await File('$path/start-request').create();
    await waitFor('online');
    network.disconnected = false;
    expect(await auth.restoreSession(), true);
    await tester.pumpWidget(MaterialApp(home: SignedInDashboard(onLoggedOut: () {})));
    await click('برنامه من');
    await waitWidget(find.text('برنامهٔ هفتگی'));
    await waitWidget(find.text('۳ از ۴ تشریحی'));
    await click('جمع هفته');
    await waitWidget(find.text('کل هفته'));
    expect(find.text('۳ از ۴'),findsAtLeastNWidgets(2));
    for (var i=0;i<80 && (await store.read(id)).single['sync_state']!='synced';i++){
      await tester.pump(const Duration(milliseconds:100));
    }
    expect((await store.read(id)).single['sync_state'], 'synced');
    await tester.pumpWidget(const SizedBox.shrink());
    expect(await auth.syncStudyActivities(id, store), 0);
    expect((await store.read(id)).single['sync_state'], 'synced');
    await File('$path/report-synced').create();
    await waitFor('feedback-issued');
    await tester.pumpWidget(MaterialApp(home: SignedInDashboard(onLoggedOut: () {})));
    await click('برنامه من');
    await waitWidget(find.text('۳ از ۴ تشریحی'));
    await click('۳ از ۴ تشریحی');
    await click('بازخورد مشاور');
    await waitWidget(find.text('Fixture teacher feedback'),limit:180);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(MaterialApp(home: AdvisorScreen(auth: auth, studentId: id, onPlan: () {})));
    await waitWidget(find.text('Synthetic student reply'));
    // The local thread can render before the server's receipt arrives.
    await waitWidget(find.text('خوانده شد'), minimum: 2);
    expect(find.text('خوانده شد'), findsNWidgets(2));
    await click('بازخوردهای مشاور');
    await waitWidget(find.text('Fixture teacher feedback'),limit:180);
    await tester.pumpWidget(const SizedBox.shrink());
  }, timeout: const Timeout(Duration(minutes: 2)));
}

// The live Flutter harness normally replaces all sockets with HTTP 400 responses.
class _DeviceNetwork extends HttpOverrides {
  bool disconnected = false;
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    // Simulate a device outage without stopping the remote service for the portals.
    client.findProxy = (uri) {
      if (disconnected) throw const SocketException('Pilot device offline');
      return HttpClient.findProxyFromEnvironment(uri);
    };
    return client;
  }
}
