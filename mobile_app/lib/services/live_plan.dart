import 'plan_reminders.dart';

typedef PlanMap = Map<String, dynamic>;
String dayKey(DateTime date) => date.toIso8601String().substring(0, 10);
DateTime shiftDay(DateTime d, int offset) =>
    DateTime(d.year, d.month, d.day + offset);
DateTime weekStart(DateTime d) => shiftDay(d, -((d.weekday + 1) % 7));
const dayNames = [
  'دوشنبه',
  'سه‌شنبه',
  'چهارشنبه',
  'پنجشنبه',
  'جمعه',
  'شنبه',
  'یکشنبه'
];

String subjectKey(String name) {
  final clean = name.trim().replaceAll('ي', 'ی').replaceAll('ك', 'ک');
  return clean == 'ریاضیات' ? 'ریاضی' : clean;
}

int _count(Object? n) => n is int && n >= 0 ? n : 0;

/// One occurrence, projected from the existing calendars and local report stores.
/// The row is never persisted as a second, independently editable plan.
class LiveRow {
  LiveRow(this.day, this.ref, this.subject,
      {this.topic = '',
      this.start,
      this.minutes = 0,
      this.tests = 0,
      this.written = 0,
      this.checked = false,
      this.task,
      this.slot});
  final String day, ref, subject, topic;
  final int? start;
  final int minutes, tests, written;
  final bool checked;
  final PlanMap? task;
  final StudySlot? slot;
  int studied = 0, solved = 0, answered = 0;
  bool pending = false;
  bool get advisor => ref.startsWith('c-') || ref.startsWith('h-');
  bool get free => ref.isEmpty;
  String get source => free
      ? 'آزاد'
      : advisor
          ? 'مشاور'
          : 'شخصی';
  bool get active => studied + solved + answered > 0;
  bool get complete =>
      checked ||
      (active &&
          minutes + tests + written > 0 &&
          studied >= minutes &&
          solved >= tests &&
          answered >= written);
  String get status => complete
      ? 'انجام شد'
      : active
          ? 'در جریان'
          : 'در انتظار';
  double get fraction {
    if (complete) return 1;
    final parts = [
      if (minutes > 0) studied / minutes,
      if (tests > 0) solved / tests,
      if (written > 0) answered / written
    ];
    return parts.isEmpty
        ? 0
        : parts.fold<double>(0, (sum, x) => sum + x.clamp(0, 1)) / parts.length;
  }

  String get title => [subject, if (topic.isNotEmpty) topic].join(' · ');
  PlanMap link(int count) => {
        'ref': ref,
        'day': day,
        'topic': topic,
        'minutes': minutes,
        'tests': tests,
        'written': written,
        'answered': count
      };
  String get reportSubject =>
      subject.length > 80 ? subject.substring(0, 80) : subject;
}

LiveRow? matchLive(List<LiveRow> rows, String subject, {String? ref}) {
  final matches = rows.where((r) =>
      !r.free &&
      (ref != null && ref.isNotEmpty
          ? r.ref == ref
          : subjectKey(r.reportSubject) == subjectKey(subject)));
  return matches.length == 1 ? matches.single : null;
}

List<LiveRow> dailyPlan(
    DateTime date, List<PlanMap> tasks, Map? plan, Iterable<PlanMap> reports) {
  final day = dayKey(date);
  final slots = personalSlots(tasks);
  final rows = <LiveRow>[];
  for (final (index, t) in tasks.indexed) {
    if (t['date'] != day) continue;
    final minute = clockMinute(t['startMinute']);
    final ref = 'p-${t['id'] ?? 'legacy-$day-$minute-$index'}';
    rows.add(LiveRow(day, ref, t['title'].toString(),
        start: minute,
        topic: t['topic']?.toString() ?? '',
        minutes: _count(t['plannedMinutes']),
        tests: _count(t['plannedTests']),
        written: _count(t['plannedWritten']),
        checked: t['done'] == true,
        task: t,
        slot: slots.where((s) => s.id == ref).firstOrNull));
  }
  for (final slot in counselorSlots(plan)) {
    if (slot.onDay(date) == null) continue;
    final block = plan!['schedule'][int.parse(slot.id.split('-').last)] as List;
    rows.add(LiveRow(day, slot.id, slot.subject,
        slot: slot,
        start: slot.minute,
        minutes: slot.duration,
        topic: block.length > 4 ? block[4].toString() : '',
        tests: block.length > 5 ? _count(block[5]) : 0,
        written: block.length > 6 ? _count(block[6]) : 0));
  }
  for (final t in (plan?['tasks'] as List? ?? []).whereType<Map>()) {
    if (t['due'] != day) continue;
    rows.add(LiveRow(
        day, 'h-${plan?['id']}-${t['index']}', t['title'].toString(),
        checked: t['completed'] == true, minutes: _count(t['plannedMinutes'])));
  }
  final seen = <String>{};
  for (final r in reports) {
    final meta = r['live'] as Map?;
    final stamp =
        DateTime.tryParse(r['created_at']?.toString() ?? '')?.toLocal();
    final on =
        meta?['day'] ?? r['date'] ?? (stamp == null ? null : dayKey(stamp));
    if (on != day) continue;
    final id = r['event_id'];
    if (id is String && !seen.add(id)) continue;
    final subject = (r['subject'] ?? 'مطالعه').toString();
    final ref = meta?['ref']?.toString();
    // Never distribute one report across duplicate lessons, or across weeks.
    // An old free report is not evidence that a later task was done.
    final legacyLink = r['linkedTitle'] != null &&
        (r['linkedDate'] == null || r['linkedDate'] == day);
    var row = (ref != null && ref.isNotEmpty) || legacyLink
        ? matchLive(rows, (r['linkedTitle'] ?? subject).toString(), ref: ref)
        : null;
    if (row == null) {
      row = LiveRow(day, '', subject, topic: meta?['topic']?.toString() ?? '');
      rows.add(row);
    }
    row.studied += _count(r['minutes'] ?? r['duration_minutes']);
    row.solved += _count(r['tests'] ?? r['test_count']);
    row.answered += _count(meta?['answered'] ?? r['answered']);
    row.pending |= r['sync_state'] == 'pending';
  }
  rows.sort((a, b) => (a.start ?? 1440).compareTo(b.start ?? 1440));
  return rows;
}
