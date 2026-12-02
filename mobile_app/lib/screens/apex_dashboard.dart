import '../theme/expedition.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../services/study_momentum.dart';
import '../theme/apex_components.dart';
import '../theme/app_theme.dart';
import '../theme/apex_motion.dart';
import '../theme/journey_art.dart';
import '../theme/world_scene.dart';

class ApexDashboard extends StatelessWidget {
  const ApexDashboard({
    super.key,
    required this.studentName,
    required this.dateLabel,
    this.recentMood,
    this.learningStart,
    required this.tasks,
    required this.momentum,
    required this.onPlan,
    required this.onReport,
    required this.onToggleTask,
    required this.onFocus,
    required this.onMood,
    required this.onProgress,
  });

  final String studentName, dateLabel;
  final int? recentMood;
  final Widget? learningStart;
  final List<Map<String, dynamic>> tasks;
  final StudyMomentum momentum;
  final VoidCallback onPlan, onReport, onFocus, onMood, onProgress;
  final void Function(Map<String, dynamic>, bool) onToggleTask;

  @override
  Widget build(BuildContext context) {
    final done = tasks.where((task) => task['done'] == true).length;
    final allDone = tasks.isNotEmpty && done == tasks.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            Expanded(child: Text('سلام، $studentName', style: Theme.of(context).textTheme.headlineSmall)),
            const SizedBox(width: 8),
            Text(fa(dateLabel), textDirection: TextDirection.ltr, style: Theme.of(context).textTheme.labelMedium),
          ]),
        ),
        AvaHero(
          title: allDone ? 'همه کارهای امروز تیک خوردن!' : 'قدم بعدی',
          mood: recentMood,
          guidance: (recentMood ?? 3) <= 2 ? 'اگر دوست داری، امروز یک قدم کوچک بردار یا کمی مکث کن.' : allDone
              ? 'وقت یک استراحت کوتاهه.'
              : tasks.isEmpty
              ? 'یک مرور کوتاه برای شروع کافیه.'
              : 'از ${tasks.firstWhere((task) => task['done'] != true)['title']} شروع کن.',
          celebrating: allDone || momentum.todayMinutes > 0,
          onPlan: onPlan,
          onReport: onReport,
          onFocus: onFocus,
        ),
        if (learningStart != null) learningStart!,
        MissionBoard(momentum: momentum, onFocus: onFocus, onReport: onReport),
        JourneyActions(onMood: onMood, onProgress: onProgress),
        ApexSection(
          'هدف‌های امروز',
          detail: tasks.isEmpty
              ? 'برای امروز یک تکلیف کوچک انتخاب کن.'
              : '${fa(done)} از ${fa(tasks.length)} تکلیف انجام شد',
        ),
        for (final task in tasks)
          Card(
            child: CheckboxListTile(
              title: Text(task['title'].toString()),
              subtitle: Text('${fa(task['plannedMinutes'] ?? 0)} دقیقه'),
              secondary: SubjectMark(task['title'].toString()),
              value: task['done'] == true,
              onChanged: (value) => onToggleTask(task, value ?? false),
            ),
          ),
        OutlinedButton.icon(
          onPressed: onPlan,
          icon: const Icon(Icons.calendar_today_outlined),
          label: const Text('برنامه‌ریزی امروز'),
        ),
        const SizedBox(height: 14),
      ],
    );
  }
}

