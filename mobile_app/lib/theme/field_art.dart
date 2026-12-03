import 'dart:math' as math;

import 'package:flutter/material.dart';

enum FieldIcon {
  brand,
  home,
  plan,
  map,
  report,
  account,
  book,
  chat,
  timer,
  heart,
  medal,
  chest,
  pause
}

class FieldMark extends StatelessWidget {
  const FieldMark(this.icon, {super.key, this.size = 46, this.quiet = false});

  final FieldIcon icon;
  final double size;
  final bool quiet;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: CustomPaint(
          size: Size.square(size),
          painter: _FieldMarkPainter(icon,
              quiet ? Theme.of(context).colorScheme.onSurfaceVariant : null),
        ),
      );
}

class _FieldMarkPainter extends CustomPainter {
  const _FieldMarkPainter(this.icon, this.ink);
  final FieldIcon icon;
  final Color? ink;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48, size.height / 48);
    final (light, deep) = switch (icon) {
      FieldIcon.plan || FieldIcon.medal || FieldIcon.chest => (
          const Color(0xffffb54f),
          const Color(0xffbf4e13)
        ),
      FieldIcon.map || FieldIcon.timer || FieldIcon.pause => (
          const Color(0xff52e9b5),
          const Color(0xff007558)
        ),
      FieldIcon.heart || FieldIcon.chat || FieldIcon.book => (
          const Color(0xff52e6ea),
          const Color(0xff007587)
        ),
      _ => (const Color(0xff70bcff), const Color(0xff1859b4)),
    };
    final shade = ink ?? deep;
    final glow = ink == null ? light : Color.lerp(ink, Colors.white, .4)!;
    final white =
        ink == null ? const Color(0xfffaffff) : const Color(0xfff4f9fb);
    Path polygon(List<Offset> points) => Path()..addPolygon(points, true);
    void tile(Path shape, {Color? top, Color? bottom, bool raised = true}) {
      if (raised) {
        canvas.drawPath(
            shape.shift(const Offset(0, 3)), Paint()..color = shade);
      }
      canvas.drawPath(
          shape,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [top ?? glow, bottom ?? shade],
            ).createShader(shape.getBounds()));
      canvas.drawPath(
          shape,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = .7
            ..color = Colors.white.withValues(alpha: .6));
    }

    Path box(double l, double t, double w, double h, [double r = 4]) => Path()
      ..addRRect(RRect.fromRectAndRadius(
          Rect.fromLTWH(l, t, w, h), Radius.circular(r)));
    void line(List<Offset> points, [double width = 2.4, Color? color]) {
      final path = Path()..addPolygon(points, false);
      canvas.drawPath(
          path,
          Paint()
            ..color = color ?? white
            ..strokeWidth = width
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..style = PaintingStyle.stroke);
    }

    switch (icon) {
      case FieldIcon.brand:
        tile(polygon(const [
          Offset(4, 33),
          Offset(20, 7),
          Offset(27, 7),
          Offset(44, 33),
          Offset(37, 39),
          Offset(24, 19),
          Offset(11, 39),
        ]));
        final orbit = Path()
          ..moveTo(3, 35)
          ..quadraticBezierTo(20, 26, 42, 19);
        canvas.drawPath(
            orbit,
            Paint()
              ..color = const Color(0xff32d9a8)
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = 3.2);
        canvas.drawCircle(const Offset(42, 19), 2.8,
            Paint()..color = const Color(0xff42e7b5));
      case FieldIcon.home:
        tile(polygon(const [
          Offset(4, 22),
          Offset(24, 6),
          Offset(44, 22),
          Offset(39, 27),
          Offset(37, 25),
          Offset(37, 39),
          Offset(11, 39),
          Offset(11, 25),
          Offset(9, 27)
        ]));
        tile(box(19, 24, 10, 15, 2), top: white, bottom: glow, raised: false);
        line(const [Offset(14, 21), Offset(24, 13), Offset(33, 20)], 1.8);
      case FieldIcon.plan:
        tile(box(7, 11, 34, 28, 6));
        tile(box(10, 20, 28, 16, 3),
            top: white, bottom: const Color(0xffffe7c1), raised: false);
        for (final x in [16.0, 32.0]) {
          line([Offset(x, 8), Offset(x, 15)], 3.5);
        }
        line(
            const [Offset(18, 27), Offset(22, 31), Offset(30, 24)], 2.4, shade);
      case FieldIcon.map:
        tile(polygon(const [
          Offset(5, 15),
          Offset(16, 9),
          Offset(30, 15),
          Offset(43, 9),
          Offset(43, 35),
          Offset(30, 41),
          Offset(16, 35),
          Offset(5, 41)
        ]));
        canvas.drawPath(
            polygon(const [
              Offset(16, 9),
              Offset(30, 15),
              Offset(30, 41),
              Offset(16, 35)
            ]),
            Paint()..color = shade.withValues(alpha: .24));
        line(const [
          Offset(12, 30),
          Offset(20, 21),
          Offset(28, 29),
          Offset(36, 20)
        ]);
        canvas.drawCircle(const Offset(36, 20), 3.3, Paint()..color = white);
      case FieldIcon.report:
        tile(box(10, 7, 28, 34, 6));
        line(const [Offset(17, 15), Offset(27, 15)], 2);
        for (final (x, y) in [(17.0, 28.0), (24.0, 24.0), (31.0, 20.0)]) {
          line([Offset(x, 34), Offset(x, y)], 3.6);
        }
      case FieldIcon.account:
        tile(box(5, 8, 38, 31, 8));
        canvas.drawCircle(const Offset(24, 19), 5, Paint()..color = white);
        canvas.drawPath(
            Path()
              ..moveTo(13, 33)
              ..quadraticBezierTo(14, 25, 24, 25)
              ..quadraticBezierTo(34, 25, 35, 33)
              ..close(),
            Paint()..color = white);
      case FieldIcon.book:
        tile(Path()
          ..moveTo(5, 11)
          ..quadraticBezierTo(15, 7, 24, 14)
          ..quadraticBezierTo(33, 7, 43, 11)
          ..lineTo(43, 35)
          ..quadraticBezierTo(32, 32, 24, 39)
          ..quadraticBezierTo(15, 32, 5, 35)
          ..close());
        line(const [Offset(24, 17), Offset(24, 34)], 1.8);
        for (final y in [19.0, 25.0]) {
          line([Offset(11, y), Offset(18, y + 1)], 2);
          line([Offset(30, y + 1), Offset(37, y)], 2);
        }
      case FieldIcon.chat:
        tile(box(13, 15, 30, 22, 7));
        tile(
            Path()
              ..moveTo(11, 8)
              ..lineTo(30, 8)
              ..quadraticBezierTo(37, 8, 37, 15)
              ..lineTo(37, 24)
              ..quadraticBezierTo(37, 30, 30, 30)
              ..lineTo(15, 30)
              ..lineTo(8, 36)
              ..lineTo(8, 28)
              ..quadraticBezierTo(4, 27, 4, 22)
              ..lineTo(4, 15)
              ..quadraticBezierTo(4, 8, 11, 8)
              ..close(),
            top: white,
            bottom: glow);
        for (final x in [13.5, 20.5, 27.5]) {
          canvas.drawCircle(Offset(x, 19), 1.8, Paint()..color = shade);
        }
      case FieldIcon.timer:
        tile(box(19, 5, 10, 7, 2), top: white);
        tile(Path()..addOval(const Rect.fromLTWH(8, 11, 32, 32)));
        canvas.drawCircle(const Offset(24, 26), 11, Paint()..color = white);
        line(
            const [Offset(24, 20), Offset(24, 26), Offset(29, 28)], 2.5, shade);
      case FieldIcon.heart:
        tile(Path()
          ..moveTo(24, 38)
          ..cubicTo(18, 34, 2, 24, 6, 15)
          ..cubicTo(9, 7, 19, 7, 24, 14)
          ..cubicTo(30, 6, 40, 8, 43, 16)
          ..cubicTo(47, 25, 30, 35, 24, 38)
          ..close());
        line(const [
          Offset(12, 22),
          Offset(18, 22),
          Offset(21, 17),
          Offset(25, 27),
          Offset(29, 22),
          Offset(35, 22)
        ], 1.8);
      case FieldIcon.medal:
        tile(
            polygon(const [
              Offset(11, 5),
              Offset(20, 5),
              Offset(24, 15),
              Offset(29, 5),
              Offset(38, 5),
              Offset(29, 26),
              Offset(20, 26)
            ]),
            top: const Color(0xff77c7ff),
            bottom: const Color(0xff2460ad));
        tile(Path()..addOval(const Rect.fromLTWH(9, 15, 30, 28)));
        canvas.drawCircle(const Offset(24, 29), 9, Paint()..color = white);
        canvas.drawPath(
            fieldStar(const Offset(24, 29), 6.4), Paint()..color = shade);
      case FieldIcon.chest:
        tile(box(5, 16, 38, 22, 5));
        tile(box(5, 10, 38, 14, 5), top: const Color(0xffffe8a7));
        tile(box(20, 19, 8, 10, 2), top: white, bottom: glow, raised: false);
      case FieldIcon.pause:
        tile(Path()
          ..moveTo(11, 38)
          ..cubicTo(6, 17, 18, 7, 39, 8)
          ..cubicTo(41, 28, 30, 40, 11, 38)
          ..close());
        line(const [Offset(10, 40), Offset(20, 28), Offset(32, 16)], 2);
        line(const [Offset(15, 24), Offset(20, 29), Offset(30, 29)], 1.8);
    }
  }

  @override
  bool shouldRepaint(_FieldMarkPainter old) =>
      old.icon != icon || old.ink != ink;
}

Path fieldStar(Offset center, double radius, {int points = 4}) {
  return Path()
    ..addPolygon([
      for (var index = 0; index < points * 2; index++)
        center +
            Offset.fromDirection(index * math.pi / points - math.pi / 2,
                radius * (index.isEven ? 1 : .38)),
    ], true);
}
