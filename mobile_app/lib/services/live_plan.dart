import 'active_curriculum.dart';
import 'plan_reminders.dart';
import 'package:shamsi_date/shamsi_date.dart';

typedef PlanMap = Map<String, dynamic>;
String dayKey(DateTime date) => date.toIso8601String().substring(0, 10);
// Calendar keys never depend on the displayed numeral set or the UTC date.
String localDay(String raw) {
  final value = raw.trim().replaceAllMapped(
      RegExp('[۰-۹٠-٩]'), (m) => (m[0]!.codeUnitAt(0) & 15).toString());
  final match =
      RegExp(r'^(\d{4})[-/](\d{1,2})[-/](\d{1,2})$').firstMatch(value);
  if (match == null) return raw;
  final y = int.parse(match[1]!),
      m = int.parse(match[2]!),
      d = int.parse(match[3]!);
  if (y >= 1300 && y < 1600) {
    try {
      return dayKey(Jalali(y, m, d).toDateTime());
    } catch (_) {
      return raw;
    }
  }
  final date = DateTime(y, m, d);
  return date.month == m && date.day == d ? dayKey(date) : raw;
}

String? reportDay(PlanMap r) {
  final day = r['live']?['day'] ?? r['date'];
  if (day is String) return localDay(day);
  final t = DateTime.tryParse(r['created_at']?.toString() ?? '')?.toLocal();
  return t == null ? null : dayKey(t);
}

Iterable<PlanMap> uniqueReports(Iterable<PlanMap> records) sync* {
  final ids = <String>{}, timers = <String>{};
  for (final r in records) {
    final id = r['event_id'];
    if (id is String && id.isNotEmpty && !ids.add(id)) continue;
    final timer = r['timer_id'];
    if (timer is String && timer.isNotEmpty && !timers.add(timer)) continue;
    yield r;
  }
}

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
enum LessonState { done, partial, overdue, upcoming, free }

class LiveRow {
  LiveRow(this.day, this.ref, this.subject,
      {this.topic = '',
      this.description = '',
      this.position,
      this.start,
      this.minutes = 0,
      this.tests = 0,
      this.written = 0,
      this.checked = false,
      this.task,
      this.slot});
  final String day, ref, subject, topic, description;
  final int? position;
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
  bool get missingTime => !free && minutes > 0 && studied == 0 && checked;
  bool get complete =>
      !missingTime &&
      ((checked && minutes + tests + written == 0) ||
          (active &&
              minutes + tests + written > 0 &&
              studied >= minutes &&
              solved >= tests &&
              answered >= written));
  final Set<String> eventIds = {};
  bool archived = false, hasFeedback=false;
  LessonState stateAt(DateTime now) {
    if (free) return LessonState.free;
    if (complete) return LessonState.done;
    final today = dayKey(now);
    final passed = day.compareTo(today) < 0 ||
        (day == today &&
            start != null &&
            now.hour * 60 + now.minute >= start! + minutes);
    if (passed) return LessonState.overdue;
    return active || missingTime ? LessonState.partial : LessonState.upcoming;
  }

