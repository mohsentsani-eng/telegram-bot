import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:taranom_hamdeli/services/mobile_auth_service.dart';

void main() {
  test('center probe checks identity before capabilities and never sends credentials', () async {
    for (final status in [200, 302, 502]) {
      final paths = <String>[];
      final client = MobileAuthService(client: MockClient((req) async {
        paths.add(req.url.path);
        expect(req.method, 'GET');
        expect(req.headers.containsKey('authorization'), isFalse);
        expect(req.body, isEmpty);
        if (req.url.path.endsWith('/health')) {
          return http.Response('{"service":"taranom-mobile-api","ok":true,"api_version":1}', status);
        }
        return http.Response('{"api_version":1,"student_workflow_version":17,"student_code_auth":true,"counselor_assignment":true,"plan_receipts":true,"report_feedback":true,"advisor_messages":true,"advisor_aac":true,"plan_tasks":true}', 200);
      }));
      if (status == 200) {
        expect((await client.probeCenter()).usb, isFalse);
        expect(paths.last, '/api/v1/mobile/capabilities');
      } else {
        await expectLater(client.probeCenter(), throwsStateError);
        expect(paths.length, 1);
      }
      expect(paths.first, '/api/v1/mobile/health');
    }
  }, skip: const String.fromEnvironment('API_BASE_URL').isEmpty);

  test('inactive host or missing code support receives no credentials', () async {
    for (final status in [404, 200]) {
      final requests = <http.Request>[];
      final auth = MobileAuthService(client: MockClient((req) async {
        requests.add(req);
        return http.Response('{"api_version":1,"student_workflow_version":17,"counselor_assignment":true,"plan_receipts":true,"report_feedback":true}', status);
      }));
      await expectLater(auth.loginWithStudentCode('fixture', 'secret'), throwsStateError);
      expect(requests.single.url.path, '/api/v1/mobile/capabilities');
      expect(requests.single.method, 'GET');
      expect(requests.single.body, isEmpty);
      expect(requests.single.headers.containsKey('authorization'), isFalse);
    }
  }, skip: const String.fromEnvironment('API_BASE_URL').isEmpty);
  test('student code activation creates an offline-restorable account', () async {
    FlutterSecureStorage.setMockInitialValues({});
    var loginRequests = 0;
    final auth = MobileAuthService(client: MockClient((request) async {
      if (request.url.path.endsWith('/capabilities')) {
        return http.Response('{"api_version":1,"student_workflow_version":17,"student_code_auth":true,"counselor_assignment":true,"plan_receipts":true,"report_feedback":true}', 200);
      }
      if (request.url.path.endsWith('/student-code')) {
        final data = jsonDecode(request.body) as Map<String, dynamic>;
        expect(data['code'], 'APX-0000000000000000');
        loginRequests++;
        if (loginRequests == 1) {
          expect(data.containsKey('new_password'), isFalse);
          return http.Response('{"status":"password_change_required"}', 200);
        }
        expect(data['new_password'], 'fictional-new-password');
        return http.Response(jsonEncode({
          'status': 'authenticated',
          'access_token': 'fictional-access-token',
          'refresh_token': 'fictional-refresh-token',
          'refresh_expires_at': DateTime.now()
              .add(const Duration(days: 1))
              .toUtc()
              .toIso8601String(),
        }), 200);
      }
      if (request.url.path.endsWith('/profile')) {
        expect(request.headers['authorization'], 'Bearer fictional-access-token');
        return http.Response('{"student_id":42,"grade":"9","track":""}', 200);
      }
      expect(request.url.path, endsWith('/auth/refresh'));
      throw http.ClientException('offline');
    }));
    expect(await auth.loginWithStudentCode(
      'APX-0000000000000000', 'fictional-temp-password',
    ), isFalse);
    expect(await auth.cachedStudentId(), isNull);
    expect(await auth.loginWithStudentCode(
      'APX-0000000000000000', 'fictional-temp-password',
      newPassword: 'fictional-new-password',
    ), isTrue);
    expect(await auth.restoreSession(), isTrue);
    expect(await auth.cachedStudentId(), 42);
  }, skip: const String.fromEnvironment('API_BASE_URL').isEmpty);
  test('an unverifiable or expired session cannot open an offline account', () async {
    final origin = Uri.parse(const String.fromEnvironment('API_BASE_URL')).origin;
    for (final expiry in [null, 'invalid', '2000-01-01T00:00:00Z']) {
      FlutterSecureStorage.setMockInitialValues({
        'mobile_session_origin': origin,
        'mobile_refresh_token': 'fixture',
        'cached_student_id': '42',
        if (expiry != null) 'mobile_refresh_expires_at': expiry,
      });
      final auth = MobileAuthService(client: MockClient((_) async {
        throw http.ClientException('offline');
      }));
      expect(await auth.restoreSession(), isFalse);
    }
  }, skip: const String.fromEnvironment('API_BASE_URL').isEmpty);

  test('message history keeps assignment boundaries between pages', () async {
    final origin = Uri.parse(const String.fromEnvironment('API_BASE_URL')).origin;
    FlutterSecureStorage.setMockInitialValues({
      'mobile_session_origin': origin,
      'mobile_access_token': 'fixture',
      'cached_student_id': '42',
    });
    var reassigned = false;
    final auth = MobileAuthService(client: MockClient((request) async {
      final older = request.url.queryParameters['before'] == '5';
      return http.Response(jsonEncode({
        'assignment_id': older && reassigned ? 2 : 1,
        'next_before': older ? null : 5,
        'messages': [{'id': older ? 3 : 5}],
      }), 200);
    }));
    final history = await auth.fetchAdvisorMessages(42);
    expect(history['messages'], [{'id': 5}, {'id': 3}]);
    reassigned = true;
    await expectLater(auth.fetchAdvisorMessages(42), throwsStateError);
  }, skip: const String.fromEnvironment('API_BASE_URL').isEmpty);

}
