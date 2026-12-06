import 'dart:convert';
import 'adventure_screen.dart';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../theme/apex_components.dart';
import '../theme/apex_motion.dart';
import '../theme/world_scene.dart';
import 'apex_dashboard.dart' show AvaCompanion;

typedef ReviewCard = ({
  String id,
  int grade,
  String? track,
  String question,
  List<String> options,
  int correct,
  String explanation
});

const reviewCards = <ReviewCard>[
  (
    id: '7-negatives',
    grade: 7,
    track: null,
    question: 'حاصل منفی سه به‌علاوهٔ هفت چند است؟',
    options: ['۱۰', '۴', '۴−'],
    correct: 1,
    explanation: 'از منفی ۳ هفت گام به راست برو. به ۴ می‌رسی.'
  ),
  (
    id: '7-fractions',
    grade: 7,
    track: null,
    question: 'حاصل یک‌دوم به‌علاوهٔ یک‌چهارم چیست؟',
    options: ['دو‌ششم', 'دو‌چهارم', 'سه‌چهارم'],
    correct: 2,
    explanation: 'یک‌دوم دوچهارم است. با افزودن یک‌چهارم، سه‌چهارم می‌شود.'
  ),
  (
    id: '8-prime',
    grade: 8,
    track: null,
    question: 'کدام عدد اول است؟',
    options: ['۲۱', '۲۷', '۲۹'],
    correct: 2,
    explanation:
        '۲۹ بر ۲، ۳ یا ۵ بخش‌پذیر نیست. برای آزمون اول‌بودن، بررسی اعداد اول تا ریشهٔ دوم کافی است.'
  ),
  (
    id: '8-pythagoras',
    grade: 8,
    track: null,
    question: 'دو ضلع قائم مثلث ۶ و ۸ هستند. وتر چند است؟',
    options: ['۱۰', '۱۴', '۱۰۰'],
    correct: 0,
    explanation: 'مربع وتر برابر ۳۶ + ۶۴ یعنی ۱۰۰ است. ریشهٔ مثبت آن ۱۰ است.'
  ),
  (
    id: '9-power',
    grade: 9,
    track: null,
    question: 'اگر پایهٔ a صفر نباشد، حاصل توان دوم a ضرب در توان سوم a چیست؟',
    options: ['a به توان ۶', 'a به توان ۵', 'a به توان ۱'],
    correct: 1,
    explanation: 'در ضرب توان‌ها با پایهٔ یکسان، توان‌ها جمع می‌شوند.'
  ),
  (
    id: '9-radical',
    grade: 9,
    track: null,
    question: 'ساده‌شدهٔ ریشهٔ دوم ۷۲ چیست؟',
    options: [
      '۶ برابر ریشهٔ دوم ۲',
      '۸ برابر ریشهٔ دوم ۲',
      '۳۶ برابر ریشهٔ دوم ۲'
    ],
    correct: 0,
    explanation: '۷۲ برابر ۳۶ ضرب در ۲ است. ریشهٔ دوم ۳۶ را از رادیکال خارج کن.'
  ),
  (
    id: '10-median',
    grade: 10,
    track: 'انسانی',
    question: 'میانهٔ داده‌های ۳، ۵، ۸، ۸ و ۱۱ چند است؟',
    options: ['۵', '۷', '۸'],
    correct: 2,
    explanation: 'در فهرست مرتب پنج‌عضوی، عضو سوم میانه است.'
  ),
  (
    id: '10-average',
    grade: 10,
    track: 'انسانی',
    question: 'میانگین ۸، ۱۰ و ۱۵ چند است؟',
    options: ['۱۱', '۱۰', '۱۲'],
    correct: 0,
    explanation: 'مجموع ۳۳ را بر تعداد داده‌ها، یعنی ۳، تقسیم کن.'
  ),
  (
    id: '10-set',
    grade: 10,
    track: 'ریاضی و تجربی',
    question: 'اشتراک مجموعهٔ {۱، ۲، ۳} با {۲، ۳، ۴} چیست؟',
    options: ['{۱، ۴}', '{۲، ۳}', '{۱، ۲، ۳، ۴}'],
    correct: 1,
    explanation: 'در اشتراک فقط اعضایی می‌مانند که در هر دو مجموعه باشند.'
  ),
  (
    id: '10-pattern',
    grade: 10,
    track: 'ریاضی و تجربی',
    question: 'در دنبالهٔ حسابی ۴، ۷، ۱۰، جملهٔ پنجم چیست؟',
    options: ['۱۳', '۱۸', '۱۶'],
    correct: 2,
    explanation: 'اختلاف ثابت ۳ است. از ۴ چهار بار ۳ اضافه کن.'
  ),
  (id: '7-fa', grade: 7, track: null, question: 'نهاد جملهٔ «باران بارید» چیست؟', options: ['باران', 'بارید'], correct: 0, explanation: 'دربارهٔ باران خبری داده شده است.'),
  (id: '8-fa', grade: 8, track: null, question: 'در «کتابِ من» کدام واژه ضمیر است؟', options: ['من', 'کتاب'], correct: 0, explanation: 'من ضمیر شخصی اول شخص است.'),
  (id: '9-fa', grade: 9, track: null, question: 'در «نسیم خندید» کدام آرایه دیده می‌شود؟', options: ['تشخیص', 'تضاد'], correct: 0, explanation: 'خندیدن رفتار انسانی است که به نسیم نسبت داده شده است.'),
  (id: '10-fa', grade: 10, track: null, question: 'در «چهره‌اش چون ماه بود» ادات تشبیه چیست؟', options: ['چون', 'ماه'], correct: 0, explanation: 'چون چهره را به ماه مانند می‌کند.'),
];

