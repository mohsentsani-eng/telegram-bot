import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/equation_lesson.dart';
import '../theme/apex_components.dart';
import '../theme/apex_motion.dart';
import '../theme/expedition.dart';
import '../theme/learning_landmark.dart';
import 'apex_dashboard.dart' show ProgressRing;
import 'equation_screen.dart';
import '../theme/world_scene.dart';

class AdventureEntry extends StatelessWidget {
  const AdventureEntry({super.key, required this.scope, this.studentId});

  final String scope;
  final int? studentId;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.explore_outlined),
        title: const Text('نقشهٔ ماجراجویی آوا'),
        subtitle: const Text('انتخاب مسیر تمرین معادله'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => AdventureScreen(scope: scope, studentId: studentId),
          ),
        ),
      );
}

class AdventureScreen extends StatefulWidget {
  const AdventureScreen({super.key, required this.scope, this.studentId});

  final String scope;
  final int? studentId;

  @override
  State<AdventureScreen> createState() => _AdventureScreenState();
}

class _AdventureScreenState extends State<AdventureScreen> {
  late Future<EquationProgress> _progress;

  @override
  void initState() {
    super.initState();
    _progress = EquationStore(widget.scope).load();
  }

  Future<void> _open(EquationSkill skill) async {
    final prefs = await SharedPreferences.getInstance();
    final avatar = prefs.getInt('apex360_avatar_v1_${widget.scope}') ?? 0;
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EquationScreen(
          scope: widget.scope,
          studentId: widget.studentId,
          startingSkill: skill,
          avatar: avatar.clamp(0, 2),
        ),
      ),
    );
    if (mounted) {
      setState(() {
        _progress = EquationStore(widget.scope).load();
      });
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('نقشهٔ ماجراجویی آوا')),
          body: FutureBuilder<EquationProgress>(
            future: _progress,
            builder: (context, snapshot) {
              final mastered = EquationSkill.values
                  .where((skill) =>
                      (snapshot.data?.independentVariants(skill) ?? 0) >= 2)
                  .length;
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const LearningLandmark(
                    world: World.trail,
                    title: 'مسیر معادله',
                    subtitle: 'ایستگاه موردنظرت را انتخاب کن.',
                    minHeight: 190,
                  ),
                  if (snapshot.hasData)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('مهارت‌های تثبیت‌شده'),
                      subtitle:
                          const Text('هر مهارت با دو حل مستقل ثبت می‌شود.'),
                      trailing: ProgressRing(
                        value: mastered / EquationSkill.values.length,
                        label:
                            '${fa(mastered)} از ${fa(EquationSkill.values.length)}',
                      ),
                    ),
                  const ApexSection('معادلهٔ پایه نهم'),
                  if (snapshot.hasError) const Text('خواندن پیشرفت ممکن نشد.'),
                  for (final (index, (skill, name)) in const [
                    (EquationSkill.balance, 'پل تساوی'),
                    (EquationSkill.brackets, 'رصدخانهٔ پرانتز'),
                  ].indexed)
                    MotionPress(
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: ExpeditionSeal(
                          stage: index,
                          earned: (snapshot.data?.independentVariants(skill) ??
                                  0) >=
                              2,
                          size: 44,
                        ),
                        title: Text(name),
                        subtitle: Text(
                          '${skill.label}\n${fa(snapshot.data?.independentVariants(skill) ?? 0)} حل مستقل',
                        ),
                        trailing: const Icon(Icons.chevron_left),
                        onTap: () => _open(skill),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      );
}
