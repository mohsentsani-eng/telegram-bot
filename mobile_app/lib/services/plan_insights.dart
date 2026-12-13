import 'live_plan.dart';

/// Compare two equal windows. Never treat a free report as fulfillment of a
/// target or the missed minutes of an upcoming session as a weakness.
class PlanInsights {
  PlanInsights(DateTime now, List<LiveRow> Function(DateTime) read) {
    final subjects = <String, List<LiveRow>>{};
    final week = <LiveRow>[];
    for (int i = 0; i < 14; i++) {
      final day = read(shiftDay(now, -i));
      final sum = PlanTotals(day).studied;
      if (i >= 7) {
        previous += sum;
        continue;
      }
      week.addAll(day);
      minutes += sum;
      if (day.any((r) => r.active)) days++;
      for (final row in day) {
        if (row.free || row.minutes == 0) continue;
        if (i == 0 &&
            !row.complete &&
            (row.start == null ||
                row.start! + row.minutes > now.hour * 60 + now.minute))
          continue;
        subjects.putIfAbsent(subjectKey(row.subject), () => []).add(row);
      }
    }
    goal = PlanGoal(week);
    totals = PlanTotals(week);
    final scores = <String, int>{};
    subjects.forEach((name, rows) {
      if (rows.length < 2) return;
      final target = PlanGoal(rows);
      scores[name] = 100 * target.credited ~/ target.total;
    });
    final names = scores.keys.toList()
      ..sort((a, b) => scores[a]!.compareTo(scores[b]!));
    if (names.isNotEmpty) {
      if (scores[names.last]! >= 80) strong = (names.last, scores[names.last]!);
      if (scores[names.first]! < 60)
        behind = (names.first, scores[names.first]!);
    }
  }
  int minutes = 0, previous = 0, days = 0;
  late final PlanGoal goal;
  late final PlanTotals totals;
  (String, int)? strong, behind;
}
