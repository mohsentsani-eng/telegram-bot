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

List<StudySlot> personalSlots(Iterable<Map<String, dynamic>> tasks) => [
      for (final t in tasks)
        if (t['done'] != true &&
            t['id'] is String &&
            t['startMinute'] is int &&
            (t['startMinute'] as int) >= 0 &&
            (t['startMinute'] as int) < 1440 &&
            t['date'] is String &&
            RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(t['date']) &&
            DateTime.tryParse(t['date']) != null &&
            t['plannedMinutes'] is int &&
            t['plannedMinutes'] > 0)
          StudySlot('p-${t['id']}', t['title'].toString(), t['startMinute'],
              t['plannedMinutes'],
              date: t['date'])
    ];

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
      String scope, String source, List<StudySlot> slots) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await channel.invokeMethod('planReplace', {
        'scope': scope,
        'source': source,
        'slots': [for (final slot in slots) slot.alarm]
      });
    } on PlatformException {
      // A device scheduling error must never interrupt a saved plan or logout.
      unavailable.value = true;
    } on MissingPluginException {
      unavailable.value = true;
    }
  }

  static Future<void> started(
      String scope, StudySlot slot, DateTime day, String focusScope) async {
    final start = slot.onDay(day);
    if (start == null) return;
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await channel.invokeMethod('planStarted', {
        'scope': scope,
        'id': slot.id,
        'focusScope': focusScope,
        'start': start.millisecondsSinceEpoch
      });
    } on PlatformException {
      unavailable.value = true;
    } on MissingPluginException {
      unavailable.value = true;
    }
  }
}
