import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'week_board.dart';
import '../services/live_plan.dart';
import '../services/live_pdf.dart';
import '../theme/apex_components.dart';

class LivePlanSheet extends StatefulWidget {
  const LivePlanSheet(
      {super.key,
      required this.days,
      required this.anchor,
      required this.weekly,
      required this.minimum,
      required this.onAdd,
      required this.change,
      required this.onChange,
      required this.onNew,
      required this.onReport,
      required this.onFocus,
      required this.onEdit,
      this.onFeedback, required this.onAdvisor});
  final Map<DateTime, List<LiveRow>> days;
  final DateTime anchor;
  final bool weekly;
  final int minimum;
  final CommitWeek change;
  final Future<void> Function(int) onAdd;
  final void Function(DateTime, bool) onChange;
  final VoidCallback onNew, onAdvisor;
  final ValueChanged<LiveRow>? onFeedback;
  final ValueChanged<LiveRow> onFocus, onReport, onEdit;
  @override
  State<LivePlanSheet> createState() => _LivePlanSheetState();
}

class _LivePlanSheetState extends State<LivePlanSheet> {
  bool exporting = false;
  Future<void> export(bool print, {bool preview = false}) async {
    if (exporting) return;
    setState(() => exporting = true);
    try {
      final name =
          'Apex360-${dayKey(widget.days.keys.first)}${widget.weekly ? "-week" : ""}.pdf';
      final bytes = await planPdf(widget.days, minimum: widget.minimum);
      if (!mounted) return;
      if (preview) {
        await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => Scaffold(
                appBar: AppBar(title: const Text('برگهٔ برنامه زنده')),
                body: SafeArea(
                    child: PdfPreview.builder(
                        build: (_) => bytes,
                        useActions: false,
                        canDebug: false,
                        allowSharing: false,
                        allowPrinting: false,
                        dpi: 144,
                        initialPageFormat: widget.weekly
                            ? PdfPageFormat.a4.landscape
                            : PdfPageFormat.a4,
                        canChangePageFormat: false,
                        canChangeOrientation: false,
                        onError: (_, error) => const Center(
                            child: Text(
                                'نمایش برگه ممکن نشد. خروجی PDF را ذخیره کن.')),
                        pagesBuilder: (_, pages) => PageView.builder(
                            itemCount: pages.length,
                            itemBuilder: (_, index) => Column(children: [
                                  Expanded(
                                      child: InteractiveViewer(
                                          minScale: 1,
                                          maxScale: 5,
                                          child: Image(
                                              image: pages[index].image,
                                              fit: BoxFit.contain,
                                              semanticLabel:
                                                  'صفحهٔ برنامه زنده'))),
                                  Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Text(fa(
                                          'برگه ${index + 1} از ${pages.length}')))
                                ])))))));
      } else if (print) {
        await Printing.layoutPdf(
            onLayout: (_) => bytes,
            name: name,
            format:
                widget.weekly ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
            dynamicLayout: false);
      } else {
        final file = await FilePicker.platform.saveFile(
            fileName: name,
            type: FileType.custom,
            allowedExtensions: ['pdf'],
            bytes: bytes,
            dialogTitle: 'ذخیرهٔ برنامه');
        if (file != null && mounted)
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('برنامه در فایل PDF ذخیره شد.')));
      }
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(print
                ? 'چاپ در دسترس نیست. از ذخیرهٔ PDF استفاده کن.'
                : 'ذخیره نشد. فضای گوشی و محل ذخیره را بررسی کن.')));
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final days = widget.days;
    if (widget.weekly)
      return WeekBoard(
          grid: WeekMatrix(days, minimum: widget.minimum),
          change: widget.change,
          onAdd: widget.onAdd,
          focus: widget.onFocus,
          report: widget.onReport,onAdvisor:widget.onAdvisor,onFeedback:widget.onFeedback,
          exporting: exporting,
          onExport: (i) => export(i == 2, preview: i == 0),
          onDay: (date) => widget.onChange(date, false),
          onWeek: (n) => widget.onChange(shiftDay(widget.anchor, 7 * n), true));
    final all = days.values.expand((d) => d);
    final theme = Theme.of(context), c = theme.colorScheme;
    final first = days.keys.first, last = days.keys.last, now = DateTime.now();
    final selected = widget.anchor, weekly = widget.weekly;
    final totals=PlanTotals(all);
    final goal=totals.minutes, studied=totals.studied;
    void move(int delta) =>
        widget.onChange(shiftDay(selected, delta * (weekly ? 7 : 1)), weekly);
    final fraction = goal > 0 ? (totals.credited / goal).clamp(0.0, 1.0) : 0.0;
    Widget metric(String name, int actual, int target) =>
        Column(mainAxisSize: MainAxisSize.min, children: [
          Text(name, style: theme.textTheme.bodySmall),
          Text(fa('$actual از $target'),
              textAlign: TextAlign.center, style: theme.textTheme.titleSmall)
        ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 6),
      Row(children: [
        Expanded(
            child: Wrap(spacing: 4, children: [
          for (final week in [false, true])
            ChoiceChip(
                showCheckmark: false,
                label: Text(week ? 'هفته' : 'روز'),
                selected: weekly == week,
                onSelected: (_) => widget.onChange(selected, week))
        ])),
        if (exporting)
          const SizedBox.square(
              dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))
        else ...[
          TextButton(
              onPressed: () => export(false, preview: true),
              child: const Text('برگه A4')),
          IconButton(
              tooltip: 'ذخیرهٔ PDF',
              onPressed: () => export(false),
              icon: const Icon(Icons.picture_as_pdf_outlined)),
          IconButton(
              tooltip: 'چاپ برگهٔ A4',
              onPressed: () => export(true),
              icon: const Icon(Icons.print_outlined))
        ]
      ]),
      Container(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 14),
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [
                    c.primaryContainer.withValues(alpha: .76),
                    c.secondaryContainer.withValues(alpha: .64)
                  ])),
          child: Column(children: [
            Row(children: [
              IconButton(
                  tooltip: 'بازهٔ قبل',
                  onPressed: () => move(-1),
                  icon: const Icon(Icons.arrow_forward_ios_rounded, size: 17)),
              Expanded(
                  child: Text(
                      weekly
                          ? '${planDate(first)} تا ${planDate(last)}'
                          : '${dayNames[first.weekday - 1]} · ${planDate(first)}',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium)),
              IconButton(
                  tooltip: 'بازهٔ بعد',
                  onPressed: () => move(1),
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 17)),
            ]),
            Wrap(
                alignment: WrapAlignment.center,
                spacing: 22,
                runSpacing: 6,
                children: [
                  metric('دقیقه', studied, goal),
                  metric('تست', totals.solved, totals.tests),
                  metric(
                      'تشریحی', totals.answered, totals.written)
                ]),
            if(studied!=totals.credited)Text(fa(totals.breakdown),textAlign:TextAlign.center),
            if (goal > 0) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(
                  value: fraction,
                  minHeight: 6,
                  color: c.secondary,
                  backgroundColor: c.surface,
                  borderRadius: BorderRadius.circular(9))
            ]
          ])),
      Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton.icon(
                icon: const Icon(Icons.add_circle_outline),
                label: const Text('تکلیف تازه'),
                onPressed: widget.onNew),
            if (dayKey(now) != dayKey(selected))
              TextButton(
                  onPressed: () => widget.onChange(now, false),
                  child: const Text('امروز')),
            if (all.any((r) => !r.free))
              Text(
                  fa('${all.where((r) => r.complete).length} از ${all.where((r) => !r.free).length} انجام شد'),
                  style: theme.textTheme.bodySmall),
          ]),
      for (final entry in days.entries) ...[
        if (entry.value.isEmpty)
          const Text('برای این روز یک درس و یک هدف کوچک انتخاب کن.'),
        for (final row in entry.value) _row(row, dayKey(now) == row.day)
      ]
    ]);
  }

  Widget _row(LiveRow r, bool today) {
    final theme = Theme.of(context),
        c = theme.colorScheme,
        lesson = Lesson.of(r.subject);
    final ink = lesson.ink(context);
    final time = liveTime(r);
    final details = [
      if (r.minutes + r.studied > 0) '${r.studied} از ${r.minutes} دقیقه',
      if (r.tests + r.solved > 0) '${r.solved} از ${r.tests} تست',
      if (r.written + r.answered > 0) '${r.answered} از ${r.written} تشریحی'
    ];
    return Container(
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        decoration: BoxDecoration(
            color: lesson.paper(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: ink.withValues(alpha: .14))),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            SubjectMark(r.subject),
            const SizedBox(width: 10),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(fa(r.title), style: theme.textTheme.titleSmall),
                  Wrap(spacing: 6, children: [
                    if (!r.free)
                      Text(time,
                          style: theme.textTheme.bodySmall,
                          textDirection:
                              r.start != null ? TextDirection.ltr : null),
                    Text(r.source,
                        style: theme.textTheme.bodySmall?.copyWith(color: ink))
                  ])
                ])),
            if (r.complete)
              Icon(Icons.check_circle_rounded, color: c.secondary)
            else if (!r.free)
              IconButton(
                  icon: Icon(
                      r.advisor
                          ? Icons.support_agent_rounded
                          : Icons.edit_outlined,
                      color: ink),
                  tooltip: r.advisor ? 'برنامهٔ مشاور' : 'ویرایش تکلیف',
                  onPressed:
                      r.advisor ? widget.onAdvisor : () => widget.onEdit(r))
          ]),
          if (details.isNotEmpty)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(fa(details.join('  ·  ')),
                    style: theme.textTheme.bodyMedium)),
          if (!r.free && r.minutes + r.tests + r.written > 0)
            LinearProgressIndicator(
                value: r.fraction,
                minHeight: 4,
                color: r.complete ? c.secondary : ink,
                borderRadius: BorderRadius.circular(6),
                backgroundColor: c.surface),
          if (!r.free || r.pending)
            Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                      [if (!r.free) fa(r.summary), if (r.pending) 'در صف ارسال']
                          .join(' · '),
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: r.complete ? c.secondary : ink)),
                  if (today && !r.free) ...[
                    if (!r.complete)
                      TextButton.icon(
                          onPressed: () => widget.onFocus(r),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('شروع')),
                    TextButton(
                        onPressed: () => widget.onReport(r),
                        child: const Text('ثبت مطالعه'))
                  ]
                ])
        ]));
  }
}
