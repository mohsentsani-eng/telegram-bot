import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shamsi_date/shamsi_date.dart';
import '../services/live_plan.dart';
import '../services/live_pdf.dart';
import 'lesson_time.dart';
import '../theme/apex_components.dart';

typedef CommitWeek = Future<bool> Function(WeekChange);

class WeekBoard extends StatefulWidget {
  const WeekBoard(
      {super.key,
      required this.grid,
      required this.change,
      required this.onDay,
      required this.onWeek,
      required this.onAdd,
      required this.report,
      required this.focus,
      required this.onExport,
      this.onAdvisor,
      this.onFeedback,
      required this.exporting});
  final WeekMatrix grid;
  final CommitWeek change;
  final ValueChanged<DateTime> onDay;
  final ValueChanged<int> onWeek;
  final ValueChanged<LiveRow> report, focus;
  final Future<void> Function(int) onAdd;
  final ValueChanged<int> onExport;
  final bool exporting;
  final VoidCallback? onAdvisor;
  final ValueChanged<LiveRow>? onFeedback;
  @override
  State<WeekBoard> createState() => _WeekBoardState();
}

class _WeekBoardState extends State<WeekBoard> {
  final vertical = ScrollController();
  LiveRow? clipboard;
  bool moving = false, busy = false, overview = false;
  WeekMatrix get grid => widget.grid;
  @override
  void dispose() {
    vertical.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(WeekBoard old) {
    super.didUpdateWidget(old);
    if (old.grid.dates.first != grid.dates.first) {
      if (moving) clipboard = null;
      if (vertical.hasClients) vertical.jumpTo(0);
    }
  }

  Future<void> tap(int d, int i) async {
    if (busy) return;
    final row = grid.at(d, i);
    final copy = clipboard;
    final date = grid.dates[d];
    if (copy != null && row != null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('یک خانهٔ خالی را انتخاب کن.')));
      return;
    }
    final result = await showModalBottomSheet<Object>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) => Directionality(
            textDirection: TextDirection.rtl,
            child: _LessonEditor(
                grid: grid,
                day: d,
                position: i,
                feedback: widget.onFeedback != null,
                original: row,
                copy: copy,
                moving: moving)));
    if (result == null || !mounted) return;
    if (result == 'copy' || result == 'move') {
      setState(() {
        clipboard = row;
        moving = result == 'move';
      });
    } else if (result == 'report') {
      widget.report(row!);
    } else if (result == 'focus') {
      widget.focus(row!);
    } else if (result == 'feedback') {
      widget.onFeedback?.call(row!);
    } else if (result == 'day') {
      widget.onDay(date);
    } else if (result is WeekChange) {
      setState(() => busy = true);
      try {
        if (await widget.change(result) && mounted)
          setState(() => clipboard = null);
      } finally {
        if (mounted) setState(() => busy = false);
      }
    }
  }

  Future<void> showTotals(BuildContext context, String dates,
      List<PlanTotals> daily, PlanTotals total) async {
    await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (ctx) {
          final theme = Theme.of(ctx), c = theme.colorScheme;
          Widget line(String title, PlanTotals t, {bool last = false}) =>
              Container(
                  padding:
                      const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                  decoration: BoxDecoration(
                      color: last ? c.secondaryContainer : c.surface,
                      border:
                          Border(bottom: BorderSide(color: c.outlineVariant))),
                  child: Row(children: [
                    for (final value in [
                      title,
                      '${t.studied} از ${t.minutes}',
                      '${t.solved} از ${t.tests}',
                      '${t.answered} از ${t.written}'
                    ])
                      Expanded(
                          child: Text(fa(value),
                              textAlign: TextAlign.center,
                              style: last
                                  ? theme.textTheme.titleSmall
                                  : theme.textTheme.bodyMedium))
                  ]));
          return Directionality(
              textDirection: TextDirection.rtl,
              child: SafeArea(
                  child: SingleChildScrollView(
                      padding: const EdgeInsets.all(12),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Row(children: [
                          Expanded(
                              child: Text('جمع روزها و هفته',
                                  style: theme.textTheme.titleMedium)),
                          IconButton(
                              tooltip: 'بستن جمع‌ها',
                              onPressed: () => Navigator.pop(ctx),
                              icon: const Icon(Icons.close))
                        ]),
                        Text(dates),
                        const Text('عملکرد ثبت‌شده از هدف برنامه'),
                        const SizedBox(height: 12),
                        Row(children: [
                          for (final s in ['روز', 'دقیقه', 'تست', 'تشریحی'])
                            Expanded(
                                child: Text(s,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.labelLarge))
                        ]),
                        for (final (i, t) in daily.indexed)
                          line(dayNames[grid.dates[i].weekday - 1], t),
                        line('کل هفته', total, last: true),
                        const SizedBox(height: 8),
                        Text(fa(
                            'گزارش هفته · ${total.completedCount} از ${total.plannedCount} تکلیف کامل')),
                        Text(fa(total.breakdown), textAlign: TextAlign.center),
                        const Text(
                            'هر نوبت فقط تا سقف زمان خودش در هدف حساب می‌شود. درصد هر خانه میانگین پیشرفت هدف‌های همان نوبت است.',
                            textAlign: TextAlign.center),
                        for (final (d, col) in grid.columns.indexed)
                          for (final r in col.values.where((r) =>
                              r.state == LessonState.overdue ||
                              r.state == LessonState.partial))
                            ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(fa(
                                    '${dayNames[grid.dates[d].weekday - 1]} · ${r.title}')),
                                subtitle: Text(fa(
                                    '${r.summary} · ${r.studied} از ${r.minutes} دقیقه، ${r.solved} از ${r.tests} تست، ${r.answered} از ${r.written} تشریحی'))),
                      ]))));
        });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final today = dayKey(DateTime.now());
    final first = grid.dates.first, last = grid.dates.last;
    final a = Jalali.fromDateTime(first), b = Jalali.fromDateTime(last);
    final dates = fa(
        '${a.day}${a.month != b.month ? ' ${a.formatter.mN}' : ''} تا ${b.day} ${b.formatter.mN} ${b.year}');
    final items = grid.columns.expand((col) => col.values);
    final totals = PlanTotals(items);
    final daily = grid.columns.map((col) => PlanTotals(col.values)).toList();
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final line = dark ? const Color(0xff315061) : const Color(0xffd5e5ee);
    final accent = dark ? const Color(0xff76ebca) : const Color(0xff00786c);
    Widget summary() => Material(
        color: Colors.transparent,
        child: InkWell(
            key: const ValueKey('weekly-totals'),
            onTap: () => showTotals(context, dates, daily, totals),
            borderRadius: BorderRadius.circular(14),
            child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                child: Row(children: [
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.table_chart_outlined, size: 16, color: accent),
                    Text('جمع هفته',
                        style:
                            theme.textTheme.labelSmall?.copyWith(color: accent))
                  ]),
                  for (final (label, pair) in [
                    ('دقیقه', (totals.studied, totals.minutes)),
                    ('تست', (totals.solved, totals.tests)),
                    ('تشریحی', (totals.answered, totals.written))
                  ])
                    Expanded(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(label, style: theme.textTheme.labelMedium),
                      FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(fa('${pair.$1} از ${pair.$2}'),
                              style: theme.textTheme.titleSmall
                                  ?.copyWith(color: accent)))
                    ])),
                  const Icon(Icons.expand_more, size: 17)
                ]))));
    // Keep at least one usable row when dates cross a month, text is
    // enlarged, or the phone turns sideways. Controls can scroll independently.
    final compact = MediaQuery.sizeOf(context).width < 200 + 184 * scale;
    final header = Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
              gradient: LinearGradient(
                  colors: dark
                      ? [const Color(0xff113246), const Color(0xff124345)]
                      : [const Color(0xffe6f4ff), const Color(0xffe3faf0)])),
          child: Row(children: [
            IconButton(
                tooltip: 'نمای روز',
                onPressed: () => widget.onDay(first.isAfter(DateTime.now()) ||
                        dayKey(last).compareTo(today) < 0
                    ? first
                    : DateTime.now()),
                icon: const Icon(Icons.arrow_back_rounded)),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  FittedBox(fit: BoxFit.scaleDown,
                    child: Text('برنامهٔ هفتگی',
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700))),
                  Tooltip(message: dates, child: Text(
                      compact ? fa('${a.month}/${a.day} تا ${b.month}/${b.day}') : dates,
                      semanticsLabel: dates, style: theme.textTheme.bodySmall))
                ])),
            if (wide) Expanded(flex: 2, child: summary()),
            IconButton(
                tooltip: 'هفتهٔ قبل',
                onPressed: () => widget.onWeek(-1),
                icon: const Icon(Icons.chevron_left_rounded)),
            IconButton(
                tooltip: 'هفتهٔ بعد',
                onPressed: () => widget.onWeek(1),
                icon: const Icon(Icons.chevron_right_rounded)),
            if (widget.exporting)
              const CircularProgressIndicator()
            else
              PopupMenuButton<int>(
                  tooltip: 'برگه و چاپ',
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.print_outlined),
                      if (wide && scale <= 1.2) ...[
                        const SizedBox(width: 4),
                        Text('برگه و چاپ', style: theme.textTheme.labelMedium),
                      ]
                    ]),
                  ),
                  onSelected: widget.onExport,
                  itemBuilder: (_) => const [
                        PopupMenuItem(value: 0, child: Text('پیش‌نمایش A4')),
                        PopupMenuItem(value: 1, child: Text('ذخیرهٔ PDF')),
                        PopupMenuItem(value: 2, child: Text('چاپ برنامه'))
                      ])
          ])),
      if (!wide && clipboard == null) summary(),
      if (clipboard == null && !wide)
        Row(children: [
          Expanded(
              child: TextButton.icon(
                  icon: const Icon(Icons.view_day_outlined, size: 17),
                  onPressed: () => widget.onDay(
                      dayKey(first) == dayKey(weekStart(DateTime.now()))
                          ? DateTime.now()
                          : first),
                  label: const Text('برنامهٔ زنده'))),
          if (widget.onAdvisor != null)
            Expanded(
                child: TextButton.icon(
                    icon: const Icon(Icons.support_agent, size: 17),
                    onPressed: widget.onAdvisor,
                    label: const Text('برنامهٔ مشاور'))),
        ]),
      if (clipboard != null)
        Material(
            color: c.primaryContainer,
            child: ListTile(
                dense: true,
                title: Text(
                    '${moving ? 'انتقال' : 'کپی'} ${clipboard!.subject} · خانهٔ مقصد را لمس کن'),
                trailing: TextButton(
                    onPressed: () => setState(() => clipboard = null),
                    child: const Text('لغو')))),
    ]);
    return LayoutBuilder(builder: (context, bounds) => Column(children: [
      ConstrainedBox(
        constraints: BoxConstraints(maxHeight: bounds.maxHeight * .48),
        child: SingleChildScrollView(primary: false, child: header)),
      Expanded(child: LayoutBuilder(builder: (_, box) {
        final mini = overview;
        final scrollDates = box.maxHeight < 120 * scale;
        final gutter = mini ? 20.0 : 32.0;
        final width = mini
            ? box.maxWidth
            : math.max(box.maxWidth, gutter + 7 * math.max(114.0, 114 * scale));
        final cellWidth = (width - gutter) / 7;
        final cellHeight = mini
            ? (wide ? 60.0 : 78.0) * math.max(1.0, scale)
            : 149.0 * math.max(1.0, scale);
        final datesRow = Row(children: [
          SizedBox(
              width: gutter,
              child: Icon(Icons.schedule_rounded,
                  size: mini ? 14 : 18, color: c.onSurfaceVariant)),
          for (final (day, date) in grid.dates.indexed)
            SizedBox(
                width: cellWidth,
                child: Material(
                    color: dayKey(date) == today
                        ? accent.withValues(alpha: .14)
                        : Colors.transparent,
                    child: InkWell(
                        onTap: () => widget.onDay(date),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            child: Wrap(
                                alignment: WrapAlignment.center,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6,
                                children: [
                                  Text(
                                      mini && !wide
                                          ? [
                                              'ش',
                                              'ی',
                                              'د',
                                              'س',
                                              'چ',
                                              'پ',
                                              'ج'
                                            ][day]
                                          : dayNames[date.weekday - 1],
                                      style: theme.textTheme.titleSmall),
                                  Text(fa(Jalali.fromDateTime(date).day),
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                              color: accent,
                                              fontWeight: FontWeight.bold))
                                ])))))
        ]);
        return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
                width: width,
                height: box.maxHeight,
                child: Column(children: [
                  if (!scrollDates) datesRow,
                  Expanded(
                      child: Scrollbar(
                          controller: vertical,
                          child: ListView.builder(
                              controller: vertical,
                              itemCount: grid.count + (scrollDates ? 1 : 0),
                              itemBuilder: (_, index) {
                                if (scrollDates && index == 0) return datesRow;
                                final i = scrollDates ? index - 1 : index;
                                return SizedBox(
                                  height: cellHeight,
                                  child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Container(
                                            width: gutter,
                                            decoration: BoxDecoration(
                                                border: Border(
                                                    top: BorderSide(
                                                        color: line))),
                                            alignment: Alignment.center,
                                            child: Text(fa(i + 1),
                                                style: theme
                                                    .textTheme.titleSmall)),
                                        for (int d = 0; d < 7; d++)
                                          Container(
                                              width: cellWidth,
                                              decoration: BoxDecoration(
                                                  color: dayKey(grid.dates[d]) ==
                                                          today
                                                      ? accent.withValues(
                                                          alpha: .035)
                                                      : c.surface,
                                                  border: BorderDirectional(
                                                      top: BorderSide(
                                                          color: line),
                                                      start: BorderSide(
                                                          color: line))),
                                              padding:
                                                  EdgeInsets.all(mini ? 1 : 3),
                                              child: Semantics(
                                                  label:
                                                      '${dayNames[grid.dates[d].weekday - 1]}، نوبت ${fa(i + 1)}',
                                                  button: true,
                                                  child: InkWell(
                                                      key: ValueKey(
                                                          'cell-$d-$i'),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              10),
                                                      onTap: () => tap(d, i),
                                                      child: grid.at(d, i) ==
                                                              null
                                                          ? Center(child: Icon(Icons.add_rounded, size: mini ? 17 : 21, color: clipboard == null ? c.outline.withValues(alpha: .55) : accent))
                                                          : _Tile(row: grid.at(d, i)!, mini: mini))))
                                      ]));
                              }))),
                ])));
      })),
      Container(
          decoration: BoxDecoration(
              color: c.surface, border: Border(top: BorderSide(color: line))),
          child: Row(children: [
            Flexible(
                fit: FlexFit.tight,
                child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    heightFactor: 1,
                    child: TextButton.icon(
                        onPressed: busy || grid.count >= 100
                            ? null
                            : () async {
                                await widget.onAdd(grid.count + 1);
                                if (mounted)
                                  WidgetsBinding.instance
                                      .addPostFrameCallback((_) {
                                    if (vertical.hasClients)
                                      vertical.animateTo(
                                          vertical.position.maxScrollExtent,
                                          duration:
                                              const Duration(milliseconds: 300),
                                          curve: Curves.easeOut);
                                  });
                              },
                        icon: const Icon(Icons.add),
                        label: const FittedBox(
                            fit: BoxFit.scaleDown, child: Text('نوبت جدید'))))),
            if (wide && widget.onAdvisor != null)
              TextButton.icon(
                  icon: const Icon(Icons.support_agent, size: 18),
                  onPressed: widget.onAdvisor,
                  label: const Text('برنامهٔ مشاور')),
            if (wide && scale < 1.2)
              TextButton(
                  onPressed: () => widget.onDay(
                      dayKey(first) == dayKey(weekStart(DateTime.now()))
                          ? DateTime.now()
                          : first),
                  child: const Text('برنامهٔ زنده')),
            IconButton(
                tooltip: 'نمای کامل هفته',
                icon: Icon(overview ? Icons.zoom_in : Icons.zoom_out_map),
                onPressed: () => setState(() => overview = !overview)),
            TextButton(
                onPressed: () => widget.onDay(DateTime.now()),
                child: const Text('امروز'))
          ])),
    ]));
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.row, required this.mini});
  final LiveRow row;
  final bool mini;
  @override
  Widget build(BuildContext context) {
    final r = row, theme = Theme.of(context), c = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final state = r.state;
    final (accent, bg, icon) = switch (state) {
      LessonState.done => (
          dark ? const Color(0xff70eba1) : const Color(0xff08723c),
          const Color(0xffdff7e9),
          Icons.check_circle
        ),
      LessonState.overdue => (
          dark ? const Color(0xffffa7a5) : const Color(0xffae2433),
          const Color(0xffffe8e9),
          Icons.error_outline
        ),
      LessonState.partial => (
          dark ? const Color(0xffffbf78) : const Color(0xff944606),
          const Color(0xfffff1dc),
          Icons.timelapse
        ),
      LessonState.free => (
          c.onSurfaceVariant,
          c.surfaceContainerHighest,
          Icons.history
        ),
      LessonState.upcoming => (
          dark ? const Color(0xff96caff) : const Color(0xff1358a0),
          const Color(0xffeaf3ff),
          Icons.schedule
        ),
    };
    Widget label(String value, double size,
            {bool bold = false, Color? color, TextDirection? dir}) =>
        Text(fa(value),
            maxLines: 1,
            textDirection: dir,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                height: 1.26,
                fontSize: size,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                color: color ?? c.onSurface));

    return Semantics(
        label: fa(
            '${r.source} · ${r.title} · ${r.summary} · ${r.studied} از ${r.minutes} دقیقه، ${r.solved} از ${r.tests} تست، ${r.answered} از ${r.written} تشریحی'),
        child: DecoratedBox(
            decoration: BoxDecoration(
                color: dark
                    ? Color.alphaBlend(accent.withValues(alpha: .13), c.surface)
                    : bg,
                borderRadius: BorderRadius.circular(9),
                border: BorderDirectional(
                    start: BorderSide(color: accent, width: 2.5))),
            child: Padding(
                padding:
                    EdgeInsets.symmetric(vertical: 5, horizontal: mini ? 2 : 6),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (!mini)
                        Row(children: [
                          Expanded(
                              child: label(
                                  r.free ? r.status : liveTime(r), 11.5,
                                  color: accent,
                                  dir: r.start == null
                                      ? null
                                      : TextDirection.ltr)),
                          if (!r.free)
                            Icon(r.advisor?Icons.support_agent:Icons.person_outline, semanticLabel:r.source,size:14,color:accent)
                        ]),
                      label(r.archived ? 'سابقهٔ مطالعه' : r.subject,
                          mini ? 10 : 13.5,
                          bold: true),
                      if (!mini && !r.archived && r.topic.isNotEmpty)
                        label(r.topic, 12, color: c.onSurfaceVariant),
                      if (!mini) ...[
                        for (final value in PlanTotals([r]).labels)
                          FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: label(value, 12)),
                      ],
                      FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Row(children: [
                            if(r.hasFeedback)Icon(Icons.comment_rounded,size:14,color:accent,semanticLabel:'بازخورد مشاور'),
                            Icon(icon, size: mini ? 13 : 15, color: accent),
                            const SizedBox(width: 3),
                            label(mini && !r.free ? '${r.percent}٪' : r.summary,
                                mini ? 10 : 11.5,
                                color: accent, bold: true)
                          ])),
                      if (!r.free)
                        LinearProgressIndicator(
                            minHeight: 3,
                            value: r.fraction,
                            borderRadius: BorderRadius.circular(4),
                            color: accent,
                            backgroundColor: accent.withValues(alpha: .13))
                    ]))));
  }
}

