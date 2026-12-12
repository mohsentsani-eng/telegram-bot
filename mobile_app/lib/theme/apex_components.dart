import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

final persianNumber = TextInputFormatter.withFunction(
    (_, value) => value.copyWith(text: fa(value.text)));

String fa(Object? value) => value.toString().replaceAllMapped(
      RegExp('[0-9٠-٩]'),
      (digit) => '۰۱۲۳۴۵۶۷۸۹'[digit[0]!.codeUnitAt(0) & 15],
    );

String latinDigits(String input) =>
    input.replaceAllMapped(RegExp(r'[۰-۹٠-٩]'), (m) {
      final digit = m[0]!.codeUnitAt(0);
      return (digit >= 0x06f0 ? digit - 0x06f0 : digit - 0x0660).toString();
    });

class ApexSection extends StatelessWidget {
  const ApexSection(this.title, {super.key, this.detail});
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
                header: true,
                child:
                    Text(title, style: Theme.of(context).textTheme.titleLarge)),
            if (detail != null)
              Text(detail!,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
        ),
      );
}

// Match the lesson inside titles such as «مرور علوم» and «تست فیزیک».
enum Lesson {
  math('ریاضی|هندسه|حسابان|جبر|معادله|آمار|گسسته', 0xFF2465CA,
      Icons.calculate_rounded),
  physics('فیزیک', 0xFF087CA3, Icons.bolt_rounded),
  chemistry('شیمی', 0xFFBB551C, Icons.science_outlined),
  biology('زیست', 0xFF247E39, Icons.eco_rounded),
  science('علوم|آزمایشگاه', 0xFF008475, Icons.biotech_rounded),
  persian('فارسی|ادبیات|نگارش|املا', 0xFFB34347, Icons.edit_rounded),
  english('انگلیسی|زبان', 0xFF235797, Icons.translate_rounded),
  arabic('عربی', 0xFF896217, Icons.menu_book_rounded),
  social('اجتماعی|تاریخ|جامعه|جغرافیا|زمین', 0xFF086C7A, Icons.public_rounded),
  philosophy('فلسفه|منطق|روان', 0xFF4367AC, Icons.psychology_outlined),
  religion('دینی|قرآن|دین|معارف', 0xFF007059, Icons.auto_stories_rounded),
  art('هنر', 0xFFAC4715, Icons.palette_outlined),
  other('', 0xFF456579, Icons.bookmark_outline_rounded);

  const Lesson(this.names, this.rgb, this.icon);
  final String names;
  final int rgb;
  final IconData icon;
  static Lesson of(String subject) {
    final text = subject.replaceAll('ي', 'ی');
    return values
        .firstWhere((item) => item.names.split('|').any(text.contains));
  }

  Color ink(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? Color.lerp(Color(rgb), Colors.white, .53)!
          : Color(rgb);
  Color paper(BuildContext context) => Color.alphaBlend(
      ink(context).withValues(alpha: .085),
      Theme.of(context).colorScheme.surface);
}

class SubjectMark extends StatelessWidget {
  const SubjectMark(this.subject, {super.key});
  final String subject;
  @override
  Widget build(BuildContext context) {
    final lesson = Lesson.of(subject);
    final ink = lesson.ink(context);
    return ExcludeSemantics(
        child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(15),
                gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      ink.withValues(alpha: .06),
                      ink.withValues(alpha: .23)
                    ])),
            child: CustomPaint(
                painter: _Emblem(lesson, ink),
                child: [
                  Lesson.math,
                  Lesson.physics,
                  Lesson.science,
                  Lesson.chemistry
                ].contains(lesson)
                    ? null
                    : Icon(lesson.icon, color: ink))));
  }
}

class _Emblem extends CustomPainter {
  const _Emblem(this.lesson, this.ink);
  final Lesson lesson;
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = ink;
    final dot = Paint()..color = ink;
    switch (lesson) {
      case Lesson.math:
        canvas.drawPath(
            Path()
              ..moveTo(10, 33)
              ..lineTo(23, 10)
              ..lineTo(34, 33)
              ..close()
              ..moveTo(16, 23)
              ..lineTo(29, 23)
              ..lineTo(22, 33)
              ..close(),
            pen);
        canvas.drawCircle(const Offset(23, 10), 2.7, dot);
      case Lesson.physics:
      case Lesson.science:
        canvas.save();
        canvas.translate(22, 22);
        for (int i = 0; i < 3; i++) {
          canvas.drawOval(
              const Rect.fromLTRB(-14, -5, 14, 5), pen..strokeWidth = 1.6);
          canvas.rotate(1.0472);
        }
        canvas.drawCircle(Offset.zero, 2.7, dot);
        canvas.restore();
      case Lesson.chemistry:
        canvas.drawPath(
            Path()
              ..moveTo(16, 10)
              ..lineTo(28, 10)
              ..moveTo(19, 10)
              ..lineTo(19, 19)
              ..lineTo(11, 31)
              ..quadraticBezierTo(10, 34, 14, 34)
              ..lineTo(30, 34)
              ..quadraticBezierTo(34, 34, 33, 31)
              ..lineTo(25, 19)
              ..lineTo(25, 10)
              ..moveTo(15, 25)
              ..quadraticBezierTo(22, 21, 29, 25),
            pen);
        canvas.drawCircle(const Offset(21, 29), 1.6, dot);
        canvas.drawCircle(const Offset(30, 16), 2, dot);
      default:
        break;
    }
  }

  @override
  bool shouldRepaint(_Emblem old) => lesson != old.lesson || ink != old.ink;
}

class MinuteChoices extends StatelessWidget {
  const MinuteChoices({super.key, required this.onSelect, this.selected});
  final ValueChanged<int> onSelect;
  final int? selected;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) {
        final colors = Theme.of(context).colorScheme;
        final columns =
            (box.maxWidth / (MediaQuery.textScalerOf(context).scale(13) * 5.8))
                .floor();
        final count = columns >= 4
            ? 4
            : columns >= 2
                ? 2
                : 1;
        return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Wrap(spacing: 6, runSpacing: 4, children: [
              for (final value in [15, 25, 45, 60])
                SizedBox(
                    width: (box.maxWidth - 6 * (count - 1)) / count,
                    child: Semantics(
                        selected: selected == value,
                        child: TextButton(
                            style: TextButton.styleFrom(
                                backgroundColor: selected == value
                                    ? colors.secondaryContainer
                                    : colors.surfaceContainerLow,
                                foregroundColor: selected == value
                                    ? colors.onSecondaryContainer
                                    : colors.onSurfaceVariant,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 3, vertical: 7),
                                minimumSize: const Size(0, 44),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(13),
                                    side: selected == value
                                        ? BorderSide(color: colors.secondary)
                                        : BorderSide.none)),
                            onPressed: () => onSelect(value),
                            child: Text('${fa(value)} دقیقه',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 13))))),
            ]));
      });
}
