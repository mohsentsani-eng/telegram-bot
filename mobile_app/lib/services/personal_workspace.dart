import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

String personalWorkspaceKey(String? scope) =>
    scope == null ? 'apex360_offline_v1' : 'apex360_offline_v1_$scope';

Future<String?> readPersonalWorkspace(String key, String? scope) async {
  if (scope != null) return const FlutterSecureStorage().read(key: key);
  return (await SharedPreferences.getInstance()).getString(key);
}

Future<List<Map<String, dynamic>>> readPersonalTasks(String scope) async {
  final raw = await readPersonalWorkspace(personalWorkspaceKey(scope), scope);
  if (raw == null) return [];
  final data = jsonDecode(raw) as Map<String, dynamic>;
  return (data['tasks'] as List? ?? []).whereType<Map<String, dynamic>>().toList();
}
