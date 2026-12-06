import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

String personalWorkspaceKey(String? scope) =>
    scope == null ? 'apex360_offline_v1' : 'apex360_offline_v1_$scope';

Future<String?> readPersonalWorkspace(String key, String? scope) async {
  if (scope != null) return const FlutterSecureStorage().read(key: key);
  return (await SharedPreferences.getInstance()).getString(key);
}

Future<({List<Map<String, dynamic>> tasks, List<Map<String, dynamic>> reports})> readPersonalPlanAndReports(String scope) async {
  final raw = await readPersonalWorkspace(personalWorkspaceKey(scope), scope);
  if (raw == null) return (tasks: <Map<String, dynamic>>[], reports: <Map<String, dynamic>>[]);
  final data = jsonDecode(raw) as Map<String, dynamic>;
  List<Map<String, dynamic>> rows(String key) =>
      (data[key] as List? ?? []).whereType<Map<String, dynamic>>().toList();
  return (tasks: rows('tasks'), reports: rows('reports'));
}
