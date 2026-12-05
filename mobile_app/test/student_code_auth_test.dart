import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:taranom_hamdeli/services/mobile_auth_service.dart';

void main() {
  test('student code activation creates an offline-restorable account', () async {
    FlutterSecureStorage.setMockInitialValues({});
    var loginRequests = 0;
    final auth = MobileAuthService(client: MockClient((request) async {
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
