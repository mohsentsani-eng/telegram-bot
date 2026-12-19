import 'center_pairing.dart';
import 'live_plan.dart';
import 'active_curriculum.dart';
import 'plan_reminders.dart';
import 'dart:io';
import 'package:http/io_client.dart';
import 'package:cryptography/cryptography.dart';
import 'study_activity_store.dart';
import 'plan_task_queue.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

class MobileAuthService {
  factory MobileAuthService({http.Client? client}) =>
      client == null ? (_conference ?? _paired ?? _shared) : MobileAuthService._(client);

  MobileAuthService._(this._client, {this.conferenceId, this.center});
  static const pilot = bool.fromEnvironment('APEX_PILOT');
  static const _centerKey = 'apex_pilot_center_v1';
  final CenterPairing? center;
  static MobileAuthService? _paired;
  bool get needsCenter => pilot && center == null && conferenceId == null && !isLocalTest;

  static Future<void> restorePairing() async {
    if (_paired != null || !pilot) return;
    final raw = await _storage.read(key: _centerKey);
    if (raw == null) return;
    final config = CenterPairing.restore(raw);
    _paired = MobileAuthService._(config.client(), center: config);
  }

  static Future<void> pairCenter(List<int> raw, String code) async {
    final config = await CenterPairing.verify(raw, code);
    final previous = _paired;
    if (previous != null && previous.center!.id != config.id) {
      throw StateError('این گوشی به مرکز دیگری متصل است. با مدیر مرکز تماس بگیر.');
    }
    final client = config.client();
    final next = MobileAuthService._(client, center: config);
    try {
      await next.probeCenter();
      await _storage.write(key: _centerKey, value: utf8.decode(raw));
    } catch (_) {
      client.close();
      rethrow;
    }
    leaveConference();
    _paired = next;
    previous?._client.close();
  }
  final String? conferenceId;
  static MobileAuthService? _conference;
  static const conferenceUrl = 'https://127.0.0.1:8765';

  static Future<void> connectConference(List<int> pem) async {
    if (pem.isEmpty || pem.length > 8192) throw const FormatException('certificate size');
    final content = ascii.decode(pem).trim();
    final block = RegExp(r'^-----BEGIN CERTIFICATE-----\s+([A-Za-z0-9+/=\s]+)-----END CERTIFICATE-----$').firstMatch(content);
    if (block == null) throw const FormatException('certificate required');
    final der = base64Decode(block.group(1)!.replaceAll(RegExp(r'\s'), ''));
    final digest = await Sha256().hash(der);
    final id = digest.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final tls = SecurityContext(withTrustedRoots: false)..setTrustedCertificatesBytes(pem);
    final client = IOClient(HttpClient(context: tls)..idleTimeout=const Duration(seconds: 3)..findProxy = (_) => 'DIRECT');
    final account = MobileAuthService._(client, conferenceId: id);
    try {
      await account.checkCentralWorkflow(requireAdvisor: true, studentCode: true);
    } catch (_) {
      client.close();
      rethrow;
    }
    leaveConference();
    _conference = account;
  }

  static void leaveConference() {
    _conference?._client.close();
    _conference = null;
  }

  static final _shared = MobileAuthService._(http.Client());
  static const String _baseUrl = String.fromEnvironment('API_BASE_URL');
  static const _storage = FlutterSecureStorage();
  final http.Client _client;
  static const isLocalTest =
      kDebugMode && bool.fromEnvironment('APEX_LOCAL_TEST');
  static const _localUrl = 'http://127.0.0.1:8765';
  Future<bool>? _refreshing;
  final _activeSyncs = <int, Future<int>>{};
  bool _loggingOut = false;
  int _sessionGeneration = 0;

  String get _endpoint =>
      center?.origin ?? (conferenceId != null ? conferenceUrl : isLocalTest ? _localUrl : _baseUrl.replaceFirst(RegExp(r'/$'), ''));
  String get _origin => center != null ? 'center_${center!.id}' : conferenceId == null ? Uri.parse(_endpoint).origin : 'usb_$conferenceId';
  StudyActivityStore activityStore() =>
      StudyActivityStore(origin: !isLocalTest && isConfigured ? _origin : null);

  String _key(String key) => center != null ? '${_origin}_$key' : conferenceId != null ? 'apex_usb_${conferenceId}_$key' : isLocalTest ? 'apex_local_$key' : key;
  String _planKey(int id) => _key('study_plan_v1_$id');
  String _counselorKey(int id) => _key(
    isLocalTest
        ? 'counselor_context_v1_$id'
        : 'counselor_context_v1_${Uri.encodeComponent(_origin)}_$id',
  );
  String studyToolScope(int id) =>
      isLocalTest ? 'demo_$id' : 'student_${Uri.encodeComponent(_origin)}_$id';

