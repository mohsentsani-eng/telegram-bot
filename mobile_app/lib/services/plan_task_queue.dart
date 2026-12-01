import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

typedef PendingPlanTask = ({int assignment, int plan, int index});

class PlanTaskQueue {
  PlanTaskQueue(String scope) : _key = 'apex_plan_task_queue_v1_$scope';

  static const _storage = FlutterSecureStorage();
  final String _key;

  Future<Set<PendingPlanTask>> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return {};
    return {
      for (final row in jsonDecode(raw) as List<dynamic>)
        (assignment: row[0] as int, plan: row[1] as int, index: row[2] as int),
    };
  }

  Future<void> write(Set<PendingPlanTask> entries) => _storage.write(
        key: _key,
        value: jsonEncode([
          for (final entry in entries)
            [entry.assignment, entry.plan, entry.index],
        ]),
      );
}
