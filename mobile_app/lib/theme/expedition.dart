import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'apex_motion.dart';

/// Coordinates are shared by the illustrated trail and its tap targets.
const trailStops = [Offset(.77, .74), Offset(.43, .52), Offset(.23, .23)];

Path _expeditionRoute() => Path()
  ..moveTo(277, 200)
  ..cubicTo(218, 218, 248, 139, 155, 140)
  ..cubicTo(96, 139, 150, 81, 83, 62);

class ExpeditionMap extends StatelessWidget {
  const ExpeditionMap(
      {super.key, required this.completed, required this.onVisit});
  final List<bool> completed;
  final ValueChanged<int> onVisit;
  static const names = ['اردوگاه', 'رصدخانه', 'قله'];
  static const hints = ['ثبت یک فعالیت', '۲۵ دقیقه تمرکز', 'ثبت تمرین یا تست'];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return ClipRRect(
      borderRadius: BorderRadius.circular(25),
      child: LayoutBuilder(builder: (context, box) {
        final height = 270.0 * scale.clamp(1, 1.7);
        return SizedBox(
            height: height,
            child: Stack(children: [
              Positioned.fill(
                  child: RepaintBoundary(
                child: CustomPaint(painter: _Cartographer(dark)),
              )),
              Positioned.fill(
                child: IgnorePointer(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(
                        begin: 0,
                        end: completed.where((step) => step).length /
                            trailStops.length),
                    duration: motionDuration(context, 630),
                    curve: Curves.easeInOutCubic,
                    builder: (_, progress, __) =>
                        CustomPaint(painter: _RouteLight(progress)),
                  ),
                ),
              ),
              for (final (i, p) in trailStops.indexed)
                Positioned(
                    left: p.dx * box.maxWidth - box.maxWidth * .19,
                    top: p.dy * height - 29,
                    width: box.maxWidth * .38,
                    child: Semantics(
                        button: true,
                        onTap: () => onVisit(i),
                        label:
                            '${names[i]}، ${hints[i]}، ${completed[i] ? "انجام شد" : "انتخاب"}',
                        child: ExcludeSemantics(
                            child: MotionPress(
                                child: InkWell(
                                    onTap: () => onVisit(i),
                                    child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          ExpeditionSeal(
                                              stage: i,
                                              earned: completed[i],
                                              size: 50),
                                          DecoratedBox(
                                              decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xff183939),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          12)),
                                              child: Padding(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 8,
                                                      vertical: 2),
                                                  child: Text(names[i],
                                                      style: const TextStyle(
                                                          color: Colors.white,
                                                          fontWeight: FontWeight
                                                              .w700)))),
                                        ])))))),
            ]));
      }),
    );
  }
}

class _RouteLight extends CustomPainter {
  const _RouteLight(this.progress);
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    canvas.scale(size.width / 360, size.height / 270);
    final trail = _expeditionRoute().computeMetrics().first;
    final distance = trail.length * progress;
    final earned = trail.extractPath(0, distance);
    canvas.drawPath(
        earned,
        Paint()
          ..color = const Color(0x88405E4E)
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 8
          ..style = PaintingStyle.stroke);
    canvas.drawPath(
        earned,
        Paint()
          ..color = const Color(0xFFFFDA82)
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 3.2
          ..style = PaintingStyle.stroke);
    final marker = trail.getTangentForOffset(distance);
    if (marker != null) {
      canvas.drawCircle(
          marker.position, 6, Paint()..color = const Color(0xFFFFEBB4));
      canvas.drawCircle(
          marker.position, 2.4, Paint()..color = const Color(0xFF577065));
    }
  }

  @override
  bool shouldRepaint(_RouteLight old) => old.progress != progress;
}