  LessonState get state => stateAt(DateTime.now());
  String get status => missingTime
      ? 'زمان ثبت نشده'
      : switch (state) {
          LessonState.done => 'انجام شد',
          LessonState.partial => missingTime ? 'زمان ثبت نشده' : 'در جریان',
          LessonState.overdue => 'عقب‌افتاده',
          LessonState.upcoming => 'در انتظار',
          LessonState.free => archived ? 'سابقه' : 'ثبت آزاد',
        };
  int get percent => complete ? 100 : (fraction * 100).floor().clamp(0, 99);
  String get summary => free
      ? status
      : '${percent}٪ · ${state == LessonState.overdue ? "عقب‌افتاده" : status}';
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

/// Match by stable occurrence. Reject moved, completed or out-of-date lessons.
LiveRow? alarmTarget(Iterable<LiveRow> rows, Map request, DateTime now) {
  final start = request['start'];
  if (start is! int) return null;
  final matches = rows.where((r) =>
      !r.free && !r.complete && r.day == dayKey(now) && r.ref == request['id'] &&
      r.slot?.onDay(now)?.millisecondsSinceEpoch == start &&
      now.millisecondsSinceEpoch < start + r.minutes * 60000);
  return matches.length == 1 ? matches.single : null;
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
    DateTime date, List<PlanMap> tasks, Map? plan, Iterable<PlanMap> reports,
    {ActiveCurriculum? curriculum}) {
  final day = dayKey(date);
  final slots = personalSlots(tasks);
  final rows = <LiveRow>[];
  for (final (index, t) in tasks.indexed) {
    if (t['date'] != day && localDay(t['date'].toString()) != day) continue;
    final minute = clockMinute(t['startMinute']);
    final ref = 'p-${t['id'] ?? 'legacy-$day-$minute-$index'}';
    rows.add(LiveRow(day, ref, t['title'].toString(),
        start: minute,
        topic: t['topic']?.toString() ?? '',
        description: t['description']?.toString() ?? '',
        position: t['weekRow'] is int ? t['weekRow'] : null,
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
        description: block.length > 7 ? block[7].toString() : '',
        position: block.length > 8 && block[8] is int ? block[8] : null,
        minutes: slot.duration,
        topic: block.length > 4 ? block[4].toString() : '',
        tests: block.length > 5 ? _count(block[5]) : 0,
        written: block.length > 6 ? _count(block[6]) : 0));
  }
  for (final t in (plan?['tasks'] as List? ?? []).whereType<Map>()) {
    if (localDay(t['due']?.toString() ?? '') != day) continue;
    rows.add(LiveRow(
        day, 'h-${plan?['id']}-${t['index']}', t['title'].toString(),
        checked: t['completed'] == true, minutes: _count(t['plannedMinutes'])));
  }
  // Project after resolving original indices. A filtered slot cannot steal
  // a report belonging to an earlier lesson in the same publication.
  if (curriculum != null)
    rows.removeWhere((r) => !curriculum.allows(r.subject, day: day));
  for (final r in uniqueReports(reports)) {
    final meta = r['live'] as Map?;
    if (reportDay(r) != day) continue;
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
      row.archived =
          curriculum != null && !curriculum.allows(subject, day: day);
      rows.add(row);
    }
    if (r['event_id'] case final String id) {
      if (id.isNotEmpty) row.eventIds.add(id);
    }
    row.studied += _count(r['minutes'] ?? r['duration_minutes']);
    row.solved += _count(r['tests'] ?? r['test_count']);
    row.answered += _count(meta?['answered'] ?? r['answered']);
    row.pending |= r['sync_state'] == 'pending';
  }
  rows.sort((a, b) {
    final time = (a.start ?? 1440).compareTo(b.start ?? 1440);
    return time != 0 ? time : (a.position ?? 100).compareTo(b.position ?? 100);
  });
  return rows;
}

// The newest version in force in the selected Saturday–Friday period.
// Older caches without publication metadata retain their recurring behavior.
Map? publishedForWeek(Map? plan, DateTime date) {
  final key = dayKey(weekStart(date));
  if (plan == null ||
      plan['from_week'] == null ||
      plan['from_week'].toString().compareTo(key) <= 0) return plan;
  return (plan['history'] as List? ?? const [])
      .whereType<Map>()
      .where((p) => p['from_week'].toString().compareTo(key) <= 0)
      .firstOrNull;
}

class PlanTotals {
  PlanTotals(Iterable<LiveRow> lessons) {
    for (final r in lessons) {
      if (r.free) {
        freeMinutes += r.studied;
      } else {
        plannedCount++;
        if (r.complete) completedCount++;
        if (r.advisor) {
          advisor += r.minutes;
        } else {
          personal += r.minutes;
        }
        credited += r.studied.clamp(0, r.minutes);
      }
      minutes += r.minutes;
      studied += r.studied;
      tests += r.tests;
      solved += r.solved;
      written += r.written;
      answered += r.answered;
    }
  }
  int personal = 0,
      advisor = 0,
      credited = 0,
      freeMinutes = 0,
      plannedCount = 0,
      completedCount = 0;
  int get extra => studied - credited - freeMinutes;
  String get breakdown => [
        'کل مطالعه $studied دقیقه',
        'در هدف $credited از $minutes',
        if (extra > 0) 'بیش از هدف $extra',
        if (freeMinutes > 0) 'خارج از برنامه $freeMinutes',
      ].join(' · ');
  int minutes = 0,
      studied = 0,
      tests = 0,
      solved = 0,
      written = 0,
      answered = 0;
  List<String> get labels => [
        '$studied از $minutes دقیقه',
        '$solved از $tests تست',
        '$answered از $written تشریحی'
      ];
}

/// Shared placement for the interactive sheet and its printable version.
/// A new counselor slot must never obscure a personal task at the same address.
class WeekMatrix {
  WeekMatrix(Map<DateTime, List<LiveRow>> days, {int minimum = 4})
      : dates = days.keys.toList() {
    count = minimum.clamp(4, 100);
    for (final entries in days.values) {
      final column = <int, LiveRow>{};
      for (final row in [
        ...entries.where((r) => r.advisor),
        ...entries.where((r) => !r.advisor)
      ]) {
        final pos = row.position;
        if (pos != null && pos >= 0 && pos < 100 && !column.containsKey(pos))
          column[pos] = row;
      }
      var index = 0;
      final placed = column.values.toSet();
      for (final r in entries) {
        if (placed.contains(r)) continue;
        while (column.containsKey(index)) {
          index++;
        }
        column[index++] = r;
      }
      for (final key in column.keys) {
        if (key >= count) count = key + 1;
      }
      columns.add(column);
    }
  }
  final List<DateTime> dates;
  late int count;
  final columns = <Map<int, LiveRow>>[];
  LiveRow? at(int d, int i) => columns[d][i];
}

