import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../theme/apex_components.dart';

enum EquationSkill {
  balance('حفظ تساوی در دو طرف معادله'),
  brackets('توزیع ضریب و حل معادله');

  const EquationSkill(this.label);
  final String label;
}

class EquationQuestion {
  const EquationQuestion(this.id, this.skill, this.prompt, this.answer,
      this.commonError, this.diagnosis, this.hints, this.check);

  final String id;
  final EquationSkill skill;
  final String prompt;
  final int answer;
  final int commonError;
  final String diagnosis;
  final List<String> hints;
  final String check;

  String feedback(int value) {
    if (value == answer) return 'درست است. $check';
    if (value == commonError) return diagnosis;
    return 'این مقدار دو طرف معادله را برابر نمی‌کند. آن را جای x بگذار و دوباره بررسی کن.';
  }
}

const equationQuestions = [
  EquationQuestion(
      'balance-1',
      EquationSkill.balance,
      '3x + 5 = 20',
      5,
      15,
      '۱۵ مقدار 3x است. برای پیدا کردن x هنوز باید هر دو طرف را بر ۳ تقسیم کنی.',
      [
        'از هر دو طرف ۵ کم کن.',
        'حالا 3x = 15 است. هر دو طرف را بر ۳ تقسیم کن.'
      ],
      'با جایگذاری، ۳ × ۵ + ۵ برابر ۲۰ می‌شود.'),
  EquationQuestion(
      'brackets-1',
      EquationSkill.brackets,
      '2(x − 4) = 12',
      10,
      8,
      'اگر ۸ به دست آوردی، بررسی کن که ضریب ۲ روی هر دو جملهٔ داخل پرانتز اثر بگذارد.',
      [
        'ضریب ۲ را در هر دو جمله ضرب کن، یا هر دو طرف را بر ۲ تقسیم کن.',
        'بعد از تقسیم، x − 4 = 6 است. به هر دو طرف ۴ اضافه کن.'
      ],
      'با جایگذاری، ۲ × (۱۰ − ۴) برابر ۱۲ می‌شود.'),
  EquationQuestion(
      'balance-2',
      EquationSkill.balance,
      '4x − 7 = 17',
      6,
      24,
      '۲۴ مقدار 4x است. برای جدا کردن x هر دو طرف را بر ۴ تقسیم کن.',
      ['به هر دو طرف ۷ اضافه کن.', 'از 4x = 24 به x برس.'],
      'با جایگذاری، ۴ × ۶ − ۷ برابر ۱۷ می‌شود.'),
  EquationQuestion(
      'brackets-2',
      EquationSkill.brackets,
      '3(x + 2) = 21',
      5,
      7,
      '۷ مقدار x + 2 است. برای به دست آوردن x از هر دو طرف ۲ کم کن.',
      ['هر دو طرف را بر ۳ تقسیم کن.', 'از x + 2 = 7 به x برس.'],
      'با جایگذاری، ۳ × (۵ + ۲) برابر ۲۱ می‌شود.'),
  EquationQuestion(
      'balance-3',
      EquationSkill.balance,
      '5x + 6 = 1',
      -1,
      1,
      'از هر دو طرف ۶ کم کن. نتیجهٔ ۱ منهای ۶ منفی است.',
      ['با کم کردن ۶ از هر دو طرف شروع کن.', 'حالا 5x = −5 است.'],
      'با جایگذاری، ۵ × (۱−) + ۶ برابر ۱ می‌شود.'),
  EquationQuestion(
      'brackets-3',
      EquationSkill.brackets,
      '4(x − 2) = 16',
      6,
      4,
      '۴ مقدار x − 2 است. هنوز باید به هر دو طرف ۲ اضافه کنی.',
      [
        'هر دو طرف را بر ۴ تقسیم کن.',
        'در x − 2 = 4، با افزودن ۲ به هر دو طرف، x را جدا کن.'
      ],
      'با جایگذاری، ۴ × (۶ − ۲) برابر ۱۶ می‌شود.'),
  EquationQuestion(
    'balance-4',
    EquationSkill.balance,
    '7x − 3 = 4x + 12',
    5,
    15,
    'با کم کردن 4x از هر دو طرف و افزودن ۳، به 3x = 15 می‌رسی. مقدار x یک‌سوم ۱۵ است.',
    ['از هر دو طرف 4x کم کن.', 'به هر دو طرف ۳ اضافه کن و سپس بر ۳ تقسیم کن.'],
    'برای x = 5 هر دو طرف ۳۲ می‌شوند.',
  ),
  EquationQuestion(
    'brackets-4',
    EquationSkill.brackets,
    '2(x + 4) = x + 13',
    5,
    9,
    'اگر ۹ به دست آوردی، بررسی کن که ضریب ۲ روی عدد ۴ هم اثر کند.',
    ['سمت چپ را به 2x + 8 تبدیل کن.', 'از هر دو طرف x و سپس ۸ کم کن.'],
    'برای x = 5 هر دو طرف ۱۸ می‌شوند.',
  ),
];

