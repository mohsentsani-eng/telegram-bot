import '../theme/day_timeline.dart';
import '../theme/summit.dart';
import '../services/live_plan.dart';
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
    this.onHelp, this.onGentleStart, this.onAdvisor,required this.studentName, this.nextRow,this.reason,
    required this.dateLabel,
    this.recentMood,
    this.learningStart,
    required this.onQuickStart,
    required this.nextMinutes,
    this.onPractice,
    required this.rows,
    required this.momentum,
    required this.onPlan,
    required this.onReport,
    required this.onToggleTask,this.onStudyRow,
    required this.onFocus,
    required this.onMood,
  });

  final VoidCallback? onGentleStart,onAdvisor,onHelp;
  final List<LiveRow> rows;
  final LiveRow? nextRow;
  final String? reason;
  final String studentName, dateLabel;
  final int? recentMood;
  final Widget? learningStart;
  final StudyMomentum momentum;
  final VoidCallback onPlan, onReport, onFocus, onMood;
  final VoidCallback onQuickStart;
  final int nextMinutes;
  final VoidCallback? onPractice;
  final void Function(Map<String, dynamic>, bool) onToggleTask;
  final ValueChanged<LiveRow>? onStudyRow;

  @override
  Widget build(BuildContext context) {
    final goal=PlanGoal(rows);
    final planned=goal.total;
    final nextSubject=nextRow?.title;
    final target = math.max(1,planned);
    final minutes=goal.credited;
    final reached = planned>0 && minutes >= target;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final quiet = (recentMood ?? 3) <= 2;
    final scale = MediaQuery.textScalerOf(context).scale(16)/16;
    final hint = quiet ? (reached?'با همین حال هم به هدفت رسیدی. حالا کمی استراحت کن.':'لازم نیست همه‌اش را یک‌جا انجام بدهی. یک قدم کوچک کافی است.')
        : reached ? 'به هدف امروز رسیدی! کمی استراحت کن و از پیشرفتت لذت ببر.'
        : planned==0?'برای شروع، یک نوبت به برنامهٔ امروز اضافه کن.'
        : minutes > 0 ? 'تا هدفت ${fa(target-minutes)} دقیقه مانده. یک نوبت دیگر را با هم شروع کنیم؟'
        : 'درس امروز را باز کن و از یک بخش کوتاه شروع کن.';
    void guideSteps(){
                  final guide=ScopedAppearance.of(context).value.guide;
                  showModalBottomSheet<void>(context:context,isScrollControlled:true,useSafeArea:true,
                    builder:(sheet)=>Directionality(textDirection:TextDirection.rtl,child:SafeArea(child:SingleChildScrollView(
                      padding:const EdgeInsets.fromLTRB(20,0,20,20),
                      child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                        Row(children:[
                          if(guide!=ApexGuide.hidden)ClipRRect(borderRadius:BorderRadius.circular(20),child:Image.asset(
                            'assets/guides/${guide.name}_${quiet?"serene":reached?"joy":"focus"}.webp',
                            width:72,height:72,semanticLabel:guide.label)),
                          const SizedBox(width:12),
                          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                            Text(guide==ApexGuide.hidden?'یک قدم کوچک':guide.label,style:theme.textTheme.titleMedium),
                            Text(hint,style:theme.textTheme.bodyLarge),
                          ])),
                        ]),
                        const SizedBox(height:14),
                        if(onGentleStart!=null && nextMinutes>=5)
                          FilledButton.icon(icon:const Icon(Icons.play_arrow_rounded),
                            onPressed:(){Navigator.pop(sheet);onGentleStart!();},
                            label:Text(nextSubject==null?'فقط ۵ دقیقه شروع کنیم':'۵ دقیقه با $nextSubject')),
                        if(reached) FilledButton.icon(icon:const Icon(Icons.spa_outlined),
                          onPressed:()=>Navigator.pop(sheet),label:const Text('وقت استراحت')),
                        Wrap(alignment:WrapAlignment.spaceAround,children:[
                          if(onPractice!=null)TextButton(onPressed:(){Navigator.pop(sheet);onPractice!();},child:const Text('یک تمرین کوتاه')),
                          if(onHelp!=null)TextButton(onPressed:(){Navigator.pop(sheet);onHelp!();},child:const Text('کمک از مشاور')),
                          TextButton(onPressed:(){Navigator.pop(sheet);onMood();},child:const Text('حال امروز')),
                          TextButton(onPressed:(){Navigator.pop(sheet);onReport();},child:const Text('ثبت گزارش')),
                        ])
                      ])))));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Summit(
          altitude: minutes/target,
          child: Padding(
            padding: EdgeInsets.fromLTRB(14,14,18,MediaQuery.sizeOf(context).height<700?58:94*scale.clamp(1,2.4)),
            child: Align(alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(widthFactor: .67,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children:[
                  Text('سلام، $studentName',maxLines:1,overflow:TextOverflow.ellipsis,
                    style: theme.textTheme.headlineSmall?.copyWith(fontSize:21)),
                  const SizedBox(height:4),
                  if(planned>0 && momentum.todayMinutes!=minutes)
                    Text(fa('کل مطالعهٔ امروز ${momentum.todayMinutes} دقیقه'),style:theme.textTheme.labelLarge),
                  Text(planned>0?'هدف امروز  ·  ${fa(minutes)} از ${fa(target)} دقیقه':'مطالعهٔ امروز · ${fa(momentum.todayMinutes)} دقیقه',
                    style: theme.textTheme.labelLarge),
                  Align(alignment:AlignmentDirectional.centerStart,child:Container(
                    padding:const EdgeInsets.symmetric(horizontal:6,vertical:2),
                    decoration:BoxDecoration(color:colors.surface.withValues(alpha:.9),
                      borderRadius:BorderRadius.circular(9)),
                    child:Text(planned==0?'امروز هدف زمان‌دار نداری':[
                    if(goal.advisor>0)'مشاور ${fa(goal.advisor)}',
                    if(goal.personal>0)'شخصی ${fa(goal.personal)}',
                  ].join(' + '),style:theme.textTheme.bodySmall?.copyWith(color:colors.onSurface)))),
                  if(planned>0)const SizedBox(height:8),
                  if(planned>0)TweenAnimationBuilder<double>(
                    tween: Tween(begin:0,end:(minutes/target).clamp(0,1).toDouble()),
                    duration: motionDuration(context,650), curve: Curves.easeOutCubic,
                    builder: (_,value,__) => LinearProgressIndicator(
                      semanticsLabel:'پیشرفت مطالعهٔ امروز', value:value, color:colors.secondary,
                      backgroundColor:colors.surface.withValues(alpha:.77),minHeight:8)),
                ]))),
          ),
        ),
        const SizedBox(height:8),
        Card(margin:EdgeInsets.zero,child:Padding(padding:const EdgeInsets.all(10),
          child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Row(children:[
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text(nextRow == null?'نوبت بعدی':'${nextRow!.source}${nextRow!.start==null?'':' · شروع ${clockLabel(nextRow!.start!)}'}',
                  style: theme.textTheme.labelMedium?.copyWith(color:colors.secondary)),
                Text(nextSubject ?? 'مطالعهٔ آزاد',style:theme.textTheme.titleLarge,
                  maxLines:2,overflow:TextOverflow.ellipsis),
                if(reason!=null)Text(reason!,style:theme.textTheme.bodySmall),
              ])),
              const SizedBox(width:8),
              AvaCompanion(celebrating: reached && !quiet, mood: recentMood, size: 52,
                onInteract: guideSteps),
            ]),
            const SizedBox(height:7),
            FilledButton.icon(
              onPressed: onQuickStart,
              icon: const Icon(Icons.play_arrow_rounded),
              label: Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
                const Text('شروع مطالعه'), Text('${scale>1.2 ? '' : '· '}${fa(nextMinutes)} دقیقه'),
              ]),
            ),
          ]))),
        Wrap(alignment: WrapAlignment.spaceAround, children: [
          TextButton(onPressed:guideSteps,child:const Text('حوصله ندارم')),
          TextButton.icon(onPressed: onReport, icon: const Icon(Icons.edit_note_rounded),
            label: const Text('ثبت گزارش')),
          TextButton.icon(onPressed: onFocus, icon: const Icon(Icons.timer_outlined),
            label: const Text('زمان‌سنج تمرکز')),
        ]),
        Row(children:[
          Expanded(child:Text('برنامهٔ امروز',style:theme.textTheme.titleLarge)),
          Text(fa(dateLabel),style:theme.textTheme.labelMedium),
          IconButton(tooltip:'تقویم',icon:const Icon(Icons.calendar_today_outlined,size:20),onPressed:onPlan),
        ]),
        DayTimeline(rows:rows,onStudyRow:onStudyRow,onToggle:onToggleTask,now:DateTime.now(),onAdvisor:onAdvisor??onPlan),
        if (rows.isEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: onPlan,
              icon: const Icon(Icons.add),
              label: const Text('برنامه‌ریزی امروز'),
            ),
          ),
        const SizedBox(height: 12),
        ExpansionTile(title: const Text('ابزارهای مطالعه و حال من'), children: [
          StudyShortcuts(actions: [
            if (onPractice case final open?) (World.learning, 'آزمون و تمرین', open),
            (World.sanctuary, 'حال امروز', onMood),
          ]),
          if (learningStart != null) learningStart!,
          TextButton(onPressed: () => showStudyGuide(context, guidance: 'یک موضوع کوچک انتخاب کن و از حافظه مرورش کن.',
            onPlan: onPlan, onReport: onReport), child: const Text('روش مرور')),
        ]),
        const SizedBox(height: 14),
      ],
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
      color:Color.alphaBlend(theme.colorScheme.secondary.withValues(alpha:.055),theme.colorScheme.surface),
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
                            : count == steps.length ? 'همهٔ قدم‌های امروز را برداشتی!' : 'گام بعدی · ${steps.firstWhere((step) => !step.$2).$1}',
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
            const SizedBox(height: 10),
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
              builder: (_, value, __) => DecoratedBox(
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(16),gradient: LinearGradient(
                  colors: [theme.colorScheme.tertiaryContainer,theme.colorScheme.surface])),
                child: Padding(padding: const EdgeInsets.symmetric(horizontal:14,vertical:10),
                  child: Row(children:[
                    Icon(Icons.stars_rounded,color:theme.colorScheme.tertiary),
                    const SizedBox(width:8),
                    Expanded(child:Text('${fa(value.round())} امتیاز تلاش امروز',style:theme.textTheme.labelLarge)),
                  ]))),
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

