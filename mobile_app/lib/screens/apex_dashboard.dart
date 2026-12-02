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
            Expanded(
                child: Text('سلام، $studentName',
                    style: Theme.of(context).textTheme.headlineSmall)),
            const SizedBox(width: 8),
            Text(fa(dateLabel),
                textDirection: TextDirection.ltr,
                style: Theme.of(context).textTheme.labelMedium),
          ]),
        ),
        AvaHero(
          title: allDone ? 'همه کارهای امروز تیک خوردن!' : 'قدم بعدی',
          mood: recentMood,
          guidance: (recentMood ?? 3) <= 2
              ? 'اگر دوست داری، امروز یک قدم کوچک بردار یا کمی مکث کن.'
              : allDone
                  ? 'وقت یک استراحت کوتاهه.'
                  : tasks.isEmpty
                      ? 'یک مرور کوتاه برای شروع کافیه.'
                      : 'از ${tasks.firstWhere((task) => task['done'] != true)['title']} شروع کن.',
          celebrating: allDone || momentum.todayMinutes > 0,
          onPlan: onPlan,
          onReport: onReport,
          onFocus: onFocus,
        ),
        RewardsEntry(momentum: momentum),
        MissionBoard(momentum: momentum, onFocus: onFocus, onReport: onReport),
        if (learningStart != null) learningStart!,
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
                          style: Theme.of(context)
                              .textTheme
                              .labelLarge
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
        onPressed: () => showAva(context,
            guidance: guidance, onPlan: onPlan, onReport: onReport),
        icon: AvaCompanion(celebrating: celebrating, mood: mood, size: 100),
      ),
      footer: Wrap(spacing: 8, runSpacing: 4, children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(
              backgroundColor: AppColors.mint,
              foregroundColor: AppColors.night),
          onPressed: onFocus,
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('زمان‌سنج تمرکز'),
        ),
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: Colors.white),
          onPressed: onReport,
          icon: const Icon(Icons.edit_note),
          label: const Text('ثبت مطالعه'),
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
                showModalBottomSheet<void>(
                    context: context,
                    showDragHandle: true,
                    builder: (sheet) => SafeArea(
                        child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ExpeditionSeal(
                                      stage: index, earned: step.$4, size: 66),
                                  Text(ExpeditionMap.names[index],
                                      style: theme.textTheme.titleLarge),
                                  Text(step.$2),
                                  if (step.$4)
                                    const Text('این نشان امروز ثبت شده است.'),
                                  const SizedBox(height: 12),
                                  FilledButton(
                                      onPressed: () {
                                        Navigator.pop(sheet);
                                        step.$7();
                                      },
                                      child: Text(index == 1
                                          ? 'باز کردن زمان‌سنج'
                                          : 'باز کردن گزارش')),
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
              tween:
                  Tween<double>(begin: 0, end: momentum.pointsToday.toDouble()),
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

class RewardsEntry extends StatelessWidget {
  const RewardsEntry({super.key, required this.momentum});

  final StudyMomentum momentum;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: const Icon(Icons.workspace_premium_rounded),
          title: const Text('سطح و پاداش‌ها'),
          subtitle: Text('${fa(momentum.points)} امتیاز تلاش'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                appBar: AppBar(title: const Text('سطح و پاداش‌ها')),
                body: WorldBackdrop(
                  world: World.reward,
                  child: ListView(
                    padding: const EdgeInsets.all(14),
                    children: [StudyAchievements(momentum: momentum)],
                  ),
                ),
              ),
            ),
          )),
        ),
      );
}

const _studyLevels = [
  (0, 'آغازگر'),
  (1, 'ره‌جو'),
  (3, 'راه‌بلد'),
  (7, 'کاوشگر'),
];