class JourneyActions extends StatelessWidget {
  const JourneyActions({
    super.key,
    required this.onMood,
    required this.onProgress,
  });
  final VoidCallback onMood, onProgress;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (index, (label, icon, bg, fg, action)) in [
            (
              'حال روزانه',
              Icons.sentiment_satisfied_alt,
              c.secondaryContainer,
              c.onSecondaryContainer,
              onMood,
            ),
            (
              'پیشرفت من',
              Icons.explore_outlined,
              c.tertiaryContainer,
              c.onTertiaryContainer,
              onProgress,
            ),
          ].indexed) ...[
            if (index > 0) const SizedBox(width: 8),
            Expanded(
              child: Material(
                color: bg,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: action,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      children: [
                        Icon(icon, color: fg, size: 25),
                        const SizedBox(height: 4),
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(color: fg),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class AvaHero extends StatelessWidget {
  const AvaHero({
    super.key,
    required this.title,
    this.mood,
    required this.guidance,
    required this.celebrating,
    required this.onPlan,
    required this.onReport,
    required this.onFocus,
  });
  final String title, guidance;
  final int? mood;
  final bool celebrating;
  final VoidCallback onPlan, onReport, onFocus;

  @override
  Widget build(BuildContext context) {
    return WorldScene(
      world: World.observatory,
      height: 240,
      event: (celebrating, mood),
      title: title,
      label: 'Apex360  ·  همراه من، آوا',
      detail: guidance,
      companion: IconButton(
        tooltip: 'از آوا کمک بگیر',
        onPressed: () => showAva(context, guidance: guidance, onPlan: onPlan, onReport: onReport),
        icon: AvaCompanion(celebrating: celebrating, mood: mood, size: 78),
      ),
      footer: Wrap(spacing: 8, runSpacing: 4, children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.mint, foregroundColor: AppColors.night),
          onPressed: onFocus, icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('زمان‌سنج تمرکز'),
        ),
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: Colors.white),
          onPressed: onReport, icon: const Icon(Icons.edit_note), label: const Text('ثبت مطالعه'),
        ),
      ]),
    );
  }
}

