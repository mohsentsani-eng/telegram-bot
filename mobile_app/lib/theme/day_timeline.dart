import 'package:flutter/material.dart';
import '../services/live_plan.dart';
import 'apex_components.dart';

String clockLabel(int minutes) {
  final m = minutes % 1440;
  return fa(
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}');
}

class DayTimeline extends StatelessWidget {
  const DayTimeline(
      {super.key,
      required this.rows,
      required this.onToggle,
      required this.onAdvisor,this.onStudyRow,
      required this.now});
  final List<LiveRow> rows;
  final void Function(Map<String, dynamic>, bool) onToggle;
  final VoidCallback onAdvisor;
  final ValueChanged<LiveRow>? onStudyRow;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final minute = now.hour * 60 + now.minute;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(children: [
      for (final (index, row) in rows.indexed)
        Builder(builder: (context) {
          final item = (
            at: row.start,
            duration: row.minutes,
            name: row.title,
            done: row.complete,
            task: row.task
          );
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
                  if (row.active || row.checked) row.status else status,
                  if (row.active) '${fa(row.studied)} دقیقه ثبت شد'
                ].join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                    color: current || item.done
                        ? accent
                        : colors.onSurfaceVariant))
          ]);
          return Stack(children: [
            if (index != rows.length - 1)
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
                                onChanged: item.done
                                    ? null
                                    : (v) => onToggle(task, v ?? false));
                          return ListTile(
                              contentPadding: pad,
                              leading: mark,
                              title: content,
                              trailing: Icon(
                                  item.done
                                      ? Icons.check_circle_rounded
                                      : Icons.chevron_left_rounded,
                                  color: accent),
                              onTap: item.done||onStudyRow==null?onAdvisor:()=>onStudyRow!(row));
                        }),
                      ))
                    ]))
          ]);
        })
    ]);
  }
}