const _topics = <String, (String, String, String)>{
  '7-negatives': ('اعداد صحیح', 'جمع عددهای علامت‌دار', 'پایه'),
  '7-fractions': ('عددهای گویا', 'جمع کسرها', 'کاربردی'),
  '8-prime': ('عددهای اول', 'تشخیص عدد اول', 'پایه'),
  '8-pythagoras': ('مثلث', 'قضیهٔ فیثاغورس', 'کاربردی'),
  '9-power': ('توان و ریشه', 'ضرب توان‌ها', 'پایه'),
  '9-radical': ('توان و ریشه', 'ریشهٔ دوم', 'کاربردی'),
  '10-median': ('آمار', 'میانه', 'پایه'),
  '10-average': ('آمار', 'میانگین', 'کاربردی'),
  '10-set': ('مجموعه‌ها', 'اشتراک مجموعه‌ها', 'پایه'),
  '10-pattern': ('الگو و دنباله', 'الگو', 'کاربردی'),
  '7-fa': ('زبان و ادبیات', 'دستور', 'پایه'),
  '8-fa': ('زبان و ادبیات', 'دستور', 'پایه'),
  '9-fa': ('زبان و ادبیات', 'آرایه‌های ادبی', 'پایه'),
  '10-fa': ('زبان و ادبیات', 'آرایه‌های ادبی', 'پایه'),
};

class LearningLab extends StatefulWidget {
  const LearningLab(
      {super.key, this.scope, this.studentId, this.initialGrade = '', this.initialTrack = ''});
  final String? scope;
  final int? studentId;
  final String initialGrade, initialTrack;

  @override
  State<LearningLab> createState() => _LearningLabState();
}

class _LearningLabState extends State<LearningLab> {
  static const _storage = FlutterSecureStorage();
  final _due = <String, DateTime>{};
  String _subject = 'ریاضی';
  String? _chapter, _topic, _level;
  List<ReviewCard> get _eligible => reviewCards.where((c) => c.grade == _grade &&
      (c.track == null || c.track == _track) &&
      (_subject == 'فارسی') == c.id.endsWith('-fa')).toList();

  void _resetFilters() {
    _chapter = null;
    _topic = null;
    _level = null;
    _reset();
  }

  String _track = 'انسانی';
  int _grade = 7, _index = 0, _correct = 0;
  bool _loading = false;
  bool _storageFailed = false;
  bool _chooseSampleGrade = false;
  bool _quiz = false, _revealed = false, _finished = false, _writing = false;
  List<ReviewCard> _deck = [];
  final _missed = <ReviewCard>[];
  bool _retryRound = false;
  int? _answer;