typedef WeekChange = ({
  LiveRow? original,
  PlanMap values,
  Set<int> days,
  int position,
  bool moving
});

List<PlanMap> applyWeekChange(
    List<PlanMap> tasks, WeekMatrix grid, WeekChange edit, int nonce) {
  final updating = edit.original;
  final positions = <PlanMap, int>{
    for (final col in grid.columns)
      for (final e in col.entries)
        if (e.value.task != null) e.value.task!: e.key
  };
  final result = <PlanMap>[
    for (final task in tasks)
      if (positions.containsKey(task) && task['weekRow'] != positions[task])
        {...task, 'weekRow': positions[task]}
      else
        task
  ];
  final source = updating?.task;
  if (updating != null && (source == null || !tasks.contains(source)))
    throw StateError('این نوبت دیگر قابل ویرایش نیست.');
  if (edit.days.isEmpty) {
    if (source == null || edit.moving)
      throw StateError('تکلیف برای حذف انتخاب نشده است.');
    result.removeAt(tasks.indexOf(source));
    return result;
  }
  for (final d in edit.days) {
    final target = grid.at(d, edit.position);
    final day = dayKey(grid.dates[d]);
    final same = updating?.day == day;
    if (target != null && (source == null || !identical(source, target.task))) {
      throw StateError('خانهٔ انتخابی پر است. یک نوبت خالی انتخاب کن.');
    }
    final reuse = source != null && (same || edit.moving);
    if (reuse && !same && (updating!.active || updating.checked))
      throw StateError('این درس سابقه دارد. به‌جای انتقال از کپی استفاده کن.');
    final t = <String, dynamic>{
      if (reuse) ...source,
      ...edit.values,
      'date': day,
      'weekRow': edit.position,
      'id': reuse ? (source['id'] ?? updating!.ref.substring(2)) : '$nonce-$d',
      'done': reuse && source['done'] == true,
      'priority': reuse ? source['priority'] ?? 2 : 2
    };
    if (reuse) {
      result[tasks.indexOf(source)] = t;
    } else {
      result.add(t);
    }
  }
  return result;
}

class PlanGoal extends PlanTotals {
  PlanGoal(super.lessons);
  int get total => minutes;
}

/// Resolve the same curriculum and stable references for alarms as for the grid.
({List<StudySlot> slots, List<String> reviews}) reminderAgenda(
    ActiveCurriculum curriculum,
    {List<PlanMap>? personal,
    Map? advisor,
    Iterable<LiveRow> completed = const []}) {
  final done = completed.where((r) => r.complete).toList();
  if (personal != null) {
    final open = personal.where((t) =>
        curriculum.personal(t) && !done.any((r) => identical(r.task, t)));
    return (
      slots: personalSlots(personal)
          .where((s) =>
              s.date!.compareTo(curriculum.firstDay) >= 0 &&
              curriculum.allows(s.subject) &&
              !done.any((r) => r.ref == s.id))
          .toList(),
      reviews: reviewDates(open, now: DateTime.parse(curriculum.firstDay))
    );
  }
  final homework = <Map>[
    for (final t in (advisor?['tasks'] as List? ?? []).whereType<Map>())
      if (curriculum.allows(t['title'].toString()) &&
          !done.any((r) => r.ref == 'h-${advisor?['id']}-${t['index']}'))
        {...t, 'due': localDay(t['due'].toString())}
  ];
  return (
    slots: counselorSlots(advisor)
        .where((s) => curriculum.allows(s.subject))
        .toList(),
    reviews: reviewDates(homework,
        advisor: true, now: DateTime.parse(curriculum.firstDay))
  );
}

/// Resolve exactly one occurrence, or explicit free study. Never guess which
/// of two identically named lessons was meant, or move a stale timer link.
LiveRow? reportTarget(
    Iterable<LiveRow> rows, String day, String subject, String? ref) {
  if (ref == '') return null;
  final matches = rows
      .where((r) =>
          !r.free &&
          r.day == day &&
          subjectKey(r.reportSubject) == subjectKey(subject))
      .toList();
  final found = matchLive(matches, subject, ref: ref);
  if (ref != null && found == null)
    throw ArgumentError('تکلیف تغییر کرده است. دوباره انتخاب کن.');
  if (matches.length > 1 && found == null)
    throw ArgumentError('نوبت این درس را از برنامه انتخاب کن.');
  return found;
}