class MissionBoard extends StatelessWidget {
  const MissionBoard({
    super.key,
    required this.momentum,
    required this.onFocus,
    required this.onReport,
  });
  final StudyMomentum momentum;
  final VoidCallback onFocus, onReport;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final steps = [
      (
        'قدم اول',
        'یک فعالیت ثبت کن',
        Icons.flag_rounded,
        momentum.todayMinutes > 0 || momentum.todayTests > 0,
        c.primaryContainer,
        c.onPrimaryContainer,
        onReport,
      ),
      (
        'جزیرهٔ تمرکز',
        '۲۵ دقیقه مطالعه',
        Icons.timer_outlined,
        momentum.todayMinutes >= 25,
        c.secondaryContainer,
        c.onSecondaryContainer,
        onFocus,
      ),
      (
        'قلهٔ تمرین',
        'تمرین یا تست ثبت کن',
        Icons.landscape_rounded,
        momentum.todayTests > 0,
        c.tertiaryContainer,
        c.onTertiaryContainer,
        onReport,
      ),
    ];
    final count = steps.where((step) => step.$4).length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'نقشهٔ مأموریت‌های امروز',
                        style: theme.textTheme.titleLarge,
                      ),
                      Text('${fa(momentum.todayMinutes)} دقیقه مطالعه'),
                      Text('${fa(momentum.todayTests)} تست'),
                    ],
                  ),
                ),
                ProgressRing(
                  value: count / steps.length,
                  label: '${fa(count)} از ۳',
                ),
              ],
            ),
            const SizedBox(height: 10),
            ExpeditionMap(
              completed: [for (final step in steps) step.$4],
              onVisit: (index) {
                final step = steps[index];
                showModalBottomSheet<void>(context: context, showDragHandle: true,
                  builder: (sheet) => SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      ExpeditionSeal(stage: index, earned: step.$4, size: 66),
                      Text(ExpeditionMap.names[index], style: theme.textTheme.titleLarge),
                      Text(step.$2),
                      if (step.$4) const Text('این نشان امروز ثبت شده است.'),
                      const SizedBox(height: 12),
                      FilledButton(onPressed: () { Navigator.pop(sheet); step.$7(); },
                        child: Text(index == 1 ? 'باز کردن زمان‌سنج' : 'باز کردن گزارش')),
                    ]))));
              },
            ),
            const Divider(height: 20),
            if (count == steps.length)
              MotionBeat(
                event: count,
                milliseconds: 620,
                builder: (_, progress, child) => Transform.scale(
                  scale: .88 + .12 * Curves.easeOutBack.transform(progress),
                  child: child,
                ),
                child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.workspace_premium_rounded,
                  color: c.primary,
                ),
                title: const Text('نشانِ مسیر کاملِ امروز'),
              ),
              ),
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: momentum.pointsToday.toDouble()),
              duration: motionDuration(context, 380),
              curve: Curves.easeOutCubic,
              builder: (_, value, __) => Text(
                '${fa(value.round())} امتیاز تلاش امروز',
                style: theme.textTheme.labelLarge,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ProgressRing extends StatelessWidget {
  const ProgressRing({super.key, required this.value, required this.label});
  final double value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: label,
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: 72,
          child: Stack(
            fit: StackFit.expand,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(end: value),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 240),
                builder: (_, progress, child) => CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 7,
                  strokeCap: StrokeCap.round,
                  backgroundColor: colors.secondaryContainer,
                ),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: FittedBox(child: Text(label)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StudyAchievements extends StatelessWidget {
  const StudyAchievements({super.key, required this.momentum});
  final StudyMomentum momentum;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final last = momentum.lastActiveDay;
    final jalali = last == null ? null : Jalali.fromDateTime(last);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            WorldScene(
              world: World.reward,
              title: 'دفتر نشان‌های من',
              detail: '${fa(momentum.points)} امتیاز تلاش · ${fa(momentum.activeDays)} روز مطالعه',
              event: (momentum.points, momentum.activeDays),
              height: 159,
              companion: AvaCompanion(celebrating: momentum.activeDays > 0),
            ),
            Wrap(spacing: 18, runSpacing: 8, children: [
              for (final (index, item) in [(1,'ره‌جو'),(3,'راه‌بلد'),(7,'کاوشگر')].indexed)
                Semantics(label: '${item.$2}، ${fa(item.$1)} روز فعالیت',
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    ExpeditionSeal(stage: index, earned: momentum.activeDays >= item.$1),
                    Text(item.$2), Text('${fa(item.$1)} روز', style: Theme.of(context).textTheme.labelSmall),
                  ])),
            ]),
            Text('بیشترین مطالعه در یک روز: ${fa(momentum.bestMinutes)} دقیقه'),
            Text('طولانی‌ترین پیوستگی شخصی: ${fa(momentum.bestStreak)} روز'),
            if (jalali != null)
              Text(
                'تا ${fa(jalali.day)}/${fa(jalali.month)}، ${fa(momentum.streak)} روز پیوسته',
              ),
            const SizedBox(height: 8),
            const SizedBox(height: 6),
            CustomPaint(
              painter: TrailPainter(
                c.outline,
                Directionality.of(context) == TextDirection.rtl,
              ),
              child: Column(
                children: [
                  for (final (name, detail, earned) in [
                    (
                      'اولین قدم',
                      'یک روز فعالیت ثبت‌شده',
                      momentum.activeDays > 0,
                    ),
                    (
                      'سه روز مطالعه',
                      'فعالیت در سه روز متفاوت',
                      momentum.activeDays >= 3,
                    ),
                    (
                      'سه روز پیوسته',
                      'فعالیت در سه روز پشت‌سرهم',
                      momentum.bestStreak >= 3,
                    ),
                    (
                      'کاشف مسیر',
                      'فعالیت در هفت روز متفاوت',
                      momentum.activeDays >= 7,
                    ),
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 25,
                          backgroundColor: earned
                              ? c.tertiaryContainer
                              : c.surfaceContainerHighest,
                          foregroundColor: earned
                              ? c.onTertiaryContainer
                              : c.onSurface,
                          child: Icon(
                            earned
                                ? Icons.workspace_premium_rounded
                                : Icons.flag_outlined,
                          ),
                        ),
                        title: Text(name),
                        subtitle: Text(detail),
                        trailing: Icon(
                          earned ? Icons.check_rounded : Icons.more_horiz,
                          semanticLabel: earned ? 'به دست آمد' : 'هدف بعدی',
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showAva(
  BuildContext context, {
  required String guidance,
  required VoidCallback onPlan,
  required VoidCallback onReport,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (sheet) => SafeArea(
    child: Directionality(
      textDirection: TextDirection.rtl,
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.night,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                const AvaCompanion(celebrating: false, focused: true),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'آوا، همراه مطالعه',
                        style: TextStyle(
                          color: AppColors.mint,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        guidance,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          ListTile(
            leading: const Icon(Icons.event_available_rounded),
            title: const Text('کار بعدی رو انتخاب کن'),
            subtitle: const Text('یک درس بردار و با ۱۵ دقیقه شروع کن.'),
            onTap: () {
              Navigator.pop(sheet);
              onPlan();
            },
          ),
          const ExpansionTile(
            leading: Icon(Icons.lightbulb_outline),
            title: Text('روش مرور آوا'),
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Text(
                  'کتاب را ببند و سه نکته را از حافظه بگو. بعد پاسخ‌هایت را با کتاب بررسی کن.',
                ),
              ),
            ],
          ),
          ListTile(
            leading: const Icon(Icons.edit_note_rounded),
            title: const Text('نتیجه‌ات رو ثبت کن'),
            subtitle: const Text('زمان مطالعه و تعداد تست‌هایی که زدی.'),
            onTap: () {
              Navigator.pop(sheet);
              onReport();
            },
          ),
        ],
      ),
    ),
  ),
);

class AvaCompanion extends StatefulWidget {
  const AvaCompanion({
    super.key,
    required this.celebrating,
    this.focused = false,
    this.mood,
    this.size = 72,
  });
  final bool celebrating, focused;
  final double size;
  final int? mood;

  @override
  State<AvaCompanion> createState() => _AvaCompanionState();
}

class _AvaCompanionState extends State<AvaCompanion> {
  int _greetings = 0;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.celebrating ? 'آوا، همراه موفقیت' : 'آوا، همراه مطالعه',
    hint: 'برای سلام به آوا لمس کن',
    child: InkResponse(
      radius: widget.size / 2,
      onTap: () => setState(() => _greetings++),
      child: RepaintBoundary(
        child: MotionBeat(
          event: (widget.celebrating, widget.focused, widget.mood, _greetings),
          milliseconds: 840,
          child: SizedBox.square(dimension: widget.size),
          builder: (_, progress, child) {
            final lift = progress == 1 ? 0.0 : math.sin(math.pi * progress);
            return CustomPaint(
              painter: _AvaPainter(
                widget.celebrating, widget.focused, widget.mood,
                lift: lift,
                tilt: lift * math.sin(2 * math.pi * progress),
                greeting: _greetings.isOdd,
              ),
              child: child,
            );
          },
        ),
      ),
    ),
  );
}

class _AvaPainter extends CustomPainter {
  const _AvaPainter(this.celebrating, this.focused, this.mood,
      {required this.lift, required this.tilt, required this.greeting});
  final int? mood;
  final bool celebrating, focused, greeting;
  final double lift, tilt;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 100);
    final orbit = Paint()
      ..color = focused ? const Color(0xFF86A9F8) : const Color(0xFF5D8297)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    canvas.save();
    canvas.translate(50, 50);
    canvas.rotate(-.6 + tilt * .22);
    canvas.drawOval(const Rect.fromLTWH(-44, -26, 88, 52), orbit);
    final comet = Offset(-41 + 82 * lift, -10 - 16 * lift);
    final trail = Paint()
      ..color = const Color(0xFFFCC66E).withValues(alpha: .74 * lift)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    if (lift > 0) {
      canvas.drawPath(
        Path()
          ..moveTo(comet.dx - 18 * lift, comet.dy + 6)
          ..quadraticBezierTo(comet.dx - 8, comet.dy - 3, comet.dx, comet.dy),
        trail,
      );
    }
    canvas.drawCircle(comet, 2.4 + lift, Paint()..color = const Color(0xFFFCC66E));
    canvas.restore();

    canvas.save();
    canvas.translate(3 * tilt, -10 * lift);
    canvas.translate(50, 50);
    canvas.rotate(tilt * .13);
    canvas.translate(-50, -50);
    final paint = Paint();
    final shell = Rect.fromLTWH(13, 20, 72, 65);
    final glow = celebrating
        ? const Color(0xffffd994)
        : switch (mood) {
            1 || 2 => const Color(0xffc7c7ff),
            4 || 5 => const Color(0xffade9ff),
            _ => focused ? const Color(0xff9aecff) : const Color(0xffbcffe5),
          };
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 88), width: 52 - lift * 8, height: 7),
      Paint()..shader = RadialGradient(
        colors: [glow.withValues(alpha: .42), Colors.transparent],
      ).createShader(const Rect.fromLTWH(23, 80, 54, 16)),
    );
    paint.shader = LinearGradient(
      begin: Alignment.topRight,
      end: Alignment.bottomLeft,
      colors: [glow, const Color(0xff255780), const Color(0xff201c51)],
    ).createShader(shell);
    canvas.drawPath(
      Path()
        ..moveTo(65, 38)
        ..quadraticBezierTo(80, 43 - 8 * lift, 93 - 5 * lift, 20 - 7 * lift)
        ..quadraticBezierTo(89, 51, 78, 59)
        ..lineTo(82, 60)
        ..quadraticBezierTo(73, 71, 58, 72)
        ..close(),
      paint,
    );
    paint.shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [const Color(0xfff0fcff), glow, const Color(0xff25748d)],
    ).createShader(shell);
    canvas.drawPath(
      Path()
        ..moveTo(18, 61)
        ..cubicTo(9, 46, 28, 25, 47, 27)
        ..cubicTo(64, 23, 78, 44, 73, 60)
        ..cubicTo(67, 85, 23, 86, 18, 61)
        ..close(),
      paint,
    );
    final rim = Paint()
      ..color = const Color(0xffeffaff).withValues(alpha: .57 + .23 * lift)
      ..strokeWidth = 1.65
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawPath(
      Path()..moveTo(20, 52)..quadraticBezierTo(28, 33, 45, 31),
      rim,
    );
    canvas.drawPath(
      Path()
        ..moveTo(73, 46)
        ..quadraticBezierTo(85 - 4 * lift, 35 - 4 * lift, 91 - 5 * lift, 24 - 7 * lift),
      rim,
    );
    paint.shader = null;
    final visor = RRect.fromRectAndRadius(
      const Rect.fromLTWH(24, 42, 42, 25), const Radius.circular(12),
    );
    canvas.drawRRect(visor, paint..color = const Color(0xff171d39));
    canvas.drawRRect(
      visor,
      Paint()..color = glow.withValues(alpha: .73)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15,
    );
    final scarf = Path()..moveTo(23,70)..quadraticBezierTo(43,85,69,68)
      ..lineTo(60,80)..lineTo(67 + 7 * lift,90 - 7 * lift)..lineTo(55,87)..lineTo(49,79)
      ..quadraticBezierTo(29,82,23,70)..close();
    canvas.drawPath(scarf, paint..color = const Color(0xffffa267));
    canvas.drawPath(Path()..moveTo(24,36)..quadraticBezierTo(32,12,53,21)
      ..lineTo(61,30)..lineTo(77,30)..quadraticBezierTo(68,39,49,35)..close(),
      paint..color = const Color(0xffffd692));
    paint.color = const Color(0xFFFCC66E);
    for (final (x, y) in [
      (21.0, 26.0),
      (78.0, 78.0),
      (54.0, 12.0),
      if (celebrating) ...[(14.0, 80.0), (84.0, 12.0), (65.0, 91.0)],
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y - 5)
          ..lineTo(x + 2, y - 2)
          ..lineTo(x + 5, y)
          ..lineTo(x + 2, y + 2)
          ..lineTo(x, y + 5)
          ..lineTo(x - 2, y + 2)
          ..lineTo(x - 5, y)
          ..lineTo(x - 2, y - 2)
          ..close(),
        paint,
      );
    }
    paint.color = glow;
    final line = Paint()
      ..color = glow
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    for (final x in [34.0, 55.0]) {
      if (mood == 1 || mood == 2 || mood == 4 || mood == 5 || celebrating || focused || (greeting && x == 55)) {
        canvas.drawArc(
          Rect.fromCenter(center: Offset(x, 54), width: 9, height: 8),
          (mood == 5 || mood == 4 || (celebrating && mood == null)) ? math.pi : 0,
          math.pi,
          false,
          line,
        );
      } else {
        canvas.drawOval(
          Rect.fromCenter(center: Offset(x, 52), width: 6, height: 9),
          paint,
        );
      }
    }
    if (mood == 1 || mood == 2) {
      canvas.drawLine(const Offset(41,62), const Offset(49,61), line);
      canvas.drawLine(const Offset(31,47), Offset(38,mood == 1 ? 44 : 49), line);
      canvas.drawLine(const Offset(52,46), const Offset(59,47), line);
    } else if (mood == 5) {
      canvas.drawOval(const Rect.fromLTWH(40,58,11,8),paint);
    } else {
      canvas.drawArc(const Rect.fromLTWH(41, 55, 8, 9), 0, math.pi, false, line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AvaPainter oldDelegate) =>
      oldDelegate.celebrating != celebrating || oldDelegate.focused != focused || oldDelegate.mood != mood ||
      oldDelegate.lift != lift || oldDelegate.tilt != tilt || oldDelegate.greeting != greeting;
}

