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
Future<Uint8List> planPdf(Map<DateTime, List<LiveRow>> days) async {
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
            cell(r.status, ink: r.complete ? teal : blue),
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
