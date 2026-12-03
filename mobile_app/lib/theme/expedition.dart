import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'apex_motion.dart';
import 'field_art.dart';

const _stops = [Offset(272, 198), Offset(178, 124), Offset(75, 58)];
const _mapSize = Size(360, 268);

Path _route() => Path()
  ..moveTo(272, 198)
  ..cubicTo(325, 142, 228, 166, 178, 124)
  ..cubicTo(120, 74, 160, 35, 75, 58);

class ExpeditionMap extends StatelessWidget {
  const ExpeditionMap({
    super.key,
    required this.completed,
    required this.onVisit,
    this.hints = const ['ثبت یک فعالیت', 'تمرکز', 'ثبت تمرین یا تست'],
  });

  final List<bool> completed;
  final ValueChanged<int> onVisit;
  static const names = ['شروع', 'تمرکز', 'مرور'];
  final List<String> hints;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final next = completed.indexOf(false);
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: LayoutBuilder(builder: (context, box) {
        final height = _mapSize.height * scale.clamp(1.0, 1.65);
        return SizedBox(
          height: height,
          child: Stack(children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(painter: _Cartographer(colors.brightness)),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(
                    begin: 0,
                    end: completed.takeWhile((step) => step).length /
                        _stops.length,
                  ),
                  duration: motionDuration(context, 630),
                  curve: Curves.easeInOutCubic,
                  builder: (_, progress, __) =>
                      CustomPaint(painter: _RouteLight(progress)),
                ),
              ),
            ),
            for (final (i, center) in _stops.indexed)
              Positioned(
                left: (center.dx / _mapSize.width - .17) * box.maxWidth,
                top: center.dy / _mapSize.height * height - 33,
                width: box.maxWidth * .34,
                child: Semantics(
                  button: true,
                  onTap: () => onVisit(i),
                  label:
                      '${names[i]}، ${hints[i]}، ${completed[i] ? "انجام شد" : i == next ? "قدم بعدی" : "باز کردن"}',
                  child: ExcludeSemantics(
                    child: MotionPress(
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          onTap: () => onVisit(i),
                          borderRadius: BorderRadius.circular(18),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ExpeditionSeal(
                                  stage: i,
                                  earned: completed[i],
                                  size: 60,
                                  next: i == next),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: i == next
                                      ? colors.primary
                                      : colors.surface,
                                  borderRadius: BorderRadius.circular(20),
                                  boxShadow: const [
                                    BoxShadow(
                                        color: Color(0x2619707a),
                                        blurRadius: 7,
                                        offset: Offset(0, 2))
                                  ],
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 3),
                                  child: Text(
                                    names[i],
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: i == next
                                          ? colors.onPrimary
                                          : colors.onSurface,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        );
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
    canvas.scale(size.width / _mapSize.width, size.height / _mapSize.height);
    final trail = _route().computeMetrics().first;
    final distance = trail.length * progress;
    final earned = trail.extractPath(0, distance);
    for (final (width, color) in [
      (12.0, const Color(0xffddfff2)),
      (7.0, const Color(0xff007e63)),
      (2.0, const Color(0xff54ecba))
    ]) {
      canvas.drawPath(
          earned,
          Paint()
            ..color = color
            ..strokeCap = StrokeCap.round
            ..strokeWidth = width
            ..style = PaintingStyle.stroke);
    }
    final marker = trail.getTangentForOffset(distance);
    if (marker != null) {
      canvas.drawCircle(
          marker.position, 6, Paint()..color = const Color(0xff05755b));
      canvas.drawCircle(
          marker.position, 3.4, Paint()..color = const Color(0xffc7ffe6));
    }
  }

  @override
  bool shouldRepaint(_RouteLight old) => old.progress != progress;
}

class _Cartographer extends CustomPainter {
  const _Cartographer(this.brightness);
  final Brightness brightness;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _mapSize.width, size.height / _mapSize.height);
    const bounds = Rect.fromLTWH(0, 0, 360, 268);
    final dark = brightness == Brightness.dark;
    canvas.drawRect(
        bounds,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? const [Color(0xff204d52), Color(0xff274952)]
                : const [Color(0xffdffbed), Color(0xffaee6f3)],
          ).createShader(bounds));
    final contour = Paint()
      ..color = const Color(0xff057586).withValues(alpha: .18)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    for (final (x, y, angle) in [(34.0, 202.0, -.54), (324.0, 33.0, .28)]) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);
      for (final radius in [24.0, 36.0, 48.0, 60.0, 72.0, 84.0, 96.0]) {
        canvas.drawOval(
            Rect.fromCenter(
                center: Offset.zero,
                width: radius * 2.7,
                height: radius * 1.36),
            contour);
      }
      canvas.restore();
    }

    _island(canvas, const Offset(75, 64), 57, const Color(0xff8cdbed),
        const Color(0xff3495ad));
    _island(canvas, const Offset(178, 135), 61, const Color(0xff9bebbb),
        const Color(0xff39a37f));
    _island(canvas, const Offset(272, 205), 60, const Color(0xffffdf9b),
        const Color(0xffdc9451));

    final trail = _route();
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
        trail,
        stroke
          ..strokeWidth = 13
          ..color = const Color(0x882c9098));
    canvas.drawPath(
        trail,
        stroke
          ..strokeWidth = 9
          ..color = const Color(0xfff9fffd));
    final metric = trail.computeMetrics().first;
    for (double d = 0; d < metric.length; d += 10) {
      canvas.drawPath(
          metric.extractPath(d, math.min(d + 4, metric.length)),
          stroke
            ..strokeWidth = 2.7
            ..color = const Color(0xff499c9a));
    }

    for (final (x, y, r) in [
      (38.0, 139.0, 8.0),
      (304.0, 95.0, 9.0),
      (138.0, 212.0, 7.0),
      (317.0, 113.0, 4.0),
      (161.0, 40.0, 4.0)
    ]) {
      canvas.drawPath(
          fieldStar(Offset(x, y), r), Paint()..color = const Color(0xfff3fffb));
    }
    canvas.drawCircle(
        const Offset(312, 39), 13, Paint()..color = const Color(0x99ffffff));
    canvas.drawPath(fieldStar(const Offset(312, 39), 17),
        Paint()..color = const Color(0xff127e82));
    canvas.drawPath(fieldStar(const Offset(312, 39), 9),
        Paint()..color = const Color(0xffffb54f));
  }

  void _island(
      Canvas canvas, Offset center, double radius, Color top, Color edge) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    final land = Path()
      ..moveTo(-radius, 0)
      ..lineTo(-radius * .49, -radius * .41)
      ..quadraticBezierTo(0, -radius * .65, radius * .44, -radius * .43)
      ..lineTo(radius, -radius * .02)
      ..quadraticBezierTo(
          radius * .87, radius * .29, radius * .28, radius * .48)
      ..quadraticBezierTo(-radius * .39, radius * .40, -radius, 0)
      ..close();
    canvas.drawPath(land.shift(const Offset(0, 8)), Paint()..color = edge);
    canvas.drawPath(
        land,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color.lerp(top, Colors.white, .65)!, top],
          ).createShader(land.getBounds()));
    canvas.drawPath(
        land,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0xccffffff));

    final ridge = Path()
      ..moveTo(-radius * .79, radius * .01)
      ..quadraticBezierTo(
          -radius * .28, radius * .41, radius * .29, radius * .31)
      ..quadraticBezierTo(
          radius * .61, radius * .21, radius * .80, radius * .03);
    canvas.drawPath(
        ridge,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = edge.withValues(alpha: .5));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Cartographer old) => old.brightness != brightness;
}

