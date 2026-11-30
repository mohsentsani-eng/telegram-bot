typedef StudyCoaching = ({String title, String guidance, String topic});

StudyCoaching recommendStudy(
  Iterable<Map<String, dynamic>> activities,
  DateTime now,
) {
  final latestBySubject = <String, Map<String, dynamic>>{};
  final dates = <String, DateTime>{};
  for (final activity in activities) {
    final subject = activity['subject'] as String;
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
    );
  }
  if ((lastActivity['test_count'] as int) == 0) {
    return (
      title: 'یک سؤال از $subject حل کن',
      guidance:
          'اول خودت جواب بده. بعد جواب را بررسی کن و دلیل اشتباهت را بنویس.',
      topic: 'review',
    );
  }
  return (
    title: 'قدم بعدی $subject را انتخاب کن',
    guidance: 'یکی از سؤال‌های تمرینت را بدون نگاه به پاسخ دوباره حل کن.',
    topic: 'plan',
  );
}