  // Keep the historical preference keys for public and local-test accounts.
  String wellbeingScope(int id) => conferenceId == null && center == null
      ? '${isLocalTest ? "demo" : "student"}_$id' : studyToolScope(id);

  bool get isConfigured {
    final uri = Uri.tryParse(_endpoint);
    return isLocalTest ||
        (uri != null &&
            uri.scheme == 'https' &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty &&
            !uri.hasQuery &&
            !uri.hasFragment &&
            (uri.path.isEmpty || uri.path == '/'));
  }

  Future<http.Response> _request(
    Uri uri, {
    required String method,
    Map<String, String>? headers,
    String? body,
  }) async {
    // A previous test installation may have a cached offline session.
    // Never transmit it or new credentials to a retired staging hostname.
    if (needsCenter) throw http.ClientException('Center is not paired');
    final request = http.Request(method, uri)..followRedirects = false;
    if (center != null) {
      if (uri.origin != center!.origin) throw StateError('نشانی مرکز تغییر کرده است.');
      request.headers['X-Apex-Center'] = center!.id;
    }
    if (headers != null) request.headers.addAll(headers);
    if (body != null) request.body = body;
    return http.Response.fromStream(await _client.send(request));
  }

  Future<http.Response> _get(Uri uri, {Map<String, String>? headers}) =>
      _request(uri, method: 'GET', headers: headers);

  Future<http.Response> _post(
    Uri uri, {
    Map<String, String>? headers,
    String? body,
  }) => _request(uri, method: 'POST', headers: headers, body: body);

  Future<String?> _read(String key) => _storage.read(key: _key(key));

  Future<bool> _hasMatchingOrigin() async =>
      isConfigured &&
      (isLocalTest || await _read('mobile_session_origin') == _origin);

  Future<void> _saveSession(Map<String, dynamic> tokens) async {
    await _storage.write(
      key: _key('mobile_access_token'),
      value: tokens['access_token'] as String,
    );
    await _storage.write(
      key: _key('mobile_refresh_token'),
      value: tokens['refresh_token'] as String,
    );
    if (tokens['refresh_expires_at'] case final String expiresAt) {
      await _storage.write(
        key: _key('mobile_refresh_expires_at'),
        value: expiresAt,
      );
    }
    if (!isLocalTest) {
      await _storage.write(key: _key('mobile_session_origin'), value: _origin);
    }
  }

