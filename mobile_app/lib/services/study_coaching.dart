import '../theme/education_profile.dart';

typedef StudyCoaching = ({
  String title,
  String guidance,
  String topic,
  String? subject
});

StudyCoaching recommendStudy(
  Iterable<Map<String, dynamic>> activities,
  DateTime now,
) {
  final latestBySubject = <String, Map<String, dynamic>>{};
  final dates = <String, DateTime>{};
  for (final activity in activities) {
    final subject = activity['subject'];
    if (subject is! String || subject.trim().isEmpty) continue;
    final date = DateTime.tryParse(activity['created_at'] as String? ?? '');
    if (date == null || date.isAfter(now)) continue;
    if (dates[subject]?.isAfter(date) ?? false) continue;
    dates[subject] = date;
    latestBySubject[subject] = activity;
  }
  if (dates.isEmpty) {
    return (
      title: 'با یک قدم کوچک شروع کن',
      guidance: 'یک مبحث آشنا انتخاب کن. یک سؤال بنویس و از حافظه جواب بده.',
      topic: 'plan',
      subject: null,
    );
  }
  final subjects = dates.keys.toList()
    ..sort((a, b) => dates[a]!.compareTo(dates[b]!));
  final subject = subjects.first;
  final lastActivity = latestBySubject[subject]!;
  if (now.difference(dates[subject]!) >= const Duration(days: 2)) {
    return (
      title: 'وقت یک مرور کوتاه برای $subject',
      guidance: 'قبل از باز کردن جزوه، سه نکته را از حافظه یادداشت کن.',
      topic: 'review',
      subject: subject,
    );
  }
  if ((lastActivity['test_count'] as int? ?? 0) == 0) {
    return (
      title: 'یک سؤال از $subject حل کن',
      guidance:
          'اول خودت جواب بده. بعد جواب را بررسی کن و دلیل اشتباهت را بنویس.',
      topic: 'review',
      subject: subject,
    );
  }
  return (
    title: 'قدم بعدی $subject را انتخاب کن',
    guidance: 'یکی از سؤال‌های تمرینت را بدون نگاه به پاسخ دوباره حل کن.',
    topic: 'plan',
    subject: subject,
  );
}

typedef LearningPlan = ({String subject, bool gentle, bool equation});

LearningPlan recommendLearning({
  required DateTime now,
  required String grade,
  required String track,
  required Iterable<String> plannedSubjects,
  required Iterable<Map<String, dynamic>> history,
  required bool lowEnergy,
  required bool equationDue,
}) {
  final subjects =
      plannedSubjects.where((subject) => subject.trim().isNotEmpty);
  final math = isNinthGrade(grade);
  final advice = recommendStudy(history, now);
  final fallback = switch (track.trim()) {
    'تجربی' => 'زیست‌شناسی',
    'انسانی' => 'علوم و فنون ادبی',
    'ریاضی' => 'ریاضی',
    'معارف' => 'دینی',
    _ => math ? 'ریاضی' : 'یک درس آشنا',
  };
  final preferred = subjects.firstOrNull ?? advice.subject ?? fallback;
  final equation = math && (equationDue || preferred.contains('ریاضی'));
  return (
    subject: equation ? 'معادلهٔ پایه نهم' : preferred,
    gentle: lowEnergy,
    equation: equation,
  );
}