class ExpeditionSeal extends StatelessWidget {
  const ExpeditionSeal({
    super.key,
    required this.stage,
    required this.earned,
    this.size = 46,
    this.next = false,
    this.celebrateOnMount = false,
  });
  final int stage;
  final bool earned, next, celebrateOnMount;
  final double size;

  @override
  Widget build(BuildContext context) => MotionBeat(
        event: earned,
        playOnMount: celebrateOnMount && earned,
        milliseconds: 740,
        builder: (_, progress, child) {
          final wave =
              earned && progress < 1 ? math.sin(math.pi * progress) : 0.0;
          return CustomPaint(
            foregroundPainter: wave > 0 ? _SealBurst(progress, wave) : null,
            child: Transform.translate(
              offset: Offset(0, -5 * wave),
              child: Transform.scale(scale: 1 + .21 * wave, child: child),
            ),
          );
        },
        child: SizedBox.square(
          dimension: size,
          child: CustomPaint(painter: _Seal(stage, earned, next)),
        ),
      );
}

class _Seal extends CustomPainter {
  const _Seal(this.stage, this.earned, this.next);
  final int stage;
  final bool earned, next;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 60, size.height / 60);
    final (a, b) = switch (stage % 4) {
      0 => (const Color(0xff8acbff), const Color(0xff205eaf)),
      1 => (const Color(0xff65e3b2), const Color(0xff05765a)),
      2 => (const Color(0xffffbd74), const Color(0xffb65519)),
      _ => (const Color(0xff61e4e6), const Color(0xff007785)),
    };

    final ribbon = Path()
      ..addPolygon(const [
        Offset(15, 35),
        Offset(45, 35),
        Offset(49, 56),
        Offset(40, 53),
        Offset(33, 59),
        Offset(30, 47),
        Offset(26, 59),
        Offset(20, 53),
        Offset(11, 56)
      ], true);
    canvas.drawPath(
        ribbon,
        Paint()
          ..shader = LinearGradient(
                  colors: earned
                      ? [a, b]
                      : const [Color(0xffa2bfc4), Color(0xff698a96)])
              .createShader(ribbon.getBounds()));
    final bezel = Path()
      ..addPolygon(const [
        Offset(30, 2),
        Offset(46, 9),
        Offset(54, 25),
        Offset(48, 41),
        Offset(30, 50),
        Offset(12, 41),
        Offset(6, 25),
        Offset(14, 9)
      ], true);
    canvas.drawPath(bezel.shift(const Offset(0, 3)),
        Paint()..color = const Color(0x30586773));
    canvas.drawPath(
        bezel,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: earned
                ? const [
                    Color(0xfffff8c5),
                    Color(0xffffb040),
                    Color(0xffbd6416)
                  ]
                : next
                    ? const [
                        Color(0xfffdffff),
                        Color(0xffa4defb),
                        Color(0xff1d6bb3)
                      ]
                    : const [
                        Color(0xfffdffff),
                        Color(0xffbcced5),
                        Color(0xff7c9fa7)
                      ],
          ).createShader(bezel.getBounds()));
    const rim = Rect.fromLTWH(12, 8, 36, 36);
    canvas.drawOval(
        rim,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: earned || next
                ? [a, b]
                : const [Color(0xffd9eced), Color(0xff9fbcc7)],
          ).createShader(rim));
    canvas.drawOval(
        rim.deflate(2.4),
        Paint()
          ..color = const Color(0xaaffffff)
          ..style = PaintingStyle.stroke);
    final mark = switch (stage % 4) {
      0 => Path()
        ..addPolygon(const [
          Offset(30, 15),
          Offset(40, 34),
          Offset(32, 31),
          Offset(30, 36),
          Offset(28, 31),
          Offset(20, 34)
        ], true),
      1 => Path()
        ..addPolygon(const [
          Offset(32, 15),
          Offset(23, 28),
          Offset(29, 28),
          Offset(27, 38),
          Offset(39, 23),
          Offset(32, 23)
        ], true),
      2 => Path()
        ..addPolygon(const [
          Offset(19, 32),
          Offset(29, 17),
          Offset(40, 32),
          Offset(33, 32),
          Offset(29, 26),
          Offset(25, 32)
        ], true),
      _ => fieldStar(const Offset(30, 26), 12, points: 5),
    };
    canvas.drawPath(mark.shift(const Offset(0, 1.6)),
        Paint()..color = b.withValues(alpha: .6));
    canvas.drawPath(
        mark,
        Paint()
          ..color = earned || next
              ? const Color(0xfffffdfa)
              : const Color(0xff36596b));
  }

  @override
  bool shouldRepaint(_Seal old) =>
      old.stage != stage || old.earned != earned || old.next != next;
}

class _SealBurst extends CustomPainter {
  const _SealBurst(this.progress, this.opacity);
  final double progress, opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    for (var index = 0; index < 8; index++) {
      final position = center +
          Offset.fromDirection(
              index * math.pi / 4, size.width * (.3 + progress * .30));
      final color =
          index.isEven ? const Color(0xffed8a12) : const Color(0xff00a783);
      canvas.drawPath(fieldStar(position, size.width * .065),
          Paint()..color = color.withValues(alpha: opacity));
    }
  }

  @override
  bool shouldRepaint(_SealBurst old) => old.progress != progress;
}
