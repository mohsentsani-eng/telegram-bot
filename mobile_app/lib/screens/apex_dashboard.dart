import '../theme/appearance.dart';
import '../theme/expedition.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../services/study_momentum.dart';
import '../services/study_medals.dart';
import '../theme/apex_components.dart';
import '../theme/app_theme.dart';
import '../theme/apex_motion.dart';
import '../theme/world_scene.dart';
import '../theme/field_art.dart';

class ApexDashboard extends StatelessWidget {
  const ApexDashboard({
    super.key,
    required this.studentName,
    required this.dateLabel,
    this.recentMood,
    this.learningStart,
    this.onQuickStart,
    this.onAdvisor,
    this.onPractice,
    this.onStartMission,
    this.onTaskReport,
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
  final VoidCallback? onQuickStart, onAdvisor, onPractice;
  final ValueChanged<int>? onStartMission;
  final ValueChanged<Map<String, dynamic>>? onTaskReport;
  final void Function(Map<String, dynamic>, bool) onToggleTask;

  @override
  Widget build(BuildContext context) {
    final done = tasks.where((task) => task['done'] == true).length;
    final allDone = tasks.isNotEmpty && done == tasks.length;
    final next = tasks.where((task) => task['done'] != true).firstOrNull;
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
        StudyLaunch(
          detail: (recentMood != null && recentMood! <= 2)
              ? 'اگر دوست داری، یک مرور کوتاه یا کمی مکث را انتخاب کن.'
              : allDone
                  ? 'کارهای امروز ثبت شدند. اگر خواستی یک مرور کوتاه انجام بده.'
                  : next == null
                      ? 'یک موضوع آشنا برای نوبت کوتاه تمرکز انتخاب کن.'
                      : 'برای «${next['title']}» یک بخش کوچک انتخاب کن.',
          active: allDone || momentum.todayMinutes > 0,
          mood: recentMood,
          onStart: onQuickStart ?? onFocus,
          onChooseMinutes: onStartMission,
          onCheckIn: onMood,
        ),
        const SizedBox(height: 12),
        StudyShortcuts(actions: [
          (World.calendar, 'برنامهٔ درسی', onPlan),
          if (onPractice case final open?)
            (World.learning, 'آزمون و تمرین', open),
          if (onAdvisor case final open?) (World.advisor, 'مشاور من', open),
          (World.progress, 'رشد من', onProgress),
        ]),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            contentPadding: const EdgeInsetsDirectional.fromSTEB(12, 4, 10, 4),
            leading: const WorldMark(World.sanctuary, size: 37),
            title: const Text('حال امروز'),
            subtitle: const Text('اختیاری · پیشنهاد متناسب با حال تو'),
            trailing: const Icon(Icons.chevron_left),
            onTap: onMood,
          ),
        ),
        Wrap(
          children: [
            TextButton.icon(
              onPressed: onFocus,
              icon: const Icon(Icons.timer_outlined),
              label: const Text('زمان‌سنج تمرکز'),
            ),
            TextButton(
              onPressed: () => showStudyGuide(
                context,
                guidance: 'یک موضوع کوچک انتخاب کن و از حافظه مرورش کن.',
                onPlan: onPlan,
                onReport: onReport,
              ),
              child: const Text('روش مرور'),
            ),
          ],
        ),
        ApexSection(
          'هدف‌های امروز',
          detail: tasks.isEmpty
              ? 'برای امروز یک قدم انتخاب کن.'
              : '${fa(done)} از ${fa(tasks.length)} تکلیف انجام شد',
        ),
        if (tasks.isNotEmpty)
          Card(
            child: Column(
              children: [
                for (final (index, task) in tasks.indexed) ...[
                  if (index > 0)
                    const Divider(height: 1, indent: 14, endIndent: 14),
                  CheckboxListTile(
                    title: Text(task['title'].toString()),
                    subtitle: Text('${fa(task['plannedMinutes'] ?? 0)} دقیقه'),
                    secondary: SubjectMark(task['title'].toString()),
                    value: task['done'] == true,
                    onChanged: (value) => onToggleTask(task, value ?? false),
                  ),
                ],
                if ((next, onTaskReport) case (final task?, final report?))
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () => report(task),
                      icon: const Icon(Icons.edit_note_rounded),
                      label: const Text('ثبت مطالعه برای تکلیف بعدی'),
                    ),
                  ),
              ],
            ),
          ),
        if (tasks.isEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: onPlan,
              icon: const Icon(Icons.add),
              label: const Text('برنامه‌ریزی امروز'),
            ),
          ),
        const SizedBox(height: 12),
        if (learningStart != null) learningStart!,
        MissionBoard(
          momentum: momentum,
          lowEnergy: recentMood != null && recentMood! <= 2,
          onStartMission: onStartMission,
          onFocus: onFocus,
          onReport: onReport,
        ),
        RewardsEntry(momentum: momentum),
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