class _LessonEditor extends StatefulWidget {
  final bool feedback;
  const _LessonEditor(
      {required this.grid,
      required this.day,
      required this.position,
      required this.feedback,
      required this.original,
      required this.copy,
      required this.moving});
  final int day, position;
  final WeekMatrix grid;
  final LiveRow? original, copy;
  final bool moving;
  @override
  State<_LessonEditor> createState() => _LessonEditorState();
}

class _LessonEditorState extends State<_LessonEditor> {
  late final LiveRow? seed = widget.original ?? widget.copy;
  late final subject = TextEditingController(text: seed?.subject ?? '');
  late final topic = TextEditingController(text: seed?.topic ?? '');
  late final notes = TextEditingController(text: seed?.description ?? '');
  late final duration = TextEditingController(text: fa(seed?.minutes ?? 45));
  late final tests = TextEditingController(text: fa(seed?.tests ?? 0));
  late final written = TextEditingController(text: fa(seed?.written ?? 0));
  late int? from = seed?.start;
  late final repeats = <int>{widget.day};
  String? error;
  int parse(TextEditingController t) =>
      int.tryParse(latinDigits(t.text.trim())) ?? -1;
  @override
  void dispose() {
    for (final t in [subject, topic, notes, duration, tests, written]) {
      t.dispose();
    }
    super.dispose();
  }

