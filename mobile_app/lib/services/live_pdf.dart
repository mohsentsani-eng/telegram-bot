import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:shamsi_date/shamsi_date.dart';
import '../theme/apex_components.dart' show fa;
import '../theme/day_timeline.dart' show clockLabel;
import 'live_plan.dart';

String planDate(DateTime date) {
  final j = Jalali.fromDateTime(date);
  return fa('${j.day} ${j.formatter.mN} ${j.year}');
}

String liveTime(LiveRow r) {
  final start = r.start;
  if (start == null) return 'بدون ساعت';
  if (r.minutes == 0) return clockLabel(start);
  return '${clockLabel(start)} – ${clockLabel(start + r.minutes)}${start + r.minutes >= 1440 ? ' (+۱)' : ''}';
}

/// Include only academic fields. Deliberately omit names, private notes and wellness data.
Future<Uint8List> planPdf(Map<DateTime, List<LiveRow>> days,
    {int minimum = 4}) async {
  final regular =
      pw.Font.ttf(await rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'));
  final bold =
      pw.Font.ttf(await rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf'));
  final doc = pw.Document(title: 'Apex Live Plan', author: 'Apex360');
  const navy = PdfColor.fromInt(0xff133855),
      teal = PdfColor.fromInt(0xff00786c),
      blue = PdfColor.fromInt(0xff1460b5),
      frost = PdfColor.fromInt(0xffeef6fd);
  final all = days.values.expand((d) => d);
  int sum(int Function(LiveRow) value) => all.fold(0, (a, r) => a + value(r));
  pw.Widget label(String value,
          {bool strong = false,
          bool ltr = false,
          double size = 10,
          PdfColor ink = navy}) =>
      pw.Text(value,
          textDirection: ltr ? pw.TextDirection.ltr : pw.TextDirection.rtl,
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(
              font: strong ? bold : regular, fontSize: size, color: ink));
  pw.Widget cell(String value,
          {bool header = false, bool ltr = false, PdfColor? ink}) =>
      pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 3),
          child: pw.Center(
              child: label(value,
                  strong: header,
                  ltr: ltr,
                  ink: ink ?? (header ? PdfColors.white : navy))));
  String pair(int actual, int goal) => fa('$actual / $goal');
  if (days.length == 7) {
    final totals=PlanTotals(all);
    final week = WeekMatrix(days, minimum: minimum);
    final dates = week.dates;
    final page = PdfPageFormat.a4.landscape;
    const orange = PdfColor.fromInt(0xff9f4b00);
    final table = <pw.TableRow>[
      pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(color: navy),
          children: [
            for (final d in dates.reversed)
              cell(
                  '${dayNames[d.weekday - 1]}  ${fa(Jalali.fromDateTime(d).day)}',
                  header: true)
          ])
    ];
    pw.Widget block(LiveRow? r) {
      if (r == null) return pw.SizedBox(height: 91);
      final (ink,bg)=switch(r.state){
        LessonState.done=>(const PdfColor.fromInt(0xff08723c),const PdfColor.fromInt(0xffe6f9ee)),
        LessonState.partial=>(orange,const PdfColor.fromInt(0xfffff2e3)),
        LessonState.overdue=>(const PdfColor.fromInt(0xffae2433),const PdfColor.fromInt(0xffffe8e9)),
        LessonState.free=>(navy,PdfColors.grey100),
        LessonState.upcoming=>(blue,frost),
      };
      return pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 5),
          color: bg,
          child: pw.Column(children: [
            label(liveTime(r),
                size: 9, ltr: r.start != null, strong: true, ink: ink),
            label(r.archived?'سابقهٔ مطالعه':fa(r.title), strong: true, size: 9),
            label(fa('${r.studied} از ${r.minutes} دقیقه'), size: 9),
            label(fa('${r.solved} از ${r.tests} تست'), size: 9),
            label(fa('${r.answered} از ${r.written} تشریحی'), size: 9),
            label(fa('${r.source} · ${r.summary}'), size: 8, strong: true, ink: ink)
          ]));
    }

    for (var i = 0; i < week.count; i++) {
      table.add(pw.TableRow(
          children: [for (int d = 6; d >= 0; d--) block(week.at(d, i))]));
    }
    table.add(pw.TableRow(
        decoration: const pw.BoxDecoration(color: frost),
        children: [
          for (final col in week.columns.reversed)
            pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 4),
                child: pw.Column(children: [
                  label('جمع روز', size: 9, ink: teal, strong: true),
                  for (final v in PlanTotals(col.values).labels)
                    label(fa(v), size: 9, strong: true)
                ]))
        ]));
    doc.addPage(pw.MultiPage(
        pageFormat: page,
        margin: const pw.EdgeInsets.all(24),
        maxPages: week.count + 5,
        header: (_) => pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 10),
            child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  label('Apex360',
                      size: 18, ltr: true, strong: true, ink: teal),
                  label(
                      fa('جمع هفته · ${sum((r) => r.studied)} از ${sum((r) => r.minutes)} دقیقه   ·   ${sum((r) => r.solved)} از ${sum((r) => r.tests)} تست   ·   ${sum((r) => r.answered)} از ${sum((r) => r.written)} تشریحی'),
                      size: 10),
                  label(
                      'برنامه هفتگی    ${planDate(dates.first)} تا ${planDate(dates.last)}',
                      strong: true,
                      size: 12)
                ])),
        footer: (ctx) => pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  label(fa('${ctx.pageNumber} / ${ctx.pagesCount}'), ltr: true),
                  label(fa('تکلیف کامل ${totals.completedCount} از ${totals.plannedCount} · ${totals.breakdown}'),size:9),
                  label('فراتر از مطالعه، به سوی رشد', ink: teal)
                ]),
        build: (_) => [
              pw.Table(
                  border: pw.TableBorder.all(
                      width: .55, color: const PdfColor.fromInt(0xffc7dae7)),
                  defaultColumnWidth: const pw.FlexColumnWidth(),
                  children: table)
            ]));
    return doc.save();
  }
  final table = <pw.TableRow>[
    pw.TableRow(
        repeat: true,
        decoration: const pw.BoxDecoration(color: navy),
        children: [
          for (final title in [
            'وضعیت',
            'تشریحی',
            'تست',
            'دقیقه',
            'درس و مبحث',
            'ساعت',
            'منبع'
          ])
            cell(title, header: true)
        ]),
  ];
  for (final entry in days.entries) {
    final day = entry.key;
    var index = 0;
    for (final r in entry.value) {
      table.add(pw.TableRow(
          decoration: pw.BoxDecoration(
              color: index++ % 2 == 0 ? frost : PdfColors.white),
          children: [
            cell(fa(r.summary), ink: r.complete ? teal : blue),
            cell(pair(r.answered, r.written), ltr: true),
            cell(pair(r.solved, r.tests), ltr: true),
            cell(pair(r.studied, r.minutes), ltr: true),
            cell(r.title),
            cell(liveTime(r), ltr: r.start != null),
            cell(
                '${dayNames[day.weekday - 1]}\n${fa(Jalali.fromDateTime(day).day)} · ${r.source}')
          ]));
    }
    if (entry.value.isEmpty) {
      table.add(pw.TableRow(children: [
        for (final v in [
          '',
          '',
          '',
          '',
          'بدون فعالیت',
          '',
          '${dayNames[day.weekday - 1]}\n${fa(Jalali.fromDateTime(day).day)}'
        ])
          cell(v)
      ]));
    }
  }
  doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      maxPages: table.length + 3,
      header: (_) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 12),
          child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                label('Apex360', ltr: true, size: 19, strong: true, ink: teal),
                label(
                    days.length > 1
                        ? 'برنامه زنده هفتگی'
                        : 'برنامه زنده روزانه',
                    size: 17,
                    strong: true)
              ])),
      footer: (c) => pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                label(fa('${c.pageNumber} / ${c.pagesCount}'), ltr: true),
                label('فراتر از مطالعه، به سوی رشد', ink: teal)
              ]),
      build: (_) => [
            pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
              label(
                  [
                    planDate(days.keys.first),
                    if (days.length > 1) planDate(days.keys.last)
                  ].join(' تا '),
                  strong: true,
                  size: 12),
            ]),
            pw.SizedBox(height: 8),
            pw.Container(
                padding: const pw.EdgeInsets.all(10),
                color: frost,
                child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      for (final v in [
                        (
                          'تشریحی',
                          sum((r) => r.answered),
                          sum((r) => r.written)
                        ),
                        ('تست', sum((r) => r.solved), sum((r) => r.tests)),
                        ('دقیقه', sum((r) => r.studied), sum((r) => r.minutes))
                      ])
                        pw.Row(children: [
                          label(pair(v.$2, v.$3),
                              strong: true, ink: teal, ltr: true, size: 13),
                          pw.SizedBox(width: 5),
                          label(v.$1)
                        ]),
                      label('عملکرد از هدف', strong: true)
                    ])),
            pw.SizedBox(height: 10),
            pw.Table(
                columnWidths: {
                  for (final (i, n) in [66, 55, 50, 59, 139, 92, 72].indexed)
                    i: pw.FlexColumnWidth(n.toDouble())
                },
                defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
                children: table),
          ]));
  return doc.save();
}