class MissionBoard extends StatelessWidget {
  const MissionBoard({
    super.key,
    required this.momentum,
    required this.onFocus,
    required this.onReport,
    this.lowEnergy = false,
    this.onStartMission,
  });
  final StudyMomentum momentum;
  final VoidCallback onFocus, onReport;
  final bool lowEnergy;
  final ValueChanged<int>? onStartMission;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final target = lowEnergy ? 5 : momentum.suggestedFocus;
    final steps = [
      (
        'یک فعالیت کوتاه ثبت کن',
        momentum.todayMinutes > 0 || momentum.todayTests > 0,
        onReport
      ),
      (
        '${fa(target)} دقیقه مطالعه',
        momentum.todayMinutes >= target,
        () {
          if (onStartMission case final start?) {
            start(target);
          } else {
            onFocus();
          }
        }
      ),
      ('یک تمرین انجام بده و ثبت کن', momentum.todayTests > 0, onReport),
    ];
    final count = steps.where((step) => step.$2).length;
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
                      Wrap(
                        spacing: 8,
                        children: [
                          Text('${fa(momentum.todayMinutes)} دقیقه مطالعه'),
                          Text('${fa(momentum.todayTests)} تست'),
                        ],
                      ),
                      Text(
                        count == 0
                            ? 'هر قدم کوچک ارزش ثبت دارد.'
                            : 'امروز ${fa(count)} قدم برای خودت ثبت کردی.',
                        style: theme.textTheme.bodySmall,
                      ),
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
              hints: [for (final step in steps) step.$1],
              completed: [for (final step in steps) step.$2],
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
                                      stage: index, earned: step.$2, size: 66),
                                  Text(ExpeditionMap.names[index],
                                      style: theme.textTheme.titleLarge),
                                  Text(step.$1),
                                  if (step.$2)
                                    const Text('این نشان امروز ثبت شده است.'),
                                  const SizedBox(height: 12),
                                  FilledButton(
                                      onPressed: () {
                                        Navigator.pop(sheet);
                                        step.$3();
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
                child: const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: ExpeditionSeal(
                      stage: 3, earned: true, celebrateOnMount: true),
                  title: Text('نشانِ مسیر کاملِ امروز'),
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
          leading: const WorldMark(World.reward),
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

class StudyMedalNotice extends StatelessWidget {
  const StudyMedalNotice(this.medal, {super.key});
  final StudyMedal medal;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          ExpeditionSeal(
              stage: medal.index, earned: true, celebrateOnMount: true),
          const SizedBox(width: 14),
          Expanded(child: Text('نشان تازه · ${medal.title}')),
        ],
      );
}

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
              companion: const WorldMark(World.rewardChest, size: 42),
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
                        color: const Color(0xffc76716),
                        backgroundColor: c.tertiaryContainer,
                        semanticsLabel: 'پیشرفت تا نشان بعدی',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('${fa(momentum.points)} امتیاز',
                      style: TextStyle(color: c.onSurface)),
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
            for (final medal in StudyMedal.values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: ExpeditionSeal(
                    stage: medal.index, earned: medal.earned(momentum)),
                title: Text(medal.title),
                subtitle: Text(medal.detail),
                trailing: Icon(
                  medal.earned(momentum)
                      ? Icons.check_rounded
                      : Icons.more_horiz,
                  semanticLabel:
                      medal.earned(momentum) ? 'به دست آمد' : 'هدف بعدی',
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> showStudyGuide(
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
                            'همراه مطالعه',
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
                title: Text('روش مرور هدفمند'),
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
    this.interactive = true,
    this.onInteract,
    this.mood,
    this.size = 72,
  });
  final bool celebrating, focused, interactive;
  final VoidCallback? onInteract;
  final double size;
  final int? mood;

  @override
  State<AvaCompanion> createState() => _AvaCompanionState();
}

