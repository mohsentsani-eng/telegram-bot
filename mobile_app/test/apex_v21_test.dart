import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:taranom_hamdeli/services/mobile_auth_service.dart';
import 'package:taranom_hamdeli/services/study_activity_store.dart';

const origin = String.fromEnvironment('API_BASE_URL');

void seed({String? sessionOrigin}) {
  FlutterSecureStorage.setMockInitialValues({
    'mobile_access_token': 'test-access',
    'mobile_refresh_token': 'test-refresh',
    'cached_student_id': '14',
    if (sessionOrigin != null) 'mobile_session_origin': sessionOrigin,
  });
}

Future<Map<String, dynamic>> add(StudyActivityStore store, String subject) =>
    store.add(
      studentId: 14,
      subject: subject,
      activityType: 'study',
      durationMinutes: 35,
      testCount: 4,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'requires login without transmitting credentials from another origin',
    () async {
      final auth = MobileAuthService(
        client: MockClient((_) async {
          fail('An unbound or mismatched session must never send a request');
        }),
      );
      for (final previous in [null, 'https://previous.test']) {
        seed(sessionOrigin: previous);
        expect(await auth.restoreSession(), isFalse);
        await expectLater(auth.fetchStudentProfile(), throwsStateError);
      }
    },
    skip: origin.isEmpty,
  );

  test(
    'legacy local queue stays intact and separate from HTTPS origins',
    () async {
      seed();
      final legacy = StudyActivityStore();
      await add(legacy, 'گزارش محلی نسخه ۲۰');
      final auth = MobileAuthService();
      final scoped = auth.activityStore();
      expect(await scoped.read(14), isEmpty);
      await add(scoped, 'گزارش سامانه آزمایشی');
      await expectLater(auth.syncStudyActivities(14, legacy), throwsStateError);
      final other = StudyActivityStore(origin: 'https://other.test');
      expect(await other.read(14), isEmpty);
      expect((await legacy.read(14)).single['subject'], 'گزارش محلی نسخه ۲۰');
    },
    skip: origin.isEmpty,
  );

  test(
    'coalesces concurrent sync and isolates a conflicting offline report',
    () async {
      seed(sessionOrigin: Uri.parse(origin).origin);
      final sent = Completer<void>();
      final release = Completer<void>();
      final attempts = <List<String>>[];
      final auth = MobileAuthService(
        client: MockClient((request) async {
          final payload = jsonDecode(request.body) as Map;
          final batch = (payload['activities'] as List).cast<Map>();
          attempts.add(
            batch.map((item) => item['event_id'] as String).toList(),
          );
          if (attempts.length == 1) {
            sent.complete();
            await release.future;
          }
          if (batch.any((item) => item['subject'] == 'تعارض')) {
            return http.Response('{"detail":"event_id_conflict"}', 409);
          }
          return http.Response(
            jsonEncode({'accepted_event_ids': attempts.last}),
            200,
          );
        }),
      );
      final store = auth.activityStore();
      final conflict = await add(store, 'تعارض');
      final valid = await add(store, 'ریاضی');
      final first = auth.syncStudyActivities(14, store);
      await sent.future;
      final second = auth.syncStudyActivities(14, store);
      expect(identical(first, second), isTrue);
      final completed = expectLater(first, throwsStateError);
      release.complete();
      await completed;
      expect(attempts, [
        [conflict['event_id'], valid['event_id']],
        [conflict['event_id']],
        [valid['event_id']],
      ]);
      expect((await store.read(14)).map((item) => item['sync_state']), [
        'synced',
        'pending',
      ]);
    },
    skip: origin.isEmpty,
  );
}