int? parseEquationAnswer(String input) {
  final value = int.tryParse(latinDigits(input).trim().replaceAll('−', '-'));
  return value != null && value.abs() <= 9999 ? value : null;
}

class EquationProgress {
  EquationProgress(this.data);

  final Map<String, dynamic> data;
  List<Map<String, dynamic>> get attempts =>
      (data['attempts'] as List? ?? []).cast<Map<String, dynamic>>();
  List<Map<String, dynamic>> get requests =>
      (data['requests'] as List? ?? []).cast<Map<String, dynamic>>();
  int get mistakes =>
      attempts.fold(0, (n, row) => n + (row['mistakes'] as int));
  int get hints => attempts.fold(0, (n, row) => n + (row['hints'] as int));

  Iterable<Map<String, dynamic>> history(EquationSkill skill) => attempts
      .where((row) => row['skill'] == skill.name && row['solved'] == true);

  int independentVariants(EquationSkill skill) => history(skill)
      .where((row) => row['mistakes'] == 0 && row['hints'] == 0)
      .map((row) => row['question'])
      .toSet()
      .length;

  DateTime? due(EquationSkill skill) {
    final rows = history(skill).toList();
    if (rows.isEmpty) return null;
    final last = rows.last;
    final days = last['mistakes'] != 0 || last['hints'] != 0
        ? 1
        : independentVariants(skill) >= 2
            ? 7
            : 3;
    return DateTime.parse(last['at'] as String).add(Duration(days: days));
  }

  List<EquationSkill> overdue(DateTime now) {
    final deadlines = [
      for (final skill in EquationSkill.values)
        if (due(skill) case final DateTime deadline when !deadline.isAfter(now))
          (skill: skill, deadline: deadline),
    ]..sort((a, b) {
        final date = a.deadline.compareTo(b.deadline);
        return date == 0 ? a.skill.index.compareTo(b.skill.index) : date;
      });
    return [for (final item in deadlines) item.skill];
  }

  EquationQuestion next(DateTime now, {EquationSkill? similarTo}) {
    if (attempts.isNotEmpty && attempts.last['solved'] == false) {
      return equationQuestions
          .firstWhere((q) => q.id == attempts.last['question']);
    }
    if (similarTo != null) return _variant(similarTo);
    final review = overdue(now);
    if (review.isNotEmpty) return _variant(review.first);
    for (final skill in EquationSkill.values) {
      if (history(skill).isEmpty) return _variant(skill);
    }
    if (attempts.isNotEmpty) {
      final lastSkill = attempts.last['skill'];
      return _variant(
          EquationSkill.values.firstWhere((skill) => skill.name != lastSkill));
    }
    return equationQuestions.first;
  }

  EquationQuestion _variant(EquationSkill skill) {
    final variants = equationQuestions.where((q) => q.skill == skill).toList();
    return variants[history(skill).length % variants.length];
  }
}

class EquationStore {
  EquationStore(String scope) : _key = 'apex360_equations_v1_$scope';

  static const _storage = FlutterSecureStorage();
  final String _key;

  Future<EquationProgress> load() async {
    final raw = await _storage.read(key: _key);
    return EquationProgress(
        raw == null ? {} : jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> save(EquationProgress progress) =>
      _storage.write(key: _key, value: jsonEncode(progress.data));
}
