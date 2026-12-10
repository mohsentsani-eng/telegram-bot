import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/equation_lesson.dart';
import '../services/mobile_auth_service.dart';
import '../theme/apex_components.dart';
import 'apex_dashboard.dart';
import '../theme/world_scene.dart';

class EquationScreen extends StatefulWidget {
  const EquationScreen({
    super.key,
    required this.scope,
    this.studentId,
    this.minutes = 5,
    this.gentle = false,
    this.avatar = 0,
    this.startingSkill,
  });

  final String scope;
  final int? studentId;
  final int minutes;
  final bool gentle;
  final int avatar;
  final EquationSkill? startingSkill;

  @override
  State<EquationScreen> createState() => _EquationScreenState();
}

class _EquationScreenState extends State<EquationScreen> {
  late final _store = EquationStore(widget.scope);
  final _answer = TextEditingController();
  EquationProgress? _progress;
  EquationQuestion? _question;
  String? _feedback;
  bool _busy = false;
  int _completed = 0;
  bool _summary = false;
  bool _solved = false;
  int _avaMood = 3;
  late int _avatar = widget.avatar;

  int get _goal => widget.gentle
      ? 1
      : switch (widget.minutes) {
          5 => 2,
          15 => 4,
          _ => 6,
        };

  Map<String, dynamic> get _current {
    final rows = _progress!.attempts;
    if (rows.isNotEmpty &&
        rows.last['question'] == _question!.id &&
        rows.last['solved'] == false) {
      return Map<String, dynamic>.of(rows.last);
    }
    return {
      'question': _question!.id,
      'skill': _question!.skill.name,
      'mistakes': 0,
      'hints': 0,
      'solved': false,
    };
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final progress = await _store.load();
      if (!mounted) return;
      final question =
          progress.next(DateTime.now(), similarTo: widget.startingSkill);
      final last = progress.attempts.lastOrNull;
      final wrong = last != null && last['solved'] == false
          ? (last['last_wrong'] as int?)
          : null;
      setState(() {
        _progress = progress;
        _question = question;
        _feedback = wrong == null ? null : question.feedback(wrong);
      });
    } catch (_) {
      if (mounted) setState(() => _feedback = 'خواندن پیشرفت ممکن نشد.');
    }
  }

  Future<void> _saveAttempt(Map<String, dynamic> row, String message) async {
    final rows = _progress!.attempts.toList();
    if (rows.isNotEmpty && rows.last['solved'] == false) rows.removeLast();
    rows.add(row);
    await _save(EquationProgress({..._progress!.data, 'attempts': rows}), () {
      _feedback = message;
      _avaMood = row['solved'] == true
          ? 5
          : row['last_wrong'] != null
              ? 2
              : 4;
      if (row['solved'] == true) {
        _completed++;
        _solved = true;
        _answer.clear();
      }
    });
  }

  Future<void> _save(EquationProgress next, VoidCallback update) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _store.save(next);
      if (mounted) {
        setState(() {
          _progress = next;
          update();
        });
      }
    } catch (_) {
      if (mounted)
        setState(() => _feedback = 'ذخیره ممکن نشد. دوباره تلاش کن.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _submit() {
    final value = parseEquationAnswer(_answer.text);
    if (value == null) {
      setState(() => _feedback = 'مقدار x را به شکل یک عدد صحیح وارد کن.');
      return;
    }
    final row = _current;
    final correct = value == _question!.answer;
    if (!correct) {
      row['mistakes'] = (row['mistakes'] as int) + 1;
      row['last_wrong'] = value;
      row['errors'] = [
        ...(row['errors'] as List? ?? []),
        {'answer': value, 'diagnosed': value == _question!.commonError},
      ];
    }
    row['solved'] = correct;
    row['at'] = DateTime.now().toUtc().toIso8601String();
    _saveAttempt(row, _question!.feedback(value));
  }

  Future<void> _capture() async {
    final row = _current;
    final rng = Random.secure();
    final request = <String, dynamic>{
      'event_id': List.generate(
          16, (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0')).join(),
      'question_id': _question!.id,
      'answer': parseEquationAnswer(_answer.text) ?? row['last_wrong'],
      'hint_count': row['hints'],
      'mistake_count': row['mistakes'],
    };
    await _save(
        EquationProgress({
          ..._progress!.data,
          'requests': [..._progress!.requests, request],
        }),
        () => _feedback = widget.studentId == null
            ? 'محل توقف در داشبورد شخصی روی گوشی ذخیره شد.'
            : 'محل توقف ذخیره شد. هر زمان متصل شدی، می‌توانی آن را برای مشاور بفرستی.');
  }

  bool _sending = false;

  Future<void> _send(Map<String, dynamic> request) async {
    final studentId = widget.studentId;
    if (studentId == null || _sending || _busy) return;
    setState(() => _sending = true);
    try {
      final auth = MobileAuthService();
      final counselor = await auth.fetchCounselor(studentId);
      final assignment = counselor['assignment'] as Map<String, dynamic>?;
      if (!mounted) return;
      if (assignment == null) {
        setState(() => _feedback = 'هنوز مشاوری برای حساب تو تعیین نشده است.');
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('ارسال محل توقف'),
          content: Text(
              'معادله، پاسخ واردشده و تعداد خطاها و سرنخ‌ها برای ${assignment['name']} ارسال شود؟'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('انصراف')),
            FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('ارسال')),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      await auth.sendEquationHelp(studentId, assignment['id'] as int, request);
      if (!mounted) return;
      await _save(
          EquationProgress({
            ..._progress!.data,
            'requests': _progress!.requests
                .where((row) => row['event_id'] != request['event_id'])
                .toList(),
          }),
          () => _feedback = 'محل توقف برای مشاور ارسال شد.');
    } catch (_) {
      if (mounted)
        setState(
            () => _feedback = 'ارسال انجام نشد. جزئیات روی گوشی محفوظ است.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    final question = _question;
    if (progress == null || question == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('معادلهٔ پایه نهم')),
        body: Center(
            child: _feedback == null
                ? const CircularProgressIndicator()
                : TextButton(
                    onPressed: _load, child: Text('$_feedback تلاش دوباره'))),
      );
    }
    final row = _current;
    final hints = row['hints'] as int;
    final solved = _solved;
    const avatars = [
      (Icons.auto_awesome, 'ستاره'),
      (Icons.rocket_launch, 'موشک'),
      (Icons.eco, 'جوانه')
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('معادلهٔ پایه نهم'),
        actions: [
          PopupMenuButton<int>(
            tooltip: 'انتخاب آواتار',
            icon: Icon(avatars[_avatar].$1),
            onSelected: (value) async {
              final prefs = await SharedPreferences.getInstance();
              if (await prefs.setInt(
                      'apex360_avatar_v1_${widget.scope}', value) &&
                  mounted) {
                setState(() => _avatar = value);
              }
            },
            itemBuilder: (_) => [
              for (final (index, (_, label)) in avatars.indexed)
                PopupMenuItem(value: index, child: Text(label)),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          WorldScene(
            world: _summary ? World.reward : World.learning,
            title: _summary ? 'پایان نوبت تمرین' : question.skill.label,
            detail: _summary
                ? 'پاسخ‌های مستقل و پیشرفت خودت را مرور کن.'
                : widget.gentle
                    ? 'همین یک سؤال کافی است. هر وقت خواستی توقف کن.'
                    : 'تمرین ${fa(solved ? _completed : _completed + 1)} از ${fa(_goal)}',
            event: (question.skill, solved, _summary),
            companion: AvaCompanion(
                size: 76, mood: _avaMood, celebrating: solved || _summary),
          ),
          if (!_summary) ...[
            Card(
                child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(question.prompt,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall),
            )),
            if (!solved) ...[
              TextField(
                controller: _answer,
                enabled: !_busy && !_sending,
                textDirection: TextDirection.ltr,
                keyboardType:
                    const TextInputType.numberWithOptions(signed: true),
                decoration: const InputDecoration(labelText: 'مقدار x'),
                onSubmitted: (_) {
                  if (!_busy && !_sending) _submit();
                },
              ),
              FilledButton(
                  onPressed: _busy || _sending ? null : _submit,
                  child: const Text('بررسی پاسخ')),
              OutlinedButton(
                onPressed: _busy || _sending || hints == question.hints.length
                    ? null
                    : () => _saveAttempt(
                        row..['hints'] = hints + 1, 'سرنخ بعدی باز شد.'),
                child: const Text('یک سرنخ بده'),
              ),
              for (final hint in question.hints.take(hints)) Text(hint),
              TextButton(
                  onPressed: _busy || _sending ? null : _capture,
                  child: const Text('اینجاش گیر کردم')),
            ],
          ],
          if (_feedback != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Semantics(liveRegion: true, child: Text(_feedback!)),
            ),
          if (!_summary && solved)
            FilledButton(
              onPressed: _sending
                  ? null
                  : () => setState(() {
                        _feedback = null;
                        _solved = false;
                        _avaMood = 3;
                        if (_completed >= _goal) {
                          _summary = true;
                        } else {
                          _question = progress.next(DateTime.now(),
                              similarTo:
                                  _completed == 1 ? question.skill : null);
                        }
                      }),
              child: Text(_completed >= _goal
                  ? 'دیدن نتیجه'
                  : _completed == 1
                      ? 'سؤال مشابه'
                      : 'تمرین بعدی'),
            ),
          EquationSkillMap(progress: progress),
          if (progress.requests.isNotEmpty)
            const ApexSection('محل‌های توقف ذخیره‌شده'),
          for (final request in progress.requests)
            ListTile(
              title: Text(
                  equationQuestions
                      .firstWhere((q) => q.id == request['question_id'])
                      .prompt,
                  textDirection: TextDirection.ltr),
              subtitle: Text(
                  'پاسخ: ${fa(request['answer'] ?? '—')} · سرنخ: ${fa(request['hint_count'])}'),
              trailing: widget.studentId == null
                  ? null
                  : TextButton(
                      onPressed:
                          _busy || _sending ? null : () => _send(request),
                      child: const Text('ارسال به مشاور'),
                    ),
            ),
          if (_summary)
            FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('پایان مطالعه')),
        ],
      ),
    );
  }
}

class EquationSkillMap extends StatelessWidget {
  const EquationSkillMap({super.key, required this.progress});

  final EquationProgress progress;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ApexSection('شواهد تمرین معادله'),
        Text(
            'خطاها: ${fa(progress.mistakes)} · سرنخ‌ها: ${fa(progress.hints)}'),
        for (final skill in EquationSkill.values)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(skill.label),
            subtitle: Text(switch (progress.independentVariants(skill)) {
              0 => progress.history(skill).isEmpty
                  ? 'هنوز ارزیابی نشده'
                  : 'نیاز به تمرین',
              1 => 'یک حل مستقل',
              _ => 'دو یا چند حل مستقل',
            }),
            trailing: progress.due(skill) != null
                ? Text(!progress.due(skill)!.isAfter(now)
                    ? 'زمان مرور'
                    : 'مرور تا ${fa((progress.due(skill)!.difference(now).inHours / 24).ceil().clamp(1, 7))} روز دیگر')
                : null,
          ),
      ],
    );
  }
}
