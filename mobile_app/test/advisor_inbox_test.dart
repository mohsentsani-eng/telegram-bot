import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:record_platform_interface/record_platform_interface.dart';
import 'package:taranom_hamdeli/screens/advisor_screen.dart';
import 'package:taranom_hamdeli/services/advisor_inbox.dart';
import 'package:taranom_hamdeli/services/mobile_auth_service.dart';

void main() {
  test(
    'voice wire format preserves exact samples and rejects oversized input',
    () {
      final wave = advisorWave(Uint8List.fromList([128, 1, 200, 3]));
      expect(ascii.decode(wave.sublist(0, 4)), 'RIFF');
      expect(ByteData.sublistView(wave).getUint32(24, Endian.little), 16000);
      expect(wave.sublist(44), [128, 1, 200, 3]);
      expect(
        () => advisorWave(Uint8List(maxVoicePcmBytes + 2)),
        throwsArgumentError,
      );
    },
  );

  testWidgets(
    'approved offline queue survives reopen and clears only on matching acknowledgment',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final origin = Uri.parse(const String.fromEnvironment('API_BASE_URL'))
          .origin;
      FlutterSecureStorage.setMockInitialValues({
        'mobile_access_token': 'access',
        'mobile_refresh_token': 'refresh',
        'mobile_session_origin': origin,
        'cached_student_id': '14',
      });
      var connected = true;
      var correctAck = false;
      var assignment = 7;
      final sent = <Map<String, dynamic>>[];
      final auth = MobileAuthService(
        client: MockClient((request) async {
          if (!connected) throw http.ClientException('offline fixture');
          if (request.url.path.endsWith('/counselor')) {
            return http.Response(
              jsonEncode({
                'assignment': {'id': assignment, 'name': 'Synthetic advisor'},
                'plan': null,
              }),
              200,
            );
          }
          if (request.method == 'GET') {
            return http.Response(
              jsonEncode({'assignment_id': assignment, 'messages': []}),
              200,
            );
          }
          final message = jsonDecode(request.body) as Map<String, dynamic>;
          sent.add(message);
          return http.Response(
            jsonEncode({
              'event_id': correctAck ? message['event_id'] : 'other',
            }),
            200,
          );
        }),
      );
      await tester.runAsync(() => auth.fetchCounselor(14));
      connected = false;
      final store = AdvisorInbox(auth.studyToolScope(14));
      final aac = base64Decode("//FgQAOf/N4CAExhdmM2MS4xOS4xMDEAAjBADg==");
      expect(advisorAudioMime(aac), "audio/aac");
      expect(voiceSeconds, 180);
      final originalRecorder = RecordPlatform.instance;
      final recorder = _RecorderFixture();
      RecordPlatform.instance = recorder;
      addTearDown(() => RecordPlatform.instance = originalRecorder);
      final home = MaterialApp(
        home: AdvisorScreen(studentId: 14, onPlan: () {}, auth: auth),
      );
      await tester.pumpWidget(home);
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        final target = find.text(label);
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      Future<void> recordSample() async {
        await tap('ضبط صدا، تا ۳ دقیقه');
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
        await tester.pumpAndSettle();
        expect(find.text('پایان ضبط'), findsOneWidget);
        recorder.samples.add(aac);
        await tester.pump();
        await tap('پایان ضبط');
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
        await tester.pumpAndSettle();
        expect(find.text('پیش‌نمایش'), findsOneWidget);
      }

      await recordSample();
      await tap('حذف ضبط');
      expect(find.text('پیش‌نمایش'), findsNothing);
      await recordSample();
      await tap('ارسال به مشاور');
      expect((await store.load())['queue'], isNull);
      await tap('تأیید ارسال');
      final voice = ((await store.load())['queue'] as List).single as Map;
      expect(find.text('گزارش صوتی'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'پیام ساختگی');
      await tester.tap(find.text('ارسال به مشاور'));
      await tester.pumpAndSettle();
      expect((await store.load())['queue'], hasLength(1));
      await tester.tap(find.text('تأیید ارسال'));
      await tester.pumpAndSettle();
      expect((await store.load())['queue'], hasLength(2));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(home);
      await tester.pumpAndSettle();
      expect(sent, isEmpty);

      connected = true;
      await tester.tap(find.byTooltip('تازه‌سازی پیام‌ها'));
      await tester.pumpAndSettle();
      expect((await store.load())['queue'], hasLength(2));
      expect(sent.single['event_id'], voice['event_id']);
      expect(base64Decode(sent.single['audio'] as String), aac);

      assignment = 8;
      await tester.tap(find.byTooltip('تازه‌سازی پیام‌ها'));
      await tester.pumpAndSettle();
      expect(sent, hasLength(1));
      expect(find.text('متعلق به تخصیص قبلی مشاور'), findsNWidgets(2));

      assignment = 7;
      correctAck = true;
      await tester.tap(find.byTooltip('تازه‌سازی پیام‌ها'));
      await tester.pumpAndSettle();
      expect(sent, hasLength(3));
      expect(sent.last['text'], 'پیام ساختگی');
      expect((await store.load())['queue'], isEmpty);
      expect((await AdvisorInbox(auth.studyToolScope(15)).load()), isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: const String.fromEnvironment('API_BASE_URL').isEmpty,
  );
}

class _RecorderFixture extends RecordPlatform {
  late StreamController<Uint8List> samples;

  @override
  Future<void> create(String recorderId) async {}

  @override
  Future<bool> hasPermission(String recorderId, {bool request = true}) async =>
      true;

  @override
  Stream<RecordState> onStateChanged(String recorderId) => const Stream.empty();

  @override
  Future<Stream<Uint8List>> startStream(
    String recorderId,
    RecordConfig config,
  ) async {
    expect(config.sampleRate, voiceSampleRate);
    expect(config.encoder, AudioEncoder.aacLc);
    expect(config.bitRate, 24000);
    samples = StreamController<Uint8List>.broadcast();
    return samples.stream;
  }

  @override
  Future<String?> stop(String recorderId) async {
    unawaited(samples.close());
    return null;
  }

  @override
  Future<void> dispose(String recorderId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