  String get _key => 'apex_review_v1_${widget.scope}';

  void _applyProfile() {
    final grade = latinDigits(widget.initialGrade)
        .replaceFirst(RegExp(r'^پایه\s*'), '')
        .trim();
    _chooseSampleGrade = grade.isNotEmpty &&
        !{'7','هفتم','8','هشتم','9','نهم','نهم متوسطه','10','دهم'}.contains(grade);
    _grade = switch (grade) {
      '8' || 'هشتم' => 8,
      '9' || 'نهم' || 'نهم متوسطه' => 9,
      '10' || 'دهم' => 10,
      _ => 7,
    };
    _track = widget.initialTrack.contains('تجربی') ||
            widget.initialTrack.contains('ریاضی')
        ? 'ریاضی و تجربی'
        : 'انسانی';
  }

  @override
  void initState() {
    super.initState();
    _applyProfile();
    _reset();
    if (widget.scope != null) _load();
  }

  @override
  void didUpdateWidget(LearningLab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scope != widget.scope) {
      _due.clear();
      _loading = false;
      _storageFailed = false;
      _applyProfile();
      _resetFilters();
      if (widget.scope != null) _load();
    } else if (oldWidget.initialGrade.isEmpty &&
        widget.initialGrade.isNotEmpty &&
        _index == 0 &&
        _answer == null &&
        !_revealed &&
        !_writing) {
      _applyProfile();
      _resetFilters();
    }
  }

  Future<void> _load() async {
    _loading = true;
    final scope = widget.scope;
    final key = _key;
    final deadlines = <String, DateTime>{};
    try {
      final raw = await _storage.read(key: key);
      if (raw != null) {
        final saved = jsonDecode(raw) as Map<String, dynamic>;
        for (final card in reviewCards) {
          final due = DateTime.tryParse(saved[card.id]?.toString() ?? '');
          if (due != null) deadlines[card.id] = due;
        }
      }
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('خواندن زمان مرور ممکن نشد.')),
        );
      if (mounted && widget.scope == scope)
        setState(() {
          _loading = false;
          _storageFailed = true;
        });
      return;
    }
    if (mounted && widget.scope == scope)
      setState(() {
        _loading = false;
        for (final deadline in deadlines.entries) {
          _due.putIfAbsent(deadline.key, () => deadline.value);
        }
        if (_index == 0 && _answer == null && !_revealed && !_writing) _reset();
      });
  }

  void _reset() {
    _deck = _eligible.where((c) {
      final (chapter, topic, level) = _topics[c.id]!;
      return (_chapter == null || chapter == _chapter) && (_topic == null || topic == _topic) &&
          (_level == null || level == _level);
    }).toList();
    _deck.sort((a, b) => (_due[a.id]?.millisecondsSinceEpoch ?? 0)
        .compareTo(_due[b.id]?.millisecondsSinceEpoch ?? 0));
    _startRound(retry: false);
  }

  void _startRound({required bool retry}) {
    if (retry) _deck = List.of(_missed);
    _missed.clear();
    _retryRound = retry;
    _index = 0;
    _correct = 0;
    _answer = null;
    _revealed = false;
    _finished = false;
  }

  Future<void> _record(bool known) async {
    if (_writing || _loading) return;
    final card = _deck[_index];
    final scope = widget.scope;
    final due = DateTime.now().add(Duration(days: known ? 4 : 1));
    setState(() => _writing = true);
    try {
      if (scope != null && !_storageFailed) {
        await _storage.write(
          key: _key,
          value: jsonEncode({
            for (final entry in _due.entries)
              entry.key: entry.value.toIso8601String(),
            card.id: due.toIso8601String(),
          }),
        );
      }
      if (!mounted || widget.scope != scope) return;
      setState(() {
        _due[card.id] = due;
        if (_quiz && !known) _missed.add(card);
        if (_index == _deck.length - 1) {
          _finished = true;
        } else {
          _index++;
          _answer = null;
          _revealed = false;
        }
      });
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('ذخیرهٔ مرور ممکن نشد. دوباره تلاش کن.')),
        );
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  Widget _filter(String label, Set<String> choices, String? selected, void Function(String?) update) =>
      DropdownButtonFormField<String>(key: ValueKey((label, selected, choices.join('|'))),
        initialValue: selected ?? '', decoration: InputDecoration(labelText: label),
        items: [
          if (label != 'درس') const DropdownMenuItem(value: '', child: Text('همه')),
          for (final choice in choices) DropdownMenuItem(value: choice, child: Text(choice)),
        ], onChanged: _writing ? null : (value) => setState(() {
          update(value == '' ? null : value);
          _reset();
        }));

  @override
  Widget build(BuildContext context) {
    final card = _deck[_index];
    return Scaffold(
      appBar: AppBar(title: const Text('آزمایشگاه یادگیری')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          WorldScene(
            world: World.learning,
            interactiveLight: false,
            title: _quiz ? 'تالار آزمون' : 'کتابخانهٔ مرور',
            detail: '$_subject · پایهٔ ${fa(_grade)}',
            event: (_grade, _track, _quiz, _finished, _answer, _revealed),
            companion: AvaCompanion(
              celebrating: _finished || _answer == card.correct,
              focused: _quiz && _answer == null,
              mood: _answer != null && _answer != card.correct ? 2 : null,
            ),
          ),
          if (_chooseSampleGrade) const Text('برای پایهٔ شما هنوز تمرینی آماده نشده است. می‌توانی یکی از پایه‌های نمونه را انتخاب کنی.'),
          ExpansionTile(
            title: const Text('پایه و رشته'),
            subtitle: Text('$_subject · پایهٔ ${fa(_grade)}'),
            shape: const Border(),
            collapsedShape: const Border(),
            tilePadding: const EdgeInsets.symmetric(horizontal: 6),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                children: [
                  for (final (grade, label) in const [
                    (7, 'هفتم'),
                    (8, 'هشتم'),
                    (9, 'نهم'),
                    (10, 'دهم')
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _grade == grade,
                      onSelected: _writing
                          ? null
                          : (_) => setState(() {
                                _grade = grade;
                                _chooseSampleGrade = false;
                                _resetFilters();
                              }),
                    ),
                ],
              ),
              if (_grade == 10)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final track in const ['انسانی', 'ریاضی و تجربی'])
                      ChoiceChip(
                        label: Text(track),
                        selected: _track == track,
                        onSelected: _writing
                            ? null
                            : (_) => setState(() {
                                  _track = track;
                                  _resetFilters();
                                }),
                      ),
                  ],
                ),
            ],
          ),
          ExpansionTile(title: const Text('انتخاب تمرین'), subtitle: Text('$_subject · ${_topic ?? 'همهٔ مباحث'}'),
            children: [
              _filter('درس', {'ریاضی', 'فارسی'}, _subject, (v) {
                _subject = v!; _chapter = null; _topic = null; _level = null;
              }),
              _filter('فصل', {for (final c in _eligible) _topics[c.id]!.$1}, _chapter,
                (v) { _chapter = v; _topic = null; _level = null; }),
              _filter('مبحث', {for (final c in _eligible)
                if (_chapter == null || _topics[c.id]!.$1 == _chapter) _topics[c.id]!.$2}, _topic,
                (v) { _topic = v; _level = null; }),
              _filter('سطح دشواری', {for (final c in _eligible)
                if ((_chapter == null || _topics[c.id]!.$1 == _chapter) && (_topic == null || _topics[c.id]!.$2 == _topic))
                  _topics[c.id]!.$3}, _level, (v) => _level = v),
            ]),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('فلش‌کارت')),
              ButtonSegment(value: true, label: Text('آزمون کوتاه')),
            ],
            selected: {_quiz},
            onSelectionChanged: _writing
                ? null
                : (values) => setState(() {
                      _quiz = values.single;
                      _reset();
                    }),
          ),
          const SizedBox(height: 12),
          if (_finished) ...[
            Card(
              color: Theme.of(context).colorScheme.secondaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        _quiz
                            ? '${fa(_correct)} پاسخ درست از ${fa(_deck.length)}'
                            : 'مرور کامل شد',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 6),
                    Text(_storageFailed
                        ? 'ذخیرهٔ زمان مرور در دسترس نبود.'
                        : _quiz && _missed.isNotEmpty
                            ? 'یک بار دیگر سؤال‌هایی را تمرین کن که به مرور نیاز دارند.'
                            : 'زمان مرور هر کارت بر اساس پاسخ تو تنظیم شد.'),
                    if (_quiz && _missed.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _writing
                            ? null
                            : () => setState(() => _startRound(retry: true)),
                        icon: const Icon(Icons.replay_rounded),
                        label: Text('تمرین دوبارهٔ ${fa(_missed.length)} سؤال'),
                      ),
                      for (final card in _missed)
                        ExpansionTile(
                          title: Text(card.question),
                          children: [
                            ListTile(
                              title: Text(card.options[card.correct]),
                              subtitle: Text(card.explanation),
                            ),
                          ],
                        ),
                    ],
                    TextButton(
                      onPressed: _writing ? null : () => setState(_reset),
                      child: const Text('شروع دوباره'),
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            MotionBeat(
              event: (card.id, _quiz),
              builder: motionArrival,
              child: DecoratedBox(
                decoration: apexSurface(context, World.learning, lifted: true),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          '${_retryRound ? 'مرور دوباره · ' : ''}${fa(_index + 1)} از ${fa(_deck.length)}',
                          style: Theme.of(context).textTheme.labelMedium),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: (_index + 1) / _deck.length,
                        borderRadius: BorderRadius.circular(9),
                        minHeight: 4,
                      ),
                      const SizedBox(height: 13),
                      Text(card.question,
                          style: Theme.of(context).textTheme.titleLarge),
                    ],
                  ),
                ),
              ),
            ),
            if (_quiz)
              for (final (index, option) in card.options.indexed)
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Card(
                    margin: EdgeInsets.zero,
                    color: _answer == null
                        ? null
                        : index == card.correct
                            ? Theme.of(context).colorScheme.secondaryContainer
                            : _answer == index
                                ? Theme.of(context)
                                    .colorScheme
                                    .tertiaryContainer
                                : null,
                    child: ListTile(
                      minTileHeight: 52,
                      selected: _answer == index,
                      title: Text(option),
                      leading: _answer == null
                          ? const Icon(Icons.radio_button_unchecked_rounded)
                          : index == card.correct
                              ? const Icon(Icons.check_circle_outline_rounded,
                                  semanticLabel: 'پاسخ درست')
                              : _answer == index
                                  ? const Icon(Icons.info_outline_rounded,
                                      semanticLabel: 'پاسخ انتخاب‌شده')
                                  : const Icon(
                                      Icons.radio_button_unchecked_rounded),
                      onTap: _answer != null
                          ? null
                          : () => setState(() {
                                _answer = index;
                                if (index == card.correct) _correct++;
                              }),
                    ),
                  ),
                )
            else if (!_revealed)
              FilledButton(
                  onPressed: () => setState(() => _revealed = true),
                  child: const Text('نمایش پاسخ')),
            if (_answer != null || _revealed) ...[
              MotionBeat(
                event: (card.id, _answer, _revealed),
                builder: motionArrival,
                child: Card(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  child: ListTile(
                    leading: const WorldMark(World.learning, size: 35),
                    title: Text(_answer == null
                        ? card.options[card.correct]
                        : _answer == card.correct
                            ? 'درست پیش رفتی'
                            : 'این گام را یک بار مرور کن'),
                    subtitle: Text(card.explanation),
                  ),
                ),
              ),
              if (_quiz)
                FilledButton(
                    onPressed: _writing || _loading
                        ? null
                        : () => _record(_answer == card.correct),
                    child: const Text('ادامه'))
              else
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                        onPressed:
                            _writing || _loading ? null : () => _record(true),
                        child: const Text('یادم بود')),
                    OutlinedButton(
                        onPressed:
                            _writing || _loading ? null : () => _record(false),
                        child: const Text('نیاز به مرور')),
                  ],
                ),
            ],
          ],
          if (_subject == 'ریاضی')
            AdventureEntry(scope: widget.scope ?? 'conference_equations', studentId: widget.studentId),
        ],
      ),
    );
  }
}
