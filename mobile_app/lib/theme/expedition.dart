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
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        'assets/worlds/trail.webp',
                        fit: BoxFit.cover,
                        excludeFromSemantics: true,
                      ),
                      CustomPaint(painter: _Cartographer(dark)),
                    ],
                  ),
                ),
              ),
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
    const bounds = Rect.fromLTWH(0, 0, 360, 270);
    c.drawRect(bounds, Paint()..color = Color(dark ? 0x96181332 : 0x69181332));
    final routeShadow = Paint()
      ..color = const Color(0xbb16132e)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 9
      ..style = PaintingStyle.stroke;
    c.drawPath(_expeditionRoute(), routeShadow);
    for (final stop in trailStops) {
      final center = Offset(360 * stop.dx, 270 * stop.dy);
      final platform = Rect.fromCenter(center: center, width: 66, height: 32);
      c.drawOval(platform.shift(const Offset(0, 7)),
          Paint()..color = const Color(0xff181830));
      c.drawOval(
          platform,
          Paint()
            ..shader = const LinearGradient(
              colors: [Color(0xff5d4c83), Color(0xff2e2655)],
            ).createShader(platform));
      c.drawOval(
          platform,
          Paint()
            ..color = const Color(0xff9f88be)
            ..style = PaintingStyle.stroke);
    }
    final route = _expeditionRoute();
    final metric = route.computeMetrics().first;
    for (double d = 0; d < metric.length; d += 9) {
      c.drawPath(
          metric.extractPath(d, math.min(d + 4, metric.length)),
          Paint()
            ..color = const Color(0xffefcfab)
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
          ..color = const Color(0xffded0ee));
    c.drawPath(
        Path()
          ..moveTo(3, -17)
          ..lineTo(-4, 3)
          ..lineTo(4, 1)
          ..close(),
        Paint()..color = const Color(0xfff0a75c));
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