class _AvaCompanionState extends State<AvaCompanion> {
  int _greetings = 0;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Appearance>(
        valueListenable: ApexAppearance.current,
        builder: (context, appearance, _) {
          final guide = appearance.guide;
          if (guide == ApexGuide.hidden) return const SizedBox.shrink();
          if (!widget.interactive) {
            return ClipRRect(
              borderRadius: BorderRadius.circular(widget.size * .28),
              child: _portrait(guide),
            );
          }
          return Semantics(
            button: true,
            label: '${guide.label}، همراه مطالعه',
            child: InkResponse(
              radius: widget.size / 2,
              onTap: () {
                setState(() => _greetings++);
                widget.onInteract?.call();
              },
              child: RepaintBoundary(
                child: MotionBeat(
                  event: (
                    widget.celebrating,
                    widget.focused,
                    widget.mood,
                    _greetings
                  ),
                  milliseconds: 610,
                  builder: (context, progress, child) => Transform.translate(
                    offset: Offset(0, -math.sin(math.pi * progress) * 4),
                    child: Transform.rotate(
                      angle: math.sin(math.pi * progress) * .045,
                      child: child,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(widget.size * .28),
                    child: AnimatedSwitcher(
                      duration: motionDuration(context, 180),
                      child: _portrait(guide),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
  Widget _portrait(ApexGuide guide) {
    final expression =
        switch ((widget.celebrating, widget.focused, widget.mood)) {
      (true, _, _) || (_, false, 5) => 'joy',
      (_, _, 1) => 'low',
      (_, _, 2) => 'tired',
      (_, true, _) => 'focus',
      (_, _, 4) => 'serene',
      _ => _greetings.isOdd ? 'joy' : 'calm',
    };
    final asset = 'assets/guides/${guide.name}_$expression.webp';
    return Image.asset(
      asset,
      key: ValueKey(asset),
      width: widget.size,
      height: widget.size,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
    );
  }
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
                                                        Color(0xffA2E9C9),
                                                        Color(0xff24856C)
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

class StudyLaunch extends StatelessWidget {
  const StudyLaunch({
    super.key,
    required this.detail,
    required this.active,
    required this.onStart,
    this.mood,
    this.onChooseMinutes,
    this.onCheckIn,
  });

  final String detail;
  final bool active;
  final VoidCallback onStart;
  final ValueChanged<int>? onChooseMinutes;
  final VoidCallback? onCheckIn;
  final int? mood;

  void _openChoices(BuildContext context) {
    final guide = ApexAppearance.current.value.guide;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                  child: Text('نوبت مطالعه را خودت بساز',
                      style: Theme.of(sheet).textTheme.titleLarge),
                ),
                const AvaCompanion(
                    celebrating: false,
                    focused: true,
                    interactive: false,
                    size: 60),
              ]),
              Text(mood != null && mood! <= 2
                  ? 'یک بخش کوچک کافی است. می‌توانی اول کمی مکث کنی.'
                  : 'یک هدف روشن انتخاب کن. مثلاً یک مثال حل کن و دلیل هر گام را بگو.'),
              const SizedBox(height: 12),
              for (final (minutes, label, subtitle) in const [
                (5, '۵ دقیقه', 'فقط یک تمرین یا یک پاراگراف'),
                (15, '۱۵ دقیقه', 'چند مثال از یک مبحث'),
                (25, '۲۵ دقیقه', 'کار روی یک هدف کامل'),
              ])
                if (minutes == 5 || onChooseMinutes != null)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const WorldMark(World.focus, size: 35),
                    title: Text(label),
                    subtitle: Text(subtitle),
                    onTap: () {
                      Navigator.pop(sheet);
                      if (minutes == 5) {
                        onStart();
                      } else {
                        onChooseMinutes!(minutes);
                      }
                    },
                  ),
              if (onCheckIn case final open?)
                TextButton(
                  onPressed: () {
                    Navigator.pop(sheet);
                    open();
                  },
                  child: Text(guide == ApexGuide.hidden
                      ? 'ثبت حال امروز'
                      : 'ثبت حال امروز با ${guide.label}'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration:
          apexSurface(context, World.observatory, lifted: true, radius: 25),
      child: CustomPaint(
        painter: _LaunchContours(theme.colorScheme.primary),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('قدم بعدی مطالعه',
                            style: theme.textTheme.headlineSmall),
                        const SizedBox(height: 4),
                        Text(detail, style: theme.textTheme.bodyMedium),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 10),
                    child: AvaCompanion(
                        celebrating: active && (mood == null || mood! > 2),
                        mood: mood,
                        onInteract: () => _openChoices(context),
                        size: 74),
                  ),
                ],
              ),
              const SizedBox(height: 13),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  MotionPress(
                    child: FilledButton.icon(
                      onPressed: onStart,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('شروع ۵ دقیقه مطالعه'),
                    ),
                  ),
                  if (onChooseMinutes != null)
                    TextButton(
                      onPressed: () => _openChoices(context),
                      child: const Text('انتخاب زمان'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LaunchContours extends CustomPainter {
  const _LaunchContours(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: .12)
      ..strokeWidth = 1.1
      ..style = PaintingStyle.stroke;
    for (final radius in [37.0, 51.0, 65.0, 79.0, 93.0]) {
      canvas.drawOval(
        Rect.fromCenter(
            center: Offset(39, size.height * .44),
            width: radius * 2,
            height: radius * 1.6),
        paint,
      );
    }
    canvas.drawPath(fieldStar(Offset(111, size.height * .27), 8),
        Paint()..color = color.withValues(alpha: .25));
  }

  @override
  bool shouldRepaint(_LaunchContours old) => old.color != color;
}

class StudyShortcuts extends StatelessWidget {
  const StudyShortcuts({super.key, required this.actions});

  final List<(World, String, VoidCallback)> actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, bounds) {
          const gap = 7.0;
          final columns = bounds.maxWidth < 305 ||
                  MediaQuery.textScalerOf(context).scale(14) > 18
              ? 2
              : 4;
          final width = (bounds.maxWidth - (columns - 1) * gap) / columns;
          final colors = Theme.of(context).colorScheme;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final (world, label, open) in actions)
                SizedBox(
                  width: width,
                  child: Material(
                    color: colors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(17),
                      side: BorderSide(color: colors.outlineVariant),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: open,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(2, 8, 2, 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            WorldMark(world, size: 36),
                            const SizedBox(height: 4),
                            Text(
                              label,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  fontSize: 11,
                                  height: 1.4,
                                  fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
}