  void submit() {
    final length = parse(duration);
    final test = parse(tests), count = parse(written);
    String? warning;
    if (subject.text.trim().isEmpty)
      warning = 'نام درس را وارد کن.';
    else if (length < 1 || length > 600)
      warning = 'مدت را بین ۱ تا ۶۰۰ دقیقه وارد کن.';
    else if (test < 0 || test > 1000 || count < 0 || count > 1000)
      warning = 'تعداد را بین ۰ تا ۱۰۰۰ وارد کن.';
    if (warning != null) {
      setState(() => error = warning);
      return;
    }
    final WeekChange result = (
      original: widget.moving ? widget.copy : widget.original,
      values: <String, dynamic>{
        'title': subject.text.trim(),
        'topic': topic.text.trim(),
        'description': notes.text.trim(),
        'startMinute': from,
        'plannedMinutes': length,
        'plannedTests': test,
        'plannedWritten': count
      },
      days: repeats,
      position: widget.position,
      moving: widget.moving
    );
    Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.original;
    final canEdit = r == null || r.task != null;
    final today = r?.day == dayKey(DateTime.now());
    final date = widget.grid.dates[widget.day];
    Widget field(String name, TextEditingController t,
            {bool number = false, int max = 100}) =>
        TextField(
            key: ValueKey(name),
            controller: t,
            readOnly: !canEdit,
            keyboardType: number ? TextInputType.number : TextInputType.text,
            maxLength: number ? 4 : max,
            decoration: InputDecoration(
                labelText: name,
                counterText: '',
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 14)),
            onChanged:
                t == duration ? (_) => setState(() => error = null) : null);
    Widget line(List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 13),
        child: Row(children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const SizedBox(width: 9),
            Expanded(child: child)
          ]
        ]));
    return SafeArea(
        child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
                17, 0, 17, MediaQuery.viewInsetsOf(context).bottom + 14),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                      '${dayNames[date.weekday - 1]} · ${planDate(date)} · نوبت ${fa(widget.position + 1)}',
                      style: Theme.of(context).textTheme.titleMedium),
                  if (r != null) ...[
                    Text(fa(
                        '${r.source} · ${r.status} · ${r.studied} از ${r.minutes} دقیقه، ${r.solved} از ${r.tests} تست، ${r.answered} از ${r.written} تشریحی')),
                    if (r.missingTime) const Text('زمان ثبت نشده'),
                    if (!r.free && !today)
                      Text(r.day.compareTo(dayKey(DateTime.now())) > 0
                          ? 'شروع و ثبت عملکرد در روز تعیین‌شده فعال می‌شود.'
                          : 'این نوبت در تاریخچه است.'),
                    Wrap(spacing: 6, children: [
                      if (today && !r.free) ...[
                        FilledButton.tonal(
                            onPressed: () => Navigator.pop(context, 'focus'),
                            child: const Text('شروع مطالعه')),
                        FilledButton(
                            onPressed: () => Navigator.pop(context, 'report'),
                            child: const Text('ثبت مطالعه'))
                      ],
                      if (widget.feedback)
                        TextButton.icon(
                            icon: const Icon(Icons.comment_outlined),
                            label: const Text('بازخورد مشاور'),
                            onPressed: () =>
                                Navigator.pop(context, 'feedback')),
                      if (!r.archived)
                        TextButton.icon(
                            icon: const Icon(Icons.copy_rounded),
                            onPressed: () => Navigator.pop(context, 'copy'),
                            label: const Text('کپی')),
                      if (canEdit)
                        TextButton.icon(
                            icon: const Icon(Icons.open_with_rounded),
                            onPressed: () => Navigator.pop(context, 'move'),
                            label: const Text('جابه‌جایی')),
                    ])
                  ],
                  const SizedBox(height: 14),
                  line([field('درس', subject, max: 80), field('مبحث', topic)]),
                  LessonTime(
                      start: from,
                      minutes: parse(duration),
                      onChanged: !canEdit
                          ? null
                          : (value, length) => setState(() {
                                from = value;
                                if (length >= 0) duration.text = fa(length);
                                error = null;
                              })),
                  line([field('دقیقه', duration, number: true)]),
                  line([
                    field('تعداد تست', tests, number: true),
                    field('تشریحی', written, number: true)
                  ]),
                  field('توضیحات', notes, max: 240),
                  if (canEdit && !widget.moving) ...[
                    const SizedBox(height: 8),
                    const Text('تکرار در همین نوبت'),
                    Wrap(spacing: 4, children: [
                      for (final (d, day) in widget.grid.dates.indexed)
                        FilterChip(
                            label: Text(dayNames[day.weekday - 1]),
                            showCheckmark: false,
                            selected: repeats.contains(d),
                            onSelected: d == widget.day ||
                                    widget.grid.at(d, widget.position) != null
                                ? null
                                : (v) => setState(() {
                                      if (v) {
                                        repeats.add(d);
                                      } else {
                                        repeats.remove(d);
                                      }
                                    }))
                    ])
                  ],
                  if (error != null)
                    Text(error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  const SizedBox(height: 8),
                  if (canEdit)
                    FilledButton(
                        onPressed: submit,
                        child: Text(widget.moving
                            ? 'انتقال به این خانه'
                            : 'ذخیره در جدول')),
                  if (r?.task != null)
                    TextButton.icon(
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('حذف از برنامه'),
                        onPressed: () async {
                          final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => Directionality(
                                  textDirection: TextDirection.rtl,
                                  child: AlertDialog(
                                      title: const Text('این نوبت حذف شود؟'),
                                      content: const Text(
                                          'گزارش‌های مطالعه باقی می‌مانند.'),
                                      actions: [
                                        TextButton(
                                            onPressed: () =>
                                                Navigator.pop(ctx, false),
                                            child: const Text('لغو')),
                                        FilledButton(
                                            onPressed: () =>
                                                Navigator.pop(ctx, true),
                                            child: const Text('حذف'))
                                      ])));
                          if (confirmed == true && context.mounted) {
                            final WeekChange deletion = (
                              original: r,
                              values: <String, dynamic>{},
                              days: <int>{},
                              position: widget.position,
                              moving: false
                            );
                            Navigator.pop(context, deletion);
                          }
                        }),
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('بستن'))
                ])));
  }
}
