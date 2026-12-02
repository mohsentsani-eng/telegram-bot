import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/equation_lesson.dart';
import '../theme/apex_components.dart';
import '../theme/apex_motion.dart';
import '../theme/expedition.dart';
import 'apex_dashboard.dart' show ProgressRing;
import 'equation_screen.dart';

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
  int _waterfallPulse = 0;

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
                  _AdventureTrail(
                    progress: snapshot.data,
                    pulse: _waterfallPulse,
                    onRipple: () => setState(() => _waterfallPulse++),
                    onOpen: _open,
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
                  if (snapshot.hasError) const Text('خواندن پیشرفت ممکن نشد.'),
                ],
              );
            },
          ),
        ),
      );
}

class _AdventureTrail extends StatelessWidget {
  const _AdventureTrail({
    required this.progress,
    required this.pulse,
    required this.onRipple,
    required this.onOpen,
  });

  final EquationProgress? progress;
  final int pulse;
  final VoidCallback onRipple;
  final ValueChanged<EquationSkill> onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, bounds) {
        final height = (bounds.maxWidth * 1.5).clamp(430.0, 670.0);
        const milestones = [
          (EquationSkill.balance, 'پل تساوی', .14, .11),
          (EquationSkill.brackets, 'رصدخانهٔ پرانتز', .44, .03),
        ];
        return ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: ColoredBox(
            color: const Color(0xff141e48),
            child: SizedBox(
              height: height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const Image(
                    image: AssetImage('assets/worlds/islands.webp'),
                    fit: BoxFit.fill,
                    excludeFromSemantics: true,
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: RepaintBoundary(
                        child: MotionBeat(
                          event: (pulse, progress),
                          milliseconds: 1700,
                          child: const SizedBox.expand(),
                          builder: (_, phase, child) => CustomPaint(
                            painter: _WaterfallGlints(phase),
                            child: child,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const PositionedDirectional(
                    top: 12,
                    start: 12,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color(0xe0182149),
                        borderRadius: BorderRadius.all(Radius.circular(14)),
                      ),
                      child: Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Text('معادلهٔ پایه نهم',
                            style: TextStyle(color: Colors.white)),
                      ),
                    ),
                  ),
                  for (final (index, (skill, name, y, x)) in milestones.indexed)
                    PositionedDirectional(
                      bottom: height * y,
                      start: bounds.maxWidth * x,
                      width: math.min(bounds.maxWidth * .78, 292),
                      child: MotionPress(
                        child: Material(
                          color: colors.surfaceContainer.withValues(alpha: .98),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                            side: const BorderSide(color: Color(0xffc7a6fa)),
                          ),
                          child: ListTile(
                            dense: true,
                            leading: ExpeditionSeal(
                              stage: index,
                              earned:
                                  (progress?.independentVariants(skill) ?? 0) >=
                                      2,
                              size: 38,
                            ),
                            title: Text(name),
                            subtitle: Text(
                              '${skill.label} · ${fa(progress?.independentVariants(skill) ?? 0)} حل مستقل',
                            ),
                            trailing: const Icon(Icons.chevron_left),
                            onTap: () => onOpen(skill),
                          ),
                        ),
                      ),
                    ),
                  PositionedDirectional(
                    top: 6,
                    end: 6,
                    child: IconButton(
                      tooltip: 'حرکت آبشارها',
                      onPressed: onRipple,
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xe0182149),
                        foregroundColor: const Color(0xffccedff),
                      ),
                      icon: const Icon(Icons.water_rounded),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _WaterfallGlints extends CustomPainter {
  const _WaterfallGlints(this.phase);

  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final fade = math.sin(math.pi * phase);
    if (fade <= 0) return;
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (final (x, y, length) in [(.156, .29, .15), (.272, .50, .20)]) {
      for (var index = 0; index < 10; index++) {
        final fall = (phase * 2 + index * .157) % 1;
        final left = size.width * (x + (index % 5 - 2) * .007);
        final top = size.height * (y + fall * length);
        paint
          ..strokeWidth = 1 + index % 3 * .55
          ..color = const Color(0xffadf5ff).withValues(alpha: fade * .65);
        canvas.drawLine(Offset(left, top), Offset(left - 2, top + 8), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_WaterfallGlints oldDelegate) =>
      oldDelegate.phase != phase;
}