class _Cartographer extends CustomPainter {
  const _Cartographer(this.dark);
  final bool dark;
  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 360, size.height / 270);
    final p = Paint()..isAntiAlias = true;
    c.drawRect(const Rect.fromLTWH(0, 0, 360, 270),
        p..color = Color(dark ? 0xff123337 : 0xffb5d8cb));
    for (int i = 0; i < 20; i++) {
      final x = (i * 83 % 365).toDouble(), y = (i * 61 % 265).toDouble();
      final water = Path()
        ..moveTo(x, y)
        ..quadraticBezierTo(x + 5, y - 3, x + 10, y)
        ..quadraticBezierTo(x + 14, y + 2, x + 18, y);
      c.drawPath(
          water,
          Paint()
            ..color = Color(dark ? 0xff355654 : 0xff88b4aa)
            ..style = PaintingStyle.stroke);
    }
    for (final (i, stop) in trailStops.indexed) {
      final x = stop.dx * 360, y = stop.dy * 270;
      c.save();
      c.translate(x, y);
      final island = Path()
        ..moveTo(-60, 10)
        ..cubicTo(-68, -16, -28, -31, -9, -27)
        ..cubicTo(22, -40, 64, -18, 66, 5)
        ..cubicTo(63, 23, 32, 36, 8, 32)
        ..cubicTo(-22, 40, -53, 28, -60, 10)
        ..close();
      c.drawPath(island, p..color = Color(dark ? 0xff628279 : 0xffe1d3a6));
      c.scale(.89, .78);
      c.drawPath(
          island,
          p
            ..color = [
              const Color(0xff88ac82),
              const Color(0xff83a69b),
              const Color(0xffb5b394)
            ][i]);
      for (int t = 0; t < 4; t++) {
        final tx = -48 + t * 9.0, ty = 8.0 - (t % 2) * 8;
        c.drawPath(
            Path()
              ..moveTo(tx, ty - 18)
              ..lineTo(tx - 5, ty)
              ..lineTo(tx + 5, ty)
              ..close(),
            p..color = const Color(0xff487966));
      }
      c.restore();
    }
    final route = _expeditionRoute();
    final metric = route.computeMetrics().first;
    for (double d = 0; d < metric.length; d += 9) {
      c.drawPath(
          metric.extractPath(d, math.min(d + 4, metric.length)),
          Paint()
            ..color = Color(dark ? 0xfff6d59c : 0xff36574c)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 2.8);
    }
    c.translate(309, 38);
    c.drawCircle(
        Offset.zero,
        13,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = Color(dark ? 0xffadc3b9 : 0xff56796d));
    c.drawPath(
        Path()
          ..moveTo(3, -17)
          ..lineTo(-4, 3)
          ..lineTo(4, 1)
          ..close(),
        p..color = const Color(0xffbd663e));
  }

  @override
  bool shouldRepaint(_Cartographer old) => old.dark != dark;
}

class ExpeditionSeal extends StatelessWidget {
  const ExpeditionSeal(
      {super.key, required this.stage, required this.earned, this.size = 46});
  final int stage;
  final bool earned;
  final double size;
  @override
  Widget build(BuildContext context) => MotionBeat(
        event: earned,
        playOnMount: earned,
        milliseconds: 520,
        builder: (_, progress, child) {
          final wave =
              earned && progress < 1 ? math.sin(math.pi * progress) : 0.0;
          return Transform.translate(
              offset: Offset(0, -4 * wave),
              child: Transform.scale(scale: 1 + .14 * wave, child: child));
        },
        child:
            CustomPaint(size: Size.square(size), painter: _Seal(stage, earned)),
      );
}

class _Seal extends CustomPainter {
  const _Seal(this.stage, this.earned);
  final int stage;
  final bool earned;
  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 48, size.height / 48);
    final p = Paint();
    final hex = Path()
      ..moveTo(24, 1)
      ..lineTo(44, 12)
      ..lineTo(44, 36)
      ..lineTo(24, 47)
      ..lineTo(4, 36)
      ..lineTo(4, 12)
      ..close();
    c.drawPath(hex,
        p..color = earned ? const Color(0xffe5be72) : const Color(0xffa4bbae));
    c.save();
    c.translate(24, 24);
    c.scale(.86);
    c.translate(-24, -24);
    c.drawPath(hex,
        p..color = earned ? const Color(0xff294f47) : const Color(0xff374a49));
    c.restore();
    p
      ..color = earned ? const Color(0xffffdc91) : const Color(0xffdfebe0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeJoin = StrokeJoin.round;
    final mark = switch (stage) {
      0 => (Path()
        ..moveTo(12, 31)
        ..lineTo(24, 15)
        ..lineTo(36, 31)
        ..close()
        ..moveTo(21, 31)
        ..lineTo(25, 24)
        ..lineTo(29, 31)),
      1 => (Path()
        ..moveTo(13, 23)
        ..lineTo(31, 15)
        ..lineTo(34, 21)
        ..lineTo(16, 29)
        ..close()
        ..moveTo(24, 25)
        ..lineTo(19, 34)
        ..moveTo(24, 25)
        ..lineTo(29, 34)),
      _ => (Path()
        ..moveTo(10, 33)
        ..lineTo(22, 14)
        ..lineTo(36, 33)
        ..close()
        ..moveTo(18, 21)
        ..lineTo(22, 24)
        ..lineTo(25, 20)),
    };
    c.drawPath(mark, p);
  }

  @override
  bool shouldRepaint(_Seal old) => stage != old.stage || earned != old.earned;
}