class ApexWeekChart extends StatefulWidget {
  const ApexWeekChart({
    super.key,
    required this.title,
    required this.unit,
    required this.days,
  });

  final String title;
  final String unit;
  final List<({String label, int value})> days;

  @override
  State<ApexWeekChart> createState() => _ApexWeekChartState();
}

class _ApexWeekChartState extends State<ApexWeekChart> {
  int? _selection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = widget.days;
    final selected = days.isEmpty
        ? 0
        : (_selection ?? days.length - 1).clamp(0, days.length - 1).toInt();
    final maximum = days.fold<int>(
      1,
      (highest, day) => math.max(day.value, highest),
    );
    final colors = theme.colorScheme;
    final total = days.fold<int>(0, (sum, day) => sum + day.value);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12, runSpacing: 4, children: [
                Text(widget.title, style: theme.textTheme.titleMedium),
                Chip(label: Text('${fa(total)} ${widget.unit}'), avatar: const Icon(Icons.insights_rounded, size: 18)),
              ]),
            const SizedBox(height: 6),
            LayoutBuilder(builder: (context, box) {
              void inspect(DragUpdateDetails event) {
                if (days.isEmpty || box.maxWidth <= 0) return;
                final slot = (event.localPosition.dx / box.maxWidth * days.length).floor().clamp(0, days.length - 1);
                final index = Directionality.of(context) == TextDirection.rtl ? days.length - 1 - slot : slot;
                if (_selection != index) setState(() => _selection = index);
              }
              return GestureDetector(onHorizontalDragUpdate: inspect, child:
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (index, day) in days.indexed)
                  Expanded(
                    child: Semantics(
                      button: true,
                      onTap: () => setState(() => _selection = index),
                      selected: index == selected,
                      label: '${day.label}، ${fa(day.value)} ${widget.unit}',
                      child: ExcludeSemantics(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => setState(() => _selection = index),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 3,
                              vertical: 6,
                            ),
                            child: Column(
                              children: [
                                SizedBox(
                                  height: 80,
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: AnimatedContainer(
                                      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180),
                                      height:
                                          4 +
                                          76 *
                                              (day.value / maximum)
                                                  .clamp(0.0, 1.0)
                                                  .toDouble(),
                                      width: 24,
                                      decoration: BoxDecoration(
                                        color: index == selected
                                            ? colors.primary
                                            : colors.secondary,
                                        border: index == selected
                                            ? Border.all(
                                                color:
                                                    theme.colorScheme.onSurface,
                                                width: 1.5,
                                              )
                                            : null,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                FittedBox(
                                  child: Text(
                                    fa(day.label),
                                    textDirection: TextDirection.ltr,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ));
            }),
            if (days.any((day) => day.value > 0))
              Text('بیشترین مقدار این هفته: ${fa(maximum)} ${widget.unit}', style: theme.textTheme.labelMedium),
            if (days.isNotEmpty)
              Text(
                'روز ${fa(days[selected].label)} · ${fa(days[selected].value)} ${widget.unit}',
                style: theme.textTheme.labelLarge,
              ),
          ],
        ),
      ),
    );
  }
}
