import '../theme/education_profile.dart';

/// Projection only. Keep the original list (and its legacy index) intact.
/// Never classify a custom lesson merely because it isn't in our catalogue.
class ActiveCurriculum {
  ActiveCurriculum(String grade, String track, {DateTime? now})
      : level = grades.indexOf(normalizedGrade(grade)) + 1,
        firstDay = (now ?? DateTime.now()).toIso8601String().substring(0, 10),
        field = _key(track),
        subjects = curriculumSubjects(grade, track).map(_key).toSet();
  factory ActiveCurriculum.fromProfile(Map? profile) => ActiveCurriculum(
      profile?['grade']?.toString() ?? '', profile?['track']?.toString() ?? '');
  final int level;
  final String firstDay, field;
  final Set<String> subjects;
  static String _key(String value) => value
      .replaceAll('ي', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll(RegExp(r'[\s‌ـ\u064B-\u065F\u200E\u200F]'), '');
  static const _middle = {
    'علوم',
    'علومعمومی',
    'علومتجربی',
    'مطالعاتاجتماعی',
    'اجتماعی',
    'مطالعات',
    'علومپایه',
    'پیامهایآسمان',
    'کاروفناوری',
    'هدیههایآسمان'
  };
  static const _special = {
    'زیستشناسی',
    'فیزیک',
    'شیمی',
    'حسابان',
    'هندسه',
    'زمینشناسی',
    'آمارواحتمال',
    'ریاضیاتگسسته',
    'جامعهشناسی',
    'ریاضیوآمار',
    'منطق',
    'فلسفه',
    'علوموفنونادبی',
    'روانشناسی',
    'اقتصاد',
    'جغرافیایایران'
  };
  late final String firstWeek = () {
    final date = DateTime.parse(firstDay);
    return DateTime(date.year, date.month, date.day - (date.weekday + 1) % 7)
        .toIso8601String()
        .substring(0, 10);
  }();
  bool allows(String title, {String? day}) {
    if (level == 0 || (day != null && day.compareTo(firstWeek) < 0))
      return true;
    final raw = title
        .trim()
        .replaceFirst(RegExp(r'^(?:درس|مرور|مطالعهٔ?)\s+'), '')
        .split(RegExp(r'[·:،|–—(\-/؛،]|\s+(?:فصل|درس|مبحث|پایه)\s+'))
        .first;
    final name = _key(raw).replaceFirst(
        RegExp(r'(?:[۰-۹0-9٠-٩]+|هفتم|هشتم|نهم|دهم|یازدهم|دوازدهم)$'), '');
    if (level >= 10 &&
        (_middle.contains(name) ||
            RegExp(r'^(?:مطالعاتاجتماعی|اجتماعی|علومعمومی)(?:هفتم|هشتم|نهم|دهم|یازدهم|دوازدهم|متوسطه|تست|صفحه|پایه|فصل|درس)')
                .hasMatch(name))) return false;
    final key = const {
          'زیست': 'زیستشناسی',
          'گسسته': 'ریاضیاتگسسته',
          'فنونادبی': 'علوموفنونادبی'
        }[name] ??
        name;
    if (!_special.contains(key)) return true;
    if (level < 10) return false;
    if (level == 10 &&
        const {
          'حسابان',
          'آمارواحتمال',
          'ریاضیاتگسسته',
          'زمینشناسی',
          'فلسفه',
          'روانشناسی'
        }.contains(key)) return false;
    if (!['تجربی', 'ریاضی', 'انسانی', 'معارف'].any(field.contains)) return true;
    return subjects.contains(key);
  }

  bool personal(Map t) =>
      allows(t['title'].toString(), day: t['date']?.toString());
  bool homework(Map t) =>
      allows(t['title'].toString(), day: t['due']?.toString());
}
