import 'package:flutter/material.dart';
import '../services/plan_reminders.dart';
import 'apex_components.dart';

String clockLabel(int minutes) {
  final m = minutes % 1440;
  return fa(
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}');
}

class DayTimeline extends StatelessWidget {
  const DayTimeline(
      {super.key,
      this.completedRefs=const {},required this.personal,
      required this.slots,
      required this.homework,
      required this.onToggle,
      required this.onAdvisor,
      required this.now});
  final List<Map<String, dynamic>> personal, homework;
  final Set<String> completedRefs;
  final List<StudySlot> slots;
  final void Function(Map<String, dynamic>, bool) onToggle;
  final VoidCallback onAdvisor;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final minute = now.hour * 60 + now.minute;
    final items = <({
      String name,
      int? at,
      int duration,
      bool done,
      Map<String, dynamic>? task
    })>[
      // Personal slots are projections of the same tasks, including completed ones here.
      for (final t in personal)
        (
          name: t['title'].toString(),
          at: clockMinute(t['startMinute']),
          duration: (t['plannedMinutes'] as num?)?.toInt() ?? 0,
          done: t['done'] == true || completedRefs.contains('p-${t['id']}'),
          task: t
        ),
      for (final s in slots.where((s) => s.weekday != null))
        (
          name: s.subject,
          at: s.minute,
          duration: s.duration,
          done: completedRefs.contains(s.id),
          task: null
        ),
      for (final t in homework)
        (
          name: t['title'].toString(),
          at: null,
          duration: 0,
          done: t['completed'] == true,
          task: null
        ),
    ];
    // Keep insertion order when times coincide or are unknown.
    final ordered = items.indexed.toList()
      ..sort((a, b) {
        final order = (a.$2.at ?? 1440).compareTo(b.$2.at ?? 1440);
        return order == 0 ? a.$1.compareTo(b.$1) : order;
      });
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(children: [
      for (final (index, entry) in ordered.indexed)
        Builder(builder: (context) {
          final item = entry.$2;
          final at = item.at;
          final end =
              at == null || item.duration <= 0 ? null : at + item.duration;
          final current = !item.done &&
              at != null &&
              minute >= at &&
              end != null &&
              minute < end;
          final task = item.task;
          final status = item.done
              ? 'انجام شد'
              : at == null
                  ? 'بدون ساعت'
                  : current
                      ? 'نوبت الآن'
                      : minute < at
                          ? 'پیش رو'
                          : task == null
                              ? 'پایان نوبت'
                              : 'انجام نشده';
          final lesson = Lesson.of(item.name);
          final accent = item.done ? colors.secondary : lesson.ink(context);
          final timeStyle = theme.textTheme.labelMedium
              ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
          final content =
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.name, style: theme.textTheme.titleSmall),
            Text(
                [
                  task == null ? 'مشاور' : 'شخصی',
                  if (item.duration > 0) '${fa(item.duration)} دقیقه',
                  task?['done']==true && task?['_reportStatus']!=null?task!['_reportStatus'].toString():status
                ].join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                    color: current || item.done
                        ? accent
                        : colors.onSurfaceVariant))
          ]);
          return Stack(children: [
            if (index != ordered.length - 1)
              PositionedDirectional(
                  start: 5,
                  top: 15,
                  bottom: 0,
                  child: Container(width: 2, color: colors.outlineVariant)),
            if (index != 0)
              PositionedDirectional(
                  start: 5,
                  top: 0,
                  height: 16,
                  child: Container(width: 2, color: colors.outlineVariant)),
            Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                          padding: const EdgeInsets.only(top: 13),
                          child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: current || item.done
                                      ? accent
                                      : colors.surface,
                                  border: Border.all(width: 2, color: accent),
                                  boxShadow: current
                                      ? [
                                          BoxShadow(
                                              color:
                                                  accent.withValues(alpha: .15),
                                              spreadRadius: 4)
                                        ]
                                      : null))),
                      Padding(
                          padding: const EdgeInsets.fromLTRB(8, 8, 7, 0),
                          child: Column(children: [
                            if (at != null)
                              Text(clockLabel(at),
                                  textDirection: TextDirection.ltr,
                                  style: timeStyle?.copyWith(
                                      fontWeight: FontWeight.w700)),
                            if (end != null)
                              Text(clockLabel(end),
                                  textDirection: TextDirection.ltr,
                                  style: timeStyle?.copyWith(
                                      color: colors.onSurfaceVariant)),
                            if (end != null && end >= 1440)
                              Text('فردا', style: theme.textTheme.labelSmall),
                            if (at == null)
                              SizedBox(
                                  width: 37,
                                  child: Icon(Icons.more_horiz,
                                      color: colors.outline, size: 20))
                          ])),
                      Expanded(
                          child: Material(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                            side: BorderSide(
                                color: current
                                    ? accent
                                    : accent.withValues(alpha: .13))),
                        color: lesson.paper(context),
                        child: LayoutBuilder(builder: (_, box) {
                          final showMark = box.maxWidth >= 218 &&
                              MediaQuery.textScalerOf(context).scale(14) < 19;
                          final mark = showMark ? SubjectMark(item.name) : null;
                          const pad =
                              EdgeInsetsDirectional.fromSTEB(10, 4, 6, 4);
                          if (task != null)
                            return CheckboxListTile(
                                contentPadding: pad,
                                secondary: mark,
                                title: content,
                                value: item.done,
                                activeColor: colors.secondary,
                                onChanged: (v) => onToggle(task, v ?? false));
                          return ListTile(
                              contentPadding: pad,
                              leading: mark,
                              title: content,
                              trailing: Icon(
                                  item.done
                                      ? Icons.check_circle_rounded
                                      : Icons.chevron_left_rounded,
                                  color: accent),
                              onTap: onAdvisor);
                        }),
                      ))
                    ]))
          ]);
        })
    ]);
  }
}