const _studyLevels = [
  (0, 'آغازگر'),
  (1, 'ره‌جو'),
  (3, 'راه‌بلد'),
  (7, 'کاوشگر'),
];

class _MedalPin extends StatelessWidget {
  const _MedalPin(this.medal, {required this.earned});
  final StudyMedal medal;
  final bool earned;

  @override
  Widget build(BuildContext context) {
    final pin = Image.asset('assets/medals/${medal.name}.webp',
        width: 48, height: 48, excludeFromSemantics: true);
    return earned ? pin : ColorFiltered(
      colorFilter: const ColorFilter.matrix([
        .21,.72,.07,0,0, .21,.72,.07,0,0, .21,.72,.07,0,0, 0,0,0,.62,0,
      ]),
      child: pin,
    );
  }
}

class StudyMedalNotice extends StatelessWidget {
  const StudyMedalNotice(this.medal, {super.key});
  final StudyMedal medal;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          MotionBeat(event: medal, milliseconds: 940, builder: (_,t,child) =>
            CustomPaint(foregroundPainter:RewardFlare(t),child:Transform.rotate(angle:math.sin(t*math.pi*2)*(1-t)*.38,
              child:Transform.scale(scale:.68+.32*Curves.easeOutBack.transform(t),child:child))),
              child: _MedalPin(medal, earned: true)),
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
            ApexPanel(
              world: World.reward,
              title: 'دفتر نشان‌های من',
              subtitle: 'سطح ${fa(level + 1)} · ${_studyLevels[level].$2}',
              art: const WorldMark(World.rewardChest, size: 50),
              child: Row(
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
                        color: c.tertiary,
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
                          size: 34,
                        ),
                        const SizedBox(width: 6),
                        Flexible(child: Text(item.$2)),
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
            const SizedBox(height: 14),
            LayoutBuilder(builder: (_,box) {
              final wide = box.maxWidth >= 278 && MediaQuery.textScalerOf(context).scale(14)<19;
              return Wrap(spacing:10,runSpacing:10,children:[
                for (final medal in StudyMedal.values)
                  Container(
                    width: wide ? (box.maxWidth-10)/2 : box.maxWidth,
                    padding:const EdgeInsets.symmetric(horizontal:8,vertical:12),
                    decoration:BoxDecoration(
                      borderRadius:BorderRadius.circular(18),
                      border:Border.all(color:medal.earned(momentum)?c.tertiaryFixedDim:c.outlineVariant),
                      gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,
                        colors:[medal.earned(momentum)?c.tertiaryContainer:c.surfaceContainerLow,c.surface])),
                    child:Column(children:[
                      Semantics(label:medal.earned(momentum)?'به دست آمد':'هدف بعدی',
                        child:MotionBeat(event:medal.earned(momentum),milliseconds:440,
                          builder:(_,v,child)=>Transform.scale(scale:1+.08*math.sin(math.pi*v),child:child),
                          child:_MedalPin(medal,earned:medal.earned(momentum)))),
                      const SizedBox(height:6),
                      Text(medal.title,textAlign:TextAlign.center,style:Theme.of(context).textTheme.titleSmall),
                      Text(medal.detail,textAlign:TextAlign.center,style:Theme.of(context).textTheme.bodySmall),
                    ]))
              ]);
            }),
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
        valueListenable: ScopedAppearance.of(context),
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
                  child: Stack(children: [
                    ClipRRect(
                    borderRadius: BorderRadius.circular(widget.size * .28),
                    child: AnimatedSwitcher(
                      duration: motionDuration(context, 180),
                      child: _portrait(guide),
                    )),
                    if (widget.onInteract != null)
                      Positioned(bottom:0,right:0,child:DecoratedBox(
                        decoration:BoxDecoration(color:Theme.of(context).colorScheme.surface,
                          borderRadius:BorderRadius.circular(9)),
                        child:Padding(padding:const EdgeInsets.all(3),
                          child:Icon(Icons.chat_bubble_outline_rounded,size:15,color:Theme.of(context).colorScheme.primary)))),
                  ]),
                ),
              ),
            ),
          );
        },
      );
  Widget _portrait(ApexGuide guide) {
    final expression = widget.onInteract!=null && _greetings.isOdd
        ? (widget.mood ?? 3) <= 2 || widget.celebrating ? 'serene' : 'joy'
        : switch ((widget.celebrating, widget.focused, widget.mood)) {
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
    final first = _period==_ReportPeriod.week ? weekStart(today) : shiftDay(today,1-span);
    final minutes = List<int>.filled(count, 0);
    final tests = List<int>.filled(count, 0);
    for (final entry in entries) {
      final day=_calendarDay(entry.day);
      final position = DateTime.utc(day.year,day.month,day.day)
          .difference(DateTime.utc(first.year,first.month,first.day)).inDays;
      if (position < 0 || position >= span) continue;
      final index = position ~/ bucketLength;
      minutes[index] += entry.minutes;
      tests[index] += entry.tests;
    }
    String labelAt(int index) {
      final offset = math.min(span - 1, (index + 1) * bucketLength - 1);
      final date = Jalali.fromDateTime(shiftDay(first,offset));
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
        if(_period==_ReportPeriod.week)
          Text('این هفته · شنبه تا جمعه · کل مطالعه با زمان آزاد',
            textAlign:TextAlign.center,style:Theme.of(context).textTheme.bodySmall),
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
    final guide = ScopedAppearance.of(context).value.guide;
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
                        size: 76),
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
              : math.min(actions.length, 4);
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
                            WorldMark(world, size: 27),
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
