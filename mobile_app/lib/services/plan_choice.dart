import 'live_plan.dart';

typedef PlanChoice = ({LiveRow row, String reason, int minutes});

/// Only today's unfinished occurrences can own a suggested timer. Evidence
/// from other days can change the order, never create a task or move credit.
PlanChoice? chooseStudy(
  Iterable<LiveRow> rows,
  DateTime now, {
  bool gentle = false,
  Set<String> review = const {},
  Iterable<LiveRow> upcoming = const [],
  Iterable<LiveRow> recent = const [],
}) {
  final today = dayKey(now), minute = now.hour * 60 + now.minute;
  final exam = RegExp(r'(?:^|\s)(?:امتحان|آزمون)(?:\s|$)');
  final exams = <String>{
    for (final x in upcoming)
      if (!x.free &&
          !x.complete &&
          x.day.compareTo(today) > 0 &&
          x.day.compareTo(dayKey(shiftDay(now, 7))) <= 0 &&
          exam.hasMatch(x.title))
        subjectKey(x.subject.replaceFirst(RegExp(r'^(?:آزمون|امتحان)\s+'), ''))
  };
  final overdue = {
    for (final x in recent)
      if (!x.free &&
          !x.complete &&
          !x.checked &&
          x.day.compareTo(today) < 0 &&
          x.day.compareTo(dayKey(shiftDay(now, -7))) >= 0)
        subjectKey(x.subject)
  };
  PlanChoice? best;
  int highest = -1;
  for (final row in rows) {
    if (row.day != today ||
        row.free ||
        row.complete ||
        row.checked ||
        row.subject.trim().isEmpty) continue;
    final start = row.start;
    final current =
        start != null && start <= minute && minute < start + row.minutes;
    final late = start != null && !current && start <= minute;
    final soon = start != null && start > minute && start - minute <= 15;
    final key = subjectKey(row.subject);
    final remaining = row.minutes - row.studied;
    final short = remaining > 0 && remaining <= 15;
    final examToday = exam.hasMatch(row.title);
    final coach = row.advisor &&
        RegExp(r'^(?:توصیه|اولویت|ضروری|مهم)(?:\s|:|؛|،|$)')
            .hasMatch(row.description.trim());
    int score = current
        ? 1000
        : soon
            ? 700
            : late
                ? 350
                : start == null
                    ? 100
                    : 80;
    final why = <String>[
      if (current)
        'الان وقت این نوبت است'
      else if (soon)
        'تا شروع این نوبت حداکثر ۱۵ دقیقه مانده'
      else if (late)
        'زمان این نوبت گذشته و هنوز کامل نشده',
    ];
    if (examToday || exams.contains(key)) {
      score += 120;
      why.add(examToday
          ? 'در برنامهٔ امروز برای آزمون ثبت شده'
          : 'تا هفت روز آینده برای این درس آزمون ثبت شده');
    }
    if (coach) {
      score += 90;
      why.add('مشاورت این نوبت را اولویت داده');
    } else if (row.advisor) {
      score += 20;
      why.add('در برنامهٔ مشاورت است');
    }
    if (overdue.contains(key)) {
      score += 42;
      why.add('از این درس در هفت روز گذشته نوبت ناتمام داری');
    }
    if (review.contains(key)) {
      score += 60;
      why.add('از تمرین قبلی این درس سؤالِ مرور داری');
    }
    if (row.active) {
      score += 35;
      why.add('بخشی از این تکلیف را انجام داده‌ای');
    }
    if (row.task?['priority'] == 1) {
      score += 25;
      why.add('برای این درس اولویت زیاد گذاشتی');
    }
    if (gentle && short) {
      score += 38;
      why.add('نوبت کوتاه‌تری است');
    }
    if (why.isEmpty)
      why.add(start == null
          ? 'در برنامهٔ امروزت مانده'
          : 'در برنامهٔ امروزت پیش روست');
    if (score <= highest) continue;
    highest = score;
    final length = remaining > 0 ? remaining.clamp(1, 600) : 25;
    best = (
      row: row,
      reason:
          '${why.take(2).join(' و ')}.${gentle ? ' امروز کوتاه شروع کنیم.' : ''}',
      minutes: gentle ? length.clamp(1, 5) : length
    );
  }
  return best;
}
