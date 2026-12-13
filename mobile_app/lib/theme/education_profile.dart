import 'apex_components.dart';

bool isNinthGrade(String grade) {
  final value = latinDigits(grade).trim().replaceFirst(RegExp(r'^پایه\s*'), '');
  return value == 'نهم' || value == '9' || value == 'نهم متوسطه';
}

const grades = [
  'اول',
  'دوم',
  'سوم',
  'چهارم',
  'پنجم',
  'ششم',
  'هفتم',
  'هشتم',
  'نهم',
  'دهم',
  'یازدهم',
  'دوازدهم',
];
String normalizedGrade(String value) {
  if (isNinthGrade(value)) return 'نهم';
  final v =
      latinDigits(value).trim().replaceFirst(RegExp(r'^پایه\s*'), '').trim();
  final name = v.split(' ').first;
  if (grades.contains(name)) return name;
  final n = int.tryParse(name);
  return n != null && n >= 1 && n <= 12 ? grades[n - 1] : v;
}

List<String> curriculumSubjects(String studentGrade, String studentTrack) {
  final grade = grades.indexOf(normalizedGrade(studentGrade));
  if (grade < 0) return [];
  if (grade < 6)
    return [
      'فارسی',
      'ریاضی',
      'علوم',
      'قرآن',
      'هدیه‌های آسمان',
      'مطالعات اجتماعی',
    ];
  if (grade < 9)
    return [
      'فارسی',
      'ریاضی',
      'علوم',
      'عربی',
      'زبان انگلیسی',
      'قرآن',
      'پیام‌های آسمان',
      'مطالعات اجتماعی',
      'نگارش',
      'کار و فناوری',
    ];
  final track = studentTrack.replaceAll('ي', 'ی').replaceAll('ك', 'ک');
  return [
    if (grade == 9) 'جغرافیای ایران',
    'فارسی',
    'نگارش',
    'دینی',
    'عربی',
    'زبان انگلیسی',
    if (track.contains('ریاضی')) ...[
      if (grade == 9) 'ریاضی' else 'حسابان',
      'هندسه',
      'فیزیک',
      'شیمی',
      if (grade == 10) 'آمار و احتمال',
      if (grade == 11) 'ریاضیات گسسته',
    ] else if (track.contains('تجربی')) ...[
      'ریاضی',
      'زیست‌شناسی',
      'فیزیک',
      'شیمی',
      if (grade == 10) 'زمین‌شناسی',
    ] else if (track.contains('انسانی') || track.contains('معارف')) ...[
      'علوم و فنون ادبی',
      'ریاضی و آمار',
      'جامعه‌شناسی',
      'تاریخ',
      if (grade > 9) 'جغرافیا',
      if (grade == 9) ...['اقتصاد', 'منطق'] else 'فلسفه',
      if (grade == 10) 'روان‌شناسی',
    ] else if (track.contains('فنی') || track.contains('کاردانش'))
      'ریاضی',
  ];
}

// Never inherit a previous track when the center changes a student's grade.
(String, String) learningIdentity(String grade, String track, Map local) {
  final old = local['studentGrade']?.toString() ?? '';
  final current = grade.trim().isEmpty ? old : grade;
  return (
    normalizedGrade(current),
    track.trim().isNotEmpty
        ? track
        : normalizedGrade(old) == normalizedGrade(current)
            ? local['studentTrack']?.toString() ?? ''
            : ''
  );
}
