import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/equation_lesson.dart';
import '../services/study_coaching.dart';
import '../theme/education_profile.dart';
import 'equation_screen.dart';

class LearningStart extends StatefulWidget {
  const LearningStart({
    super.key,
    required this.scope,
    this.studentId,
    required this.grade,
    required this.track,
    required this.plannedSubjects,
    required this.history,
    required this.lowEnergy,
    required this.onFocus,
  });

  final String scope;
  final int? studentId;
  final String grade, track;
  final Iterable<String> plannedSubjects;
  final Iterable<Map<String, dynamic>> history;
  final bool lowEnergy;
  final ValueChanged<int> onFocus;

  @override
  State<LearningStart> createState() => _LearningStartState();
}

class _LearningStartState extends State<LearningStart> {
  late Future<EquationProgress> _progress;
  bool _gentle = false;
  bool _opening = false;

  Future<EquationProgress> _load() => EquationStore(widget.scope).load();

  @override
  void initState() {
    super.initState();
    _progress = _load();
  }

  @override
  void didUpdateWidget(LearningStart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scope != widget.scope) {
      _gentle = false;
      _progress = _load();
    }
  }

  Future<void> _open(int minutes, {required bool gentle}) async {
    if (_opening) return;
    _opening = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final avatar = prefs.getInt('apex360_avatar_v1_${widget.scope}') ?? 0;
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: EquationScreen(
            scope: widget.scope,
            studentId: widget.studentId,
            minutes: minutes,
            gentle: gentle,
            avatar: avatar.clamp(0, 2),
          ),
        ),
      ));
      if (mounted) {
        setState(() {
          _progress = _load();
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('باز کردن تمرین ممکن نشد. دوباره تلاش کن.')),
        );
      }
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<EquationProgress>(
        future: _progress,
        builder: (context, snapshot) {
          final now = DateTime.now();
          final progress = snapshot.data;
          final dates = widget.history
              .map((row) =>
                  DateTime.tryParse(row['created_at']?.toString() ?? ''))
              .whereType<DateTime>()
              .where((date) => !date.isAfter(now));
          final returning = dates.isNotEmpty &&
              dates.every(
                  (date) => now.difference(date) >= const Duration(days: 7));
          final gentle = _gentle || widget.lowEnergy || returning;
          final plan = recommendLearning(
            now: now,
            grade: widget.grade,
            track: widget.track,
            plannedSubjects: widget.plannedSubjects,
            history: widget.history,
            lowEnergy: gentle,
            equationDue: EquationSkill.values.any(
              (skill) => progress?.due(skill)?.isAfter(now) == false,
            ),
          );
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('پیشنهاد آوا: ${plan.subject}'),
                  if (gentle)
                    const Text(
                        'هر زمان آماده‌ای، یک قدم کافی است. می‌توانی بعد از همان قدم توقف کنی.'),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (label, minutes) in [
                        ('شروع پنج‌دقیقه‌ای', 5),
                        ('شروع پانزده‌دقیقه‌ای', 15),
                        ('مطالعهٔ جدی', 25),
                      ])
                        OutlinedButton(
                          onPressed: () => plan.equation
                              ? _open(minutes, gentle: gentle && minutes == 5)
                              : widget.onFocus(minutes),
                          child: Text(label),
                        ),
                    ],
                  ),
                  if (!gentle)
                    TextButton(
                      onPressed: () => setState(() => _gentle = true),
                      child: const Text('امروز انرژی کمی دارم'),
                    ),
                  if (isNinthGrade(widget.grade) && !plan.equation)
                    TextButton(
                      onPressed: () => _open(5, gentle: gentle),
                      child: const Text('تمرین تعاملی معادله'),
                    ),
                  if (progress != null &&
                      (progress.attempts.isNotEmpty ||
                          progress.requests.isNotEmpty))
                    TextButton(
                      onPressed: () => _open(5, gentle: gentle),
                      child: Text(progress.requests.isEmpty
                          ? 'مرور و نقشهٔ مهارت‌ها'
                          : 'مرور، نقشهٔ مهارت‌ها و محل‌های توقف'),
                    ),
                ],
              ),
            ),
          );
        },
      );
}

class SavedEquationSkillMap extends StatelessWidget {
  const SavedEquationSkillMap({super.key, required this.scope});

  final String scope;

  @override
  Widget build(BuildContext context) => FutureBuilder<EquationProgress>(
        future: EquationStore(scope).load(),
        builder: (context, snapshot) {
          final progress = snapshot.data;
          if (progress == null) return const SizedBox.shrink();
          return EquationSkillMap(progress: progress);
        },
      );
}
