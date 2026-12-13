import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Times are local to the student's calendar. A weekday repeats while the
/// published plan is active. Undated legacy tasks never acquire a guessed time.
class StudySlot {
  const StudySlot(this.id, this.subject, this.minute, this.duration,
      {this.date, this.weekday});
  final String id, subject;
  final int minute, duration;
  final String? date;
  final int? weekday;

  Map<String, Object?> get alarm => {
        'id': id,
        'minute': minute,
        'duration': duration,
        'date': date,
        'weekday': weekday
      };

  DateTime? onDay(DateTime day) {
    final key = day.toIso8601String().substring(0, 10);
    if (date != key && weekday != day.weekday) return null;
    return DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60);
  }
}

int? clockMinute(Object? value) {
  if (value is int) return value >= 0 && value < 1440 ? value : null;
  final text = value.toString().trim().replaceAllMapped(
      RegExp('[۰-۹٠-٩]'), (m) => ((m[0]!.codeUnitAt(0) & 15)).toString());
  final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(text);
  if (match == null) return null;
  final h = int.parse(match[1]!), m = int.parse(match[2]!);
  return h < 24 && m < 60 ? h * 60 + m : null;
}

List<StudySlot> personalSlots(Iterable<Map<String, dynamic>> tasks) {
  final slots = <StudySlot>[];
  for (final (index,t) in tasks.indexed) {
    final minute = clockMinute(t['startMinute']);
    final day = t['date'];
    final duration = t['plannedMinutes'];
    if (t['done'] == true || minute == null || day is! String || !_validDay(day)
        || duration is! int || duration <= 0) continue;
    // Keep old records writable without assigning IDs in the user's storage.
    final id = t['id'] ?? 'legacy-$day-$minute-$index';
    slots.add(StudySlot('p-$id', t['title'].toString(), minute, duration, date:day));
  }
  return slots;
}

bool _validDay(String value) =>
    value.length == 10 && DateTime.tryParse(value)?.toIso8601String().substring(0,10) == value;

/// Date-only homework has one daily check-in, never a made-up study session.
List<String> reviewDates(Iterable rows, {bool advisor=false, DateTime? now}) {
  final today = (now ?? DateTime.now()).toIso8601String().substring(0,10);
  final dates = <String>{};
  for(final row in rows) {
    if(row is! Map || row[advisor?'completed':'done'] == true) continue;
    if(!advisor && clockMinute(row['startMinute']) != null &&
        row['plannedMinutes'] is int && row['plannedMinutes'] > 0) continue;
    final date = row[advisor?'due':'date'];
    if(date is String && date.compareTo(today)>=0 && _validDay(date)) dates.add(date);
  }
  return dates.toList()..sort();
}

List<StudySlot> counselorSlots(Map? plan) {
  const days = [
    'دوشنبه',
    'سهشنبه',
    'چهارشنبه',
    'پنجشنبه',
    'جمعه',
    'شنبه',
    'یکشنبه'
  ];
  final result = <StudySlot>[];
  for (final (i, row) in (plan?['schedule'] as List? ?? []).indexed) {
    if (row is! List || row.length < 4) continue;
    final day = days.indexOf(row[0]
        .toString()
        .replaceAll(RegExp(r'[\s‌]'), '')
        .replaceAll('ي', 'ی'));
    final start = clockMinute(row[1]), end = clockMinute(row[2]);
    if (day < 0 || start == null || end == null || end <= start) continue;
    result.add(StudySlot(
        'c-${plan?['id']}-$i', row[3].toString(), start, end - start,
        weekday: day + 1));
  }
  return result;
}

bool unusualStudyPace(int minutes, int tests) =>
    tests >= 10 && minutes >= 0 && tests > minutes * 3;

class PlanReminders {
  static final unavailable = ValueNotifier<bool>(false);
  static const channel = MethodChannel('apex360/focus');

  static Future<void> replace(
      String scope, String source, List<StudySlot> slots, {List<String> reviews = const []}) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await channel.invokeMethod('planReplace', {
        'scope': scope,
        'source': source,
        'slots': [
          for (final slot in slots) slot.alarm,
          for (final day in reviews)
            {'id': 'review-$day', 'review':true,'date':day,'minute':17*60,'duration':1},
        ]
      });
    } on PlatformException {
      // A device scheduling error must never interrupt a saved plan or logout.
      unavailable.value = true;
    } on MissingPluginException {
      unavailable.value = true;
    }
  }

  static Future<void> started(
      String scope, StudySlot slot, DateTime day, String focusScope,{bool completed=false}) async {
    final start = slot.onDay(day);
    if (start == null) return;
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await channel.invokeMethod('planStarted', {
        'scope': scope,
        'id': slot.id,
        'focusScope': focusScope,'completed':completed,
        'start': start.millisecondsSinceEpoch
      });
    } on PlatformException {
      unavailable.value = true;
    } on MissingPluginException {
      unavailable.value = true;
    }
  }
}