  Future<bool> loginWithStudentCode(
    String code,
    String password, {
    String? newPassword,
  }) async {
    if (!isConfigured || isLocalTest) {
      throw StateError('نشانی امن سامانه تنظیم نشده است.');
    }
    // Probe anonymously before transmitting student credentials to a dormant host.
    await checkCentralWorkflow(studentCode: true);
    final response = await _post(
      Uri.parse('$_endpoint/api/v1/mobile/auth/student-code'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'code': code.trim(),
        'password': password,
        if (newPassword != null) 'new_password': newPassword,
      }),
    ).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw StateError(switch (response.statusCode) {
        401 => 'کد یا رمز پذیرفته نشد. برای بازیابی رمز با مرکز تماس بگیر.',
        404 => 'سامانهٔ مرکز فعلاً در دسترس نیست. می‌توانی داشبورد آفلاین را باز کنی.',
        422 => 'یک رمز تازه و متفاوت با حداقل ۱۲ نویسه انتخاب کن.',
        429 => 'سامانه مشغول است. کمی بعد دوباره تلاش کن.',
        _ => 'ورود ممکن نشد. اتصال سامانه را بررسی کن.',
      });
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (data['status'] == 'password_change_required') return false;
    if (data['status'] != 'authenticated') {
      throw const FormatException('Unexpected authentication response');
    }
    await clearSession();
    await _saveSession(data);
    try {
      await fetchStudentProfile();
    } catch (_) {
      await clearSession();
      rethrow;
    }
    return true;
  }

  Future<void> loginLocally(String code) async {
    if (!isLocalTest) throw StateError('ورود آزمایشی فعال نیست.');
    final response = await _post(
      Uri.parse('$_endpoint/api/v1/mobile/auth/local'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'code': code}),
    ).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200)
      throw Exception('کد ورود آزمایشی پذیرفته نشد.');
    await clearSession();
    await _saveSession(jsonDecode(response.body) as Map<String, dynamic>);
    await fetchStudentProfile();
  }

  Future<void> clearSession() async {
    _sessionGeneration++;
    final id = await cachedStudentId();
    if (id != null) {
      for (final source in ['personal', 'advisor']) {
        await PlanReminders.replace('personal_${studyToolScope(id)}', source, []);
      }
      await _storage.delete(key: _planKey(id));
      if (isConfigured) await _storage.delete(key: _counselorKey(id));
    }
    await _storage.delete(key: _key('mobile_session_origin'));
    await _storage.delete(key: _key('mobile_access_token'));
    await _storage.delete(key: _key('mobile_refresh_token'));
    await _storage.delete(key: _key('mobile_refresh_expires_at'));
    await _storage.delete(key: _key('cached_student_id'));
  }

  /// Revoke the server session before clearing local credentials.
  /// If offline, credentials are cleared locally; the remote session expires later.
  Future<void> logout() async {
    _loggingOut = true;
    _sessionGeneration++;
    try {
      // Wait for a rotating session to finish before revoking its new tokens.
      try {
        await _refreshing;
      } on Exception {
        // Logout still clears local credentials when refresh is unavailable.
      }
      final access = await _read('mobile_access_token');
      final refresh = await _read('mobile_refresh_token');
      if (access != null && refresh != null && await _hasMatchingOrigin()) {
        await _post(
          Uri.parse('$_endpoint/api/v1/mobile/auth/logout'),
          headers: {
            'Authorization': 'Bearer $access',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'refresh_token': refresh}),
        ).timeout(const Duration(seconds: 8));
      }
    } catch (_) {
      // Local logout must work offline. The server token expires on its own.
    } finally {
      try {
        await clearSession();
      } finally {
        _loggingOut = false;
      }
    }
  }

  Future<bool> restoreSession() async {
    if (!await _hasMatchingOrigin()) return false;
    try {
      return await _refreshSession();
    } on Exception {
      // Keep the previously authenticated account available during outages.
      final expiresAt = DateTime.tryParse(
        await _read('mobile_refresh_expires_at') ?? '',
      );
      return (expiresAt != null && expiresAt.isAfter(DateTime.now())) &&
          await _read('mobile_refresh_token') != null &&
          await cachedStudentId() != null;
    }
  }

  Future<bool> _refreshSession() =>
      _refreshing ??= _rotateSession().whenComplete(() => _refreshing = null);

  Future<bool> _rotateSession() async {
    if (!await _hasMatchingOrigin()) return false;
    final refresh = await _read('mobile_refresh_token');
    if (refresh == null) return false;
    final response = await _post(
      Uri.parse('$_endpoint/api/v1/mobile/auth/refresh'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'refresh_token': refresh}),
    ).timeout(const Duration(seconds: 8));
    if (response.statusCode == 401 || response.statusCode == 403) {
      await clearSession();
      return false;
    }
    if (response.statusCode != 200) {
      throw http.ClientException('Session refresh unavailable');
    }
    await _saveSession(jsonDecode(response.body) as Map<String, dynamic>);
    return true;
  }

  Future<http.Response> _authenticatedRequest(
    Future<http.Response> Function(String) send, {
    int? studentId,
  }) async {
    final generation = _sessionGeneration;
    Future<http.Response> sendForCurrentSession(String token) async {
      final validStudent =
          studentId == null || await cachedStudentId() == studentId;
      if (!validStudent || _loggingOut || generation != _sessionGeneration) {
        throw StateError('حساب دانش‌آموز تغییر کرده است.');
      }
      final response = await send(token);
      if (_loggingOut || generation != _sessionGeneration) {
        throw StateError('حساب دانش‌آموز تغییر کرده است.');
      }
      return response;
    }

    if (!await _hasMatchingOrigin()) {
      throw StateError('برای این سامانه دوباره وارد حساب خود شوید.');
    }
    final access = await _read('mobile_access_token');
    if (access == null) throw StateError('ابتدا وارد حساب خود شوید.');
    final response = await sendForCurrentSession(access);
    if (response.statusCode != 401) return response;
    // A concurrent request may already have rotated this access token.
    final current = await _read('mobile_access_token');
    if (_loggingOut || generation != _sessionGeneration) {
      throw StateError('حساب دانش‌آموز تغییر کرده است.');
    }
    if (current == access && !await _refreshSession()) {
      throw StateError('نشست منقضی شده است. دوباره وارد شوید.');
    }
    final refreshed = await _read('mobile_access_token');
    if (refreshed == null) throw StateError('دوباره وارد شوید.');
    return sendForCurrentSession(refreshed);
  }

  Future<http.Response> _studentGet(String resource, {int? studentId}) =>
      _authenticatedRequest(
        (token) => _get(
          Uri.parse('$_endpoint/api/v1/mobile/student/$resource'),
          headers: {'Authorization': 'Bearer $token'},
        ).timeout(const Duration(seconds: 8)),
        studentId: studentId,
      );

  Future<Map<String, dynamic>?> cachedCounselor(int studentId) async {
    final raw = await _storage.read(key: _counselorKey(studentId));
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchCounselor(int studentId) async {
    final response = await _studentGet('counselor', studentId: studentId);
    if (response.statusCode != 200 || await cachedStudentId() != studentId) {
      throw StateError('دریافت اطلاعات مشاور ممکن نشد.');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (!data.containsKey('assignment') || !data.containsKey('plan')) {
      throw const FormatException('Invalid counselor response');
    }
    await _storage.write(
      key: _counselorKey(studentId),
      value: jsonEncode(data),
    );
    if (!_loggingOut && await cachedStudentId() == studentId) {
      final curriculum=ActiveCurriculum.fromProfile(await cachedLearningProfile(studentId));
      final now=DateTime.now();
      final plan=publishedForWeek(data['plan'] as Map?,now);
      final rows=dailyPlan(now,[],plan,await activityStore().read(studentId),curriculum:curriculum);
      final agenda=reminderAgenda(curriculum,advisor:plan,completed:rows);
      if(!_loggingOut && await cachedStudentId()==studentId){
        final scope='personal_${studyToolScope(studentId)}';
        await PlanReminders.replace(scope,'advisor',agenda.slots,reviews:agenda.reviews);
        for(final row in rows.where((r)=>r.slot!=null&&r.active)){
          await PlanReminders.started(scope,row.slot!,now,scope,completed:row.complete);
        }
      }
    }
    return data;
  }

  // The encrypted workspace is the offline queue. Keep only the acknowledged
  // revision and digest here, scoped to this server, student and assignment.
  Future<void> shareTargets(int id,int assignment,List<Map<String,dynamic>> cells)async{
    if(await cachedStudentId()!=id||_loggingOut)return;
    final key=_key('personal_targets_${studyToolScope(id)}_$assignment');
    final ack=await _storage.read(key:key);
    if(ack==null&&cells.isEmpty)return;
    final hash=base64Encode((await Sha256().hash(utf8.encode(jsonEncode(cells)))).bytes);
    if(ack?.endsWith(':$hash')==true)return;
    final revision=ack==null?0:int.parse(ack.split(':').first);
    final response=await _authenticatedRequest((token)=>_post(
      Uri.parse('$_endpoint/api/v1/mobile/student/personal-plan'),
      headers:{'Authorization':'Bearer $token','Content-Type':'application/json; charset=utf-8'},
      body:jsonEncode({'assignment_id':assignment,'revision':revision,'cells':cells})
    ).timeout(const Duration(seconds:8)),studentId:id);
    if(response.statusCode==409)throw StateError('برنامه در دستگاه دیگری تغییر کرده است.');
    if(response.statusCode!=200)throw const HttpException('Pending plan');
    final next=jsonDecode(response.body)['revision'] as int;
    await _storage.write(key:key,value:'$next:$hash');
  }

  Future<Map<String, dynamic>> confirmPlan(int studentId, int planId) async {
    final response = await _authenticatedRequest(
      (token) => _post(
        Uri.parse(
          '$_endpoint/api/v1/mobile/student/counselor/plans/$planId/receipt',
        ),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 8)),
      studentId: studentId,
    );
    if (response.statusCode != 200) {
      throw StateError('تأیید دریافت برنامه ممکن نشد.');
    }
    return fetchCounselor(studentId);
  }

  Future<String> requestCoaching({
    required int studentId,
    required int assignmentId,
    required String eventId,
    required String topic,
  }) async {
    final response = await _authenticatedRequest(
      (token) => _post(
        Uri.parse(
          '$_endpoint/api/v1/mobile/student/counselor/coaching-requests',
        ),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'assignment_id': assignmentId,
          'event_id': eventId,
          'topic': topic,
        }),
      ).timeout(const Duration(seconds: 8)),
      studentId: studentId,
    );
    if (response.statusCode != 200) {
      throw StateError('درخواست برای این گزارش یا مشاور در دسترس نیست.');
    }
    return (jsonDecode(response.body) as Map<String, dynamic>)['topic']
        as String;
  }

  final _planTaskOperations = <int, Future<void>>{};

  Future<T> _withTaskQueue<T>(
    int studentId, Future<T> Function(PlanTaskQueue) operation,
  ) async {
    final previous = _planTaskOperations[studentId];
    final run = () async {
      await previous;
      if (_loggingOut || !await _hasMatchingOrigin() || await cachedStudentId() != studentId) {
        throw StateError('Student session unavailable');
      }
      return operation(PlanTaskQueue(studyToolScope(studentId)));
    }();
    final barrier = run.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    _planTaskOperations[studentId] = barrier;
    try {
      return await run;
    } finally {
      if (identical(_planTaskOperations[studentId], barrier)) {
        _planTaskOperations.remove(studentId);
      }
    }
  }

  Future<Set<PendingPlanTask>> pendingPlanTasks(int studentId) =>
      _withTaskQueue(studentId, (queue) => queue.read());

  Future<Set<PendingPlanTask>> queuePlanTask(int studentId, PendingPlanTask task) =>
      _withTaskQueue(studentId, (queue) async {
        final entries = await queue.read();
        if (entries.length >= 120 && !entries.contains(task)) {
          throw StateError('Task queue is full');
        }
        entries.add(task);
        await queue.write(entries);
        return entries;
      });

  Future<Set<PendingPlanTask>> syncPlanTasks(
    int studentId, Map<String, dynamic> counselor,
  ) => _withTaskQueue(studentId, (queue) async {
    final assignment = counselor['assignment'] as Map<String, dynamic>?;
    final plan = counselor['plan'] as Map<String, dynamic>?;
    final entries = await queue.read();
    final tasks = (plan?['tasks'] as List? ?? []).cast<Map<String, dynamic>>();
    var refresh = false;
    for (final entry in entries.toList()) {
      if (entry.assignment != assignment?['id'] || entry.plan != plan?['id']) continue;
      final taskIndex = tasks.indexWhere((task) => task['index'] == entry.index);
      if (taskIndex == -1) continue;
      if (tasks[taskIndex]['completed'] != true) {
        final response = await _authenticatedRequest(
          (token) => _post(
            Uri.parse('$_endpoint/api/v1/mobile/student/counselor/plans/${entry.plan}/tasks/${entry.index}/complete'),
            headers: {'Authorization': 'Bearer $token'},
          ).timeout(const Duration(seconds: 8)),
          studentId: studentId,
        );
        if (response.statusCode != 200) break;
        final ack = jsonDecode(response.body) as Map;
        if (ack['plan_id'] != entry.plan || ack['task_index'] != entry.index ||
            ack['completed'] != true) break;
        refresh = true;
        continue;
      }
      entries.remove(entry);
      await queue.write(entries);
    }
    if (refresh) {
      final current = await fetchCounselor(studentId);
      final activeAssignment = (current['assignment'] as Map?)?['id'];
      final activePlan = current['plan'] as Map?;
      final completed = (activePlan?['tasks'] as List? ?? [])
          .where((task) => task['completed'] == true)
          .map((task) => task['index']).toSet();
      entries.removeWhere((task) => task.assignment == activeAssignment &&
          task.plan == activePlan?['id'] && completed.contains(task.index));
      await queue.write(entries);
      counselor.addAll(current);
    }
    return entries;
  });

  Future<Set<PendingPlanTask>> discardPriorPlanTasks(
    int studentId, int? assignment, int? plan,
  ) => _withTaskQueue(studentId, (queue) async {
    final active = (await queue.read()).where((task) =>
        task.assignment == assignment && task.plan == plan).toSet();
    await queue.write(active);
    return active;
  });

  Future<Map<String, dynamic>> fetchAdvisorMessages(int studentId) async {
    Future<Map<String, dynamic>> page(String path) async {
      final response = await _studentGet(path, studentId: studentId);
      if (response.statusCode != 200) {
        throw StateError('دریافت پیام‌ها ممکن نشد.');
      }
      return jsonDecode(response.body) as Map<String, dynamic>;
    }

    const path = 'counselor/messages';
    final first = await page(path);
    final messages = List<dynamic>.of(first['messages'] as List);
    var cursor = first['next_before'] as int?;
    while (cursor != null) {
      final older = await page('$path?before=$cursor');
      if (older['assignment_id'] != first['assignment_id']) {
        throw StateError('تخصیص مشاور تغییر کرد. صفحه را تازه‌سازی کن.');
      }
      messages.addAll(older['messages'] as List);
      final next = older['next_before'] as int?;
      if (next != null && next >= cursor) {
        throw const FormatException('Invalid message cursor');
      }
      cursor = next;
    }
    return {...first, 'messages': messages};
  }

  Future<void> markAdvisorMessageRead(int studentId, int messageId) async {
    final response = await _authenticatedRequest(
      (token) => _post(Uri.parse('$_endpoint/api/v1/mobile/student/counselor/messages/$messageId/read'),
        headers: {'Authorization': 'Bearer $token'}).timeout(const Duration(seconds: 8)),
      studentId: studentId,
    );
    if (response.statusCode != 200) throw StateError('تأیید خواندن پیام ثبت نشد.');
  }

  Future<Uint8List> fetchAdvisorMedia(int studentId, int messageId, {bool attachment = false}) async {
    final response = await _studentGet('counselor/messages/$messageId/${attachment ? 'attachment' : 'audio'}', studentId: studentId);
    if (response.statusCode != 200 || response.bodyBytes.length > 640044) {
      throw StateError('دریافت صدا ممکن نشد.');
    }
    return response.bodyBytes;
  }

  Future<int?> sendAdvisorMessage(int studentId, Map<String, dynamic> message) async {
    final response = await _authenticatedRequest(
      (token) => _post(
        Uri.parse('$_endpoint/api/v1/mobile/student/counselor/messages'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json; charset=utf-8',
        },
        body: jsonEncode(message),
      ).timeout(const Duration(seconds: 15)),
      studentId: studentId,
    );
    if (response.statusCode != 200) {
      throw StateError(switch (response.statusCode) {
        404 => 'مسیر پیام یا تخصیص مشاور در دسترس نیست. پس از اتصال تازه‌سازی کن.',
        409 => 'این پیام با اطلاعات قبلی هم‌خوان نیست و در صف مانده است.',
        422 => 'قالب یا اندازهٔ پیام پذیرفته نشد. پیام تازه‌ای آماده کن.',
        429 => 'ظرفیت صندوق مشاور پر است. پیام در صف می‌ماند.',
        _ => 'ارسال پیام تأیید نشد.',
      });
    }
    final ack = jsonDecode(response.body) as Map;
    if (ack['event_id'] != message['event_id']) {
      throw StateError('تأیید سرور با این پیام هم‌خوان نیست.');
    }
    final id = ack['message_id'];
    return id is int && id > 0 ? id : null;

  }

  Future<void> sendEquationHelp(
    int studentId, int assignmentId, Map<String, dynamic> request,
  ) async {
    final response = await _authenticatedRequest(
      (token) => _post(
        Uri.parse('$_endpoint/api/v1/mobile/student/counselor/equation-help'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({...request, 'assignment_id': assignmentId}),
      ).timeout(const Duration(seconds: 8)),
      studentId: studentId,
    );
    if (response.statusCode != 200 ||
        (jsonDecode(response.body) as Map)['event_id'] != request['event_id']) {
      throw StateError('ارسال محل توقف ممکن نشد.');
    }
  }

  String _learningProfileKey(int id) => 'apex_learning_profile_${studyToolScope(id)}';

  Future<Map<String, dynamic>?> cachedLearningProfile(int id) async {
    final raw = await _storage.read(key: _learningProfileKey(id));
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> fetchReportFeedback(int studentId, {String? day, String? ref}) async {
    final filter = day == null || ref == null || ref.isEmpty ? '' :
        '?${Uri(queryParameters:{'day':day,'ref':ref}).query}';
    // A conference TLS connection may be stale after a network transition.
    // Retry only this read, and only in the same authenticated session.
    final generation = _sessionGeneration;
    Future<http.Response> read() => _studentGet(
      'study-activities/feedback$filter', studentId: studentId);
    final http.Response response;
    try {
      response = await read();
    } on Exception catch (error) {
      if (_loggingOut || generation != _sessionGeneration ||
          (error is! TimeoutException && error is! http.ClientException && error is! SocketException)) {
        rethrow;
      }
      return _decodeFeedback(await read());
    }
    return _decodeFeedback(response);
  }

  List<Map<String,dynamic>> _decodeFeedback(http.Response response) {
    if (response.statusCode != 200) {
      throw StateError('دریافت بازخورد ممکن نشد.');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    return (body['feedback'] as List<dynamic>).cast<Map<String, dynamic>>();
  }

  Future<int?> cachedStudentId() async {
    final id = await _storage.read(key: _key('cached_student_id'));
    return id == null ? null : int.tryParse(id);
  }

  /// Fetches only the currently authenticated student's profile.
  /// Refreshes expired access credentials once; never accepts a student ID.
  Future<Map<String, dynamic>> fetchStudentProfile({int? expectedId}) async {
    final response = await _studentGet('profile',studentId:expectedId);
    if (response.statusCode != 200) {
      throw Exception('دریافت مشخصات حساب ممکن نشد. دوباره تلاش کنید.');
    }
    final profile = jsonDecode(response.body) as Map<String, dynamic>;
    final id = (profile['student_id'] as num).toInt();
    if(expectedId!=null){
      if(id!=expectedId||await cachedStudentId()!=id)throw StateError('حساب تغییر کرده است.');
    } else {
      await _storage.write(key: _key('cached_student_id'), value: id.toString());
    }
    await _storage.write(
      key: _learningProfileKey(id),
      value: jsonEncode({
        'grade': profile['grade'], 'track': profile['track'],
        if (profile['first_name'] is String) 'first_name': profile['first_name'],
      }),
    );
    return profile;
  }

  /// Send pending activities in batches, acknowledging only IDs confirmed by server.
  Future<int> syncStudyActivities(int studentId, StudyActivityStore store) {
    if (!isConfigured || store.origin != activityStore().origin) {
      return Future.error(StateError('این صف گزارش متعلق به این سامانه نیست.'));
    }
    return _activeSyncs.putIfAbsent(
        studentId,
        () => _sendPending(
          studentId,
          store,
        ).whenComplete(() {
          _activeSyncs.remove(studentId);
        }),
      );

  }

  Future<int> _sendPending(int studentId, StudyActivityStore store) async {
    if (await cachedStudentId() != studentId) {
      throw StateError('شناسه حساب با گزارش‌های محلی مطابقت ندارد.');
    }
    final pending = (await store.read(studentId)).reversed
        .where((a) => a['sync_state'] != 'synced')
        .toList();
    var synced = 0;
    var hasConflict = false;

    Future<void> sendBatch(List<Map<String, dynamic>> batch) async {
      Future<http.Response> send(String token) => _post(
        Uri.parse('$_endpoint/api/v1/mobile/student/study-activities/sync'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'activities': [for(final a in batch) Map.of(a)..remove('timer_id')]}),
      ).timeout(const Duration(seconds: 20));
      final response = await _authenticatedRequest(send, studentId: studentId);
      // The server rolls back the entire batch on conflict. Isolate bad IDs
      // while allowing other reports to sync with their original IDs.
      if (response.statusCode == 409 && batch.length > 1) {
        final midpoint = batch.length ~/ 2;
        await sendBatch(batch.sublist(0, midpoint));
        await sendBatch(batch.sublist(midpoint));
        return;
      }
      if (response.statusCode == 409) {
        hasConflict = true;
        return;
      }
      if (response.statusCode != 200) {
        throw StateError(
          'همگام‌سازی انجام نشد (کد ${response.statusCode}). گزارش‌ها روی گوشی باقی می‌مانند.',
        );
      }
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final ids = (body['accepted_event_ids'] as List<dynamic>).cast<String>();
      final expected = batch.map((e) => e['event_id'] as String).toSet();
      if (ids.length != expected.length ||
          ids.toSet().length != expected.length ||
          !expected.containsAll(ids)) {
        throw StateError('تأیید سرور با گزارش‌های ارسالی مطابقت ندارد.');
      }
      await store.markSynced(studentId, ids);
      synced += ids.length;
    }

    for (var offset = 0; offset < pending.length; offset += 50) {
      await sendBatch(pending.skip(offset).take(50).toList());
    }
    if (hasConflict) {
      throw StateError('گزارش‌های دارای تعارض روی گوشی باقی ماندند.');
    }
    return synced;
  }

  static const _officialBotUsername = 'TaranomHamDeliBot';
  static const _botUsername = String.fromEnvironment(
    'APEX_TELEGRAM_BOT_USERNAME',
    defaultValue: _officialBotUsername,
  );

  Future<void> openRegistration() async {
    await checkCentralWorkflow();
    final uri = Uri.https('t.me', '/$_botUsername', {'start': 'apex360'});
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw StateError('باز کردن ربات ثبت‌نام ممکن نشد.');
    }
  }

  // Explicit field check only. No account data, authorization or redirects.
  Future<({String host, int elapsedMs, bool usb})> probeCenter() async {
    if (!isConfigured || isLocalTest) {
      throw StateError('اتصال به مرکز روی این نسخه تنظیم نشده است.');
    }
    final timer = Stopwatch()..start();
    final uri = Uri.parse('$_endpoint/api/v1/mobile/health');
    final response = await _get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw StateError('پاسخ مرکز ${response.statusCode} بود. فعلاً از بخش آفلاین استفاده کن.');
    }
    final info = jsonDecode(response.body);
    if (info is! Map || info['ok'] != true ||
        info['service'] != 'taranom-mobile-api' || info['api_version'] != 1) {
      throw StateError('هویت سامانه تأیید نشد. کد و رمز وارد نکن.');
    }
    await checkCentralWorkflow(studentCode: true, requireAdvisor: true);
    return (host: uri.host, elapsedMs: timer.elapsedMilliseconds, usb: conferenceId != null);
  }

  Future<void> checkCentralWorkflow({bool requireAdvisor = false, bool studentCode = false}) async {
    if (!isConfigured || isLocalTest) {
      throw StateError(
        'نشانی HTTPS سامانه مرکزی برای این ساخت تنظیم نشده است.',
      );
    }
    final response = await _get(
      Uri.parse('$_endpoint/api/v1/mobile/capabilities'),
    ).timeout(const Duration(seconds: 8));
    if (studentCode && const [502, 503, 504].contains(response.statusCode)) {
      throw StateError('مرکز فعلاً پاسخ نمی‌دهد. می‌توانی داشبورد آفلاین را باز کنی.');
    }
    if (studentCode && response.statusCode == 404) {
      throw StateError('سامانهٔ مرکز فعلاً در دسترس نیست. می‌توانی داشبورد آفلاین را باز کنی.');
    }
    if (response.statusCode == 404) {
      if (response.headers['x-railway-fallback'] == 'true') {
        throw StateError('میزبان آزمایشی سرویس فعالی ندارد (۴۰۴). ضبط محلی و یادگیری آفلاین در دسترس‌اند.');
      }
      throw StateError('مسیر قابلیت‌های سامانه در دسترس نیست (۴۰۴). می‌توانی آفلاین ادامه بدهی.');
    }
    if (response.statusCode != 200) {
      throw StateError(
        'قرارداد اتصال در سامانه در دسترس نیست (کد ${response.statusCode}).',
      );
    }
    final data = jsonDecode(response.body);
    if (data is! Map ||
        (center != null && (data['center_id'] != center!.id ||
          data['authentication'] != 'student-code' || data['personal_plan_sync'] != true)) ||
        data['api_version'] != 1 ||
        data['student_workflow_version'] is! int ||
        (data['student_workflow_version'] as int) < 17 ||
        (studentCode && data['student_code_auth'] != true) ||
        (!studentCode && !requireAdvisor &&
            (data['authentication'] != 'telegram-deep-link-approval' ||
                (conferenceId == null && (data['telegram_bot_username'] ?? _officialBotUsername) != _botUsername))) ||
        data['counselor_assignment'] != true ||
        data['plan_receipts'] != true ||
        data['report_feedback'] != true) {
      throw StateError(
        'امکانات لازم برای این روش ورود در مرکز فعال نیست.',
      );
    }
    if (requireAdvisor &&
        (data['advisor_messages'] != true ||
            data['advisor_aac'] != true ||
            data['plan_tasks'] != true)) {
      throw StateError(
        'سامانه هنوز پیام، صوت و تکلیف مشاور را فعال نکرده است. پیش‌نویس روی گوشی در دسترس است.',
      );
    }
  }

  Future<void> loginWithTelegram({
    required void Function(String) onStatus,
  }) async {
    onStatus('در حال بررسی اتصال به سامانهٔ مرکزی…');
    await checkCentralWorkflow();
    onStatus('در حال ساخت درخواست ورود امن…');
    final created = await _post(
      Uri.parse('$_endpoint/api/v1/mobile/auth/challenge'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'platform': 'flutter'}),
    ).timeout(const Duration(seconds: 8));
    if (created.statusCode == 404) {
      throw Exception(
        'قابلیت ورود اپ هنوز روی سرور فعال نشده است. لطفاً منتظر نسخه متصل به سرور آزمایشی باشید.',
      );
    }
    if (created.statusCode == 502 ||
        created.statusCode == 503 ||
        created.statusCode == 504) {
      throw Exception('سرور موقتاً در دسترس نیست. کمی بعد دوباره امتحان کنید.');
    }
    if (created.statusCode != 200) {
      throw Exception(
        'ساخت درخواست ورود ناموفق بود (کد ${created.statusCode}).',
      );
    }
    final challenge = jsonDecode(created.body) as Map<String, dynamic>;
    final challengeId = challenge['challenge_id'] as String;
    final verificationUrl = Uri.parse(challenge['verification_url'] as String);
    if (verificationUrl.scheme != 'https' ||
        verificationUrl.host != 't.me' ||
        verificationUrl.userInfo.isNotEmpty ||
        verificationUrl.port != 443 ||
        verificationUrl.hasFragment ||
        verificationUrl.path != '/$_botUsername' ||
        verificationUrl.queryParametersAll.length != 1 ||
        verificationUrl.queryParametersAll['start']?.length != 1) {
      throw Exception('پیوند تأیید ورود معتبر نیست.');
    }
    final start = verificationUrl.queryParameters['start'];
    if (start == null) throw Exception('پیوند تأیید ورود معتبر نیست.');
    final parts = start.split('_');
    if (parts.length != 3 ||
        parts[0] != 'mobile' ||
        parts[1] != challengeId ||
        !RegExp(r'^[a-f0-9]{12}$').hasMatch(challengeId) ||
        !RegExp(r'^[a-f0-9]{32}$').hasMatch(parts[2]))
      throw Exception('شناسه درخواست ورود معتبر نیست.');
    final secret = parts[2];

    onStatus('در تلگرام، ورود به اپلیکیشن را تأیید کنید.');
    final launched = await launchUrl(
      verificationUrl,
      mode: LaunchMode.externalApplication,
    );
    if (!launched) throw Exception('باز کردن تلگرام ممکن نشد.');
    final expiry = DateTime.now().add(
      Duration(seconds: (challenge['expires_in'] as num).toInt()),
    );
    while (DateTime.now().isBefore(expiry)) {
      await Future<void>.delayed(
        Duration(seconds: (challenge['poll_interval_seconds'] as num).toInt()),
      );
      final response = await _post(
        Uri.parse('$_endpoint/api/v1/mobile/auth/challenge/$challengeId'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'secret': secret}),
      ).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200)
        throw Exception('بررسی وضعیت ورود ناموفق بود.');
      final result = jsonDecode(response.body) as Map<String, dynamic>;
      if (result['status'] == 'authenticated') {
        await clearSession();
        await _saveSession(result);
        await fetchStudentProfile();
        onStatus('ورود با موفقیت تأیید شد.');
        return;
      }
      if (result['status'] == 'expired')
        throw Exception('مهلت ورود تمام شد. دوباره تلاش کنید.');
      if (result['status'] == 'consumed')
        throw Exception('این درخواست قبلاً استفاده شده است.');
      onStatus('منتظر تأیید شما در ربات تلگرام هستیم...');
    }
    throw Exception('زمان تأیید ورود به پایان رسید. دوباره تلاش کنید.');
  }
}
