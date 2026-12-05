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
        final height = 220.0 * scale.clamp(1.0, 1.65);
        return SizedBox(
          height: height,
          child: Stack(children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: Image.asset('assets/illustrations/growth-coast.webp',
                    fit: BoxFit.fill, excludeFromSemantics: true,
                    color: colors.brightness == Brightness.dark ? const Color(0x88516b77) : null,
                    colorBlendMode: BlendMode.multiply),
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

    canvas.scale(size.width / _mapSize.width, size.height / _mapSize.height);
    final route = _route();
    canvas.drawPath(route, Paint()..color = const Color(0xbaffffff)
      ..strokeWidth = 5..style = PaintingStyle.stroke..strokeCap = StrokeCap.round);
    if (progress <= 0) return;
    final trail = route.computeMetrics().first;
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
    for (var i = 0; i < 16; i++) {
      final angle = math.pi * i / 8;
      final ray = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(const Offset(30, 26) + ray * 14.8,
          const Offset(30, 26) + ray * 16.3,
          Paint()..color = const Color(0xbaffffff)..strokeWidth = 1.15);
    }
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