class StudyAchievements extends StatelessWidget {
  const StudyAchievements({super.key, required this.momentum});
  final StudyMomentum momentum;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final last = momentum.lastActiveDay;
    final jalali = last == null ? null : Jalali.fromDateTime(last);
    final level =
        _studyLevels.lastIndexWhere((entry) => entry.$1 <= momentum.activeDays);
    final next =
        level + 1 < _studyLevels.length ? _studyLevels[level + 1] : null;
    final start = _studyLevels[level].$1;
    final progress =
        next == null ? 1.0 : (momentum.activeDays - start) / (next.$1 - start);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            WorldScene(
              world: World.reward,
              title: 'دفتر نشان‌های من',
              detail: 'سطح ${fa(level + 1)} · ${_studyLevels[level].$2}',
              event: (level, momentum.activeDays),
              height: 258,
              companion: AvaCompanion(celebrating: level > 0, size: 125),
              footer: Row(
                children: [
                  Expanded(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.0, end: progress),
                      duration: motionDuration(context, 760),
                      curve: Curves.easeOutCubic,
                      builder: (_, value, __) => LinearProgressIndicator(
                        value: value,
                        borderRadius: BorderRadius.circular(12),
                        minHeight: 8,
                        color: const Color(0xffffcc65),
                        backgroundColor: const Color(0xff53518a),
                        semanticsLabel: 'پیشرفت تا نشان بعدی',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('${fa(momentum.points)} امتیاز',
                      style: const TextStyle(color: Colors.white)),
                ],
              ),
            ),
            if (next != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.lock_open_rounded),
                title: Text('نشان بعدی • ${next.$2}'),
                subtitle: Text(
                    '${fa(next.$1 - momentum.activeDays)} روز فعالیت دیگر'),
              ),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                for (final (index, item) in _studyLevels.skip(1).indexed)
                  FilledButton.tonal(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                        icon: ExpeditionSeal(
                          stage: index,
                          earned: momentum.activeDays >= item.$1,
                          size: 64,
                        ),
                        title: Text(item.$2),
                        content: Text(momentum.activeDays >= item.$1
                            ? 'این نشان را با ${fa(item.$1)} روز فعالیت به دست آوردی.'
                            : 'برای این نشان، در ${fa(item.$1)} روز متفاوت فعالیت ثبت کن.'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('بستن'),
                          ),
                        ],
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ExpeditionSeal(
                          stage: index,
                          earned: momentum.activeDays >= item.$1,
                          size: 25,
                        ),
                        const SizedBox(width: 6),
                        Text(item.$2),
                      ],
                    ),
                  ),
              ],
            ),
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
                          foregroundColor:
                              earned ? c.onTertiaryContainer : c.onSurface,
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
}) =>
    showModalBottomSheet<void>(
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
              event: (
                widget.celebrating,
                widget.focused,
                widget.mood,
                _greetings
              ),
              milliseconds: 840,
              child: SizedBox.square(dimension: widget.size),
              builder: (context, progress, child) {
                final lift = progress == 1 ? 0.0 : math.sin(math.pi * progress);
                final wing = lift * math.sin(progress * math.pi * 4);
                final blink = progress > .18 && progress < .43
                    ? math.sin((progress - .18) / .25 * math.pi)
                    : 0.0;
                return CustomPaint(
                  foregroundPainter: _AvaExpression(
                    blink: blink,
                    greeting: _greetings.isOdd,
                    celebrating: widget.celebrating,
                    focused: widget.focused,
                    mood: widget.mood,
                    lift: lift,
                  ),
                  child: SizedBox.square(
                    dimension: widget.size,
                    child: Transform.translate(
                      offset: Offset(0, -lift * widget.size * .05),
                      child: Transform.rotate(
                        angle: lift * math.sin(2 * math.pi * progress) * .07,
                        child: Transform.scale(
                          scale: .88,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              for (final side in [-1, 1])
                                Transform.rotate(
                                  angle: side * wing * .13,
                                  alignment: Alignment(-side * .14, .20),
                                  child: ClipPath(
                                    clipper: _OwlLayer(side),
                                    child: const _OwlArtwork(),
                                  ),
                                ),
                              const ClipPath(
                                clipper: _OwlLayer(0),
                                child: _OwlArtwork(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
}

class _OwlArtwork extends StatelessWidget {
  const _OwlArtwork();

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/worlds/ava-owl.webp',
        fit: BoxFit.fill,
        excludeFromSemantics: true,
      );
}

class _OwlLayer extends CustomClipper<Path> {
  const _OwlLayer(this.side);

  final int side;

  @override
  Path getClip(Size size) {
    final points = switch (side) {
      -1 => const [
          Offset(0, .13),
          Offset(.20, .22),
          Offset(.26, .43),
          Offset(.38, .52),
          Offset(.40, .61),
          Offset(.31, .75),
          Offset(0, .84),
        ],
      1 => const [
          Offset(1, .10),
          Offset(.80, .20),
          Offset(.76, .37),
          Offset(.68, .49),
          Offset(.68, .67),
          Offset(.76, .75),
          Offset(1, .82),
        ],
      _ => const [
          Offset(0, 0),
          Offset(1, 0),
          Offset(1, .19),
          Offset(.80, .20),
          Offset(.76, .37),
          Offset(.70, .49),
          Offset(.70, .67),
          Offset(.77, .77),
          Offset(1, .92),
          Offset(1, 1),
          Offset(0, 1),
          Offset(0, .94),
          Offset(.29, .75),
          Offset(.38, .61),
          Offset(.36, .52),
          Offset(.25, .43),
          Offset(.18, .24),
          Offset(0, .21),
        ],
    };
    return Path()
      ..addPolygon(
        [for (final p in points) Offset(p.dx * size.width, p.dy * size.height)],
        true,
      );
  }

  @override
  bool shouldReclip(_OwlLayer oldClipper) => side != oldClipper.side;
}

class _AvaExpression extends CustomPainter {
  const _AvaExpression({
    required this.blink,
    required this.greeting,
    required this.celebrating,
    required this.focused,
    required this.mood,
    required this.lift,
  });

  final double blink, lift;
  final bool greeting, celebrating, focused;
  final int? mood;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    final step = width * .88;
    final origin = Offset(width * .06, width * (.06 - .05 * lift));
    if (blink > .85 || focused || mood == 1 || mood == 2) {
      final relax = focused || mood == 1 || mood == 2;
      for (final (x, y, angle) in [
        (.423, .345, -.22),
        (.603, .292, -.26),
      ]) {
        final center = origin + Offset(step * x, step * y);
        canvas.save();
        canvas.translate(center.dx, center.dy);
        canvas.rotate(angle);
        final lid = Rect.fromCenter(
          center: Offset.zero,
          width: step * .124,
          height: step * .100,
        );
        canvas.drawOval(
          lid,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xffefd7c8), Color(0xffc7a19b)],
            ).createShader(lid),
        );
        canvas.drawArc(
          lid.deflate(step * .014),
          relax ? math.pi : 0,
          math.pi,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = step * .016
            ..color = const Color(0xff422544),
        );
        canvas.restore();
      }
    }
    if (greeting || celebrating) {
      final paint = Paint()..color = const Color(0xffffd681);
      for (final (x, y) in [(.13, .22), (.86, .20), (.92, .57)]) {
        final center = Offset(width * x, width * (y - .09 * lift));
        final radius = width * (.020 + .015 * lift);
        canvas.drawPath(
          Path()
            ..moveTo(center.dx, center.dy - radius)
            ..quadraticBezierTo(
                center.dx, center.dy, center.dx + radius, center.dy)
            ..quadraticBezierTo(
                center.dx, center.dy, center.dx, center.dy + radius)
            ..quadraticBezierTo(
                center.dx, center.dy, center.dx - radius, center.dy)
            ..quadraticBezierTo(
                center.dx, center.dy, center.dx, center.dy - radius),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_AvaExpression oldDelegate) =>
      oldDelegate.blink != blink ||
      oldDelegate.lift != lift ||
      oldDelegate.greeting != greeting ||
      oldDelegate.celebrating != celebrating ||
      oldDelegate.focused != focused ||
      oldDelegate.mood != mood;
}

class StudyReportCharts extends StatefulWidget {
  const StudyReportCharts({
    super.key,
    required this.entries,
    required this.now,
  });

  final List<StudyEntry> entries;
  final DateTime now;

  @override
  State<StudyReportCharts> createState() => _StudyReportChartsState();
}

enum _ReportPeriod { week, month, all }

class _StudyReportChartsState extends State<StudyReportCharts> {
  _ReportPeriod _period = _ReportPeriod.week;

  DateTime _calendarDay(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day);

  @override
  Widget build(BuildContext context) {
    final today = _calendarDay(widget.now);
    final entries = widget.entries
        .where((entry) => !_calendarDay(entry.day).isAfter(today));
    final earliest = entries.fold(today, (first, entry) {
      final day = _calendarDay(entry.day);
      return day.isBefore(first) ? day : first;
    });
    final span = switch (_period) {
      _ReportPeriod.week => 7,
      _ReportPeriod.month => 30,
      _ReportPeriod.all => math.max(7, today.difference(earliest).inDays + 1),
    };
    final bucketLength = (span / 7).ceil();
    final count = (span / bucketLength).ceil();
    final first = today.subtract(Duration(days: span - 1));
    final minutes = List<int>.filled(count, 0);
    final tests = List<int>.filled(count, 0);
    for (final entry in entries) {
      final position = _calendarDay(entry.day).difference(first).inDays;
      if (position < 0) continue;
      final index = position ~/ bucketLength;
      minutes[index] += entry.minutes;
      tests[index] += entry.tests;
    }
    String labelAt(int index) {
      final offset = math.min(span - 1, (index + 1) * bucketLength - 1);
      final date = Jalali.fromDateTime(first.add(Duration(days: offset)));
      return _period == _ReportPeriod.week
          ? '${date.day}'
          : '${date.month}/${date.day}';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            for (final (period, label) in const [
              (_ReportPeriod.week, 'هفتگی'),
              (_ReportPeriod.month, 'ماهانه'),
              (_ReportPeriod.all, 'کل دوره'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: period == _period,
                onSelected: (selected) {
                  if (selected) setState(() => _period = period);
                },
              ),
          ],
        ),
        if (bucketLength > 1)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'هر ستون، حداکثر ${fa(bucketLength)} روز تا تاریخ روی نمودار',
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
        for (final (title, unit, values) in [
          ('زمان مطالعه', 'دقیقه', minutes),
          ('تعداد تست', 'تست', tests),
        ])
          ApexWeekChart(
            key: ValueKey((_period, unit)),
            title: title,
            unit: unit,
            days: [
              for (final (index, value) in values.indexed)
                (label: labelAt(index), value: value),
            ],
          ),
      ],
    );
  }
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
    final total = days.fold<int>(0, (sum, day) => sum + day.value);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(widget.title, style: theme.textTheme.titleMedium),
                  Chip(
                      label: Text('${fa(total)} ${widget.unit}'),
                      avatar: const Icon(Icons.insights_rounded, size: 18)),
                ]),
            const SizedBox(height: 6),
            LayoutBuilder(builder: (context, box) {
              void inspect(DragUpdateDetails event) {
                if (days.isEmpty || box.maxWidth <= 0) return;
                final slot =
                    (event.localPosition.dx / box.maxWidth * days.length)
                        .floor()
                        .clamp(0, days.length - 1);
                final index = Directionality.of(context) == TextDirection.rtl
                    ? days.length - 1 - slot
                    : slot;
                if (_selection != index) setState(() => _selection = index);
              }

              return GestureDetector(
                  onHorizontalDragUpdate: inspect,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final (index, day) in days.indexed)
                        Expanded(
                          child: Semantics(
                            button: true,
                            onTap: () => setState(() => _selection = index),
                            selected: index == selected,
                            label:
                                '${day.label}، ${fa(day.value)} ${widget.unit}',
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
                                            duration:
                                                MediaQuery.disableAnimationsOf(
                                                        context)
                                                    ? Duration.zero
                                                    : const Duration(
                                                        milliseconds: 180),
                                            height: 4 +
                                                76 *
                                                    (day.value / maximum)
                                                        .clamp(0.0, 1.0)
                                                        .toDouble(),
                                            width: 24,
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                begin: Alignment.topCenter,
                                                end: Alignment.bottomCenter,
                                                colors: index == selected
                                                    ? const [
                                                        Color(0xffa4efff),
                                                        Color(0xff315fd8)
                                                      ]
                                                    : const [
                                                        Color(0xffe6a4ff),
                                                        Color(0xff6935c5)
                                                      ],
                                              ),
                                              border: index == selected
                                                  ? Border.all(
                                                      color: theme.colorScheme
                                                          .onSurface,
                                                      width: 1.5,
                                                    )
                                                  : null,
                                              borderRadius:
                                                  BorderRadius.circular(8),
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
              Text('بیشترین مقدار بازه: ${fa(maximum)} ${widget.unit}',
                  style: theme.textTheme.labelMedium),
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
