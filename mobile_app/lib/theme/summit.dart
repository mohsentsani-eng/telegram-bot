import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'apex_motion.dart';

/// The lake and its ridges are static. Only the balloon changes altitude.
class Summit extends StatelessWidget {
  const Summit(
      {super.key,
      required this.child,
      this.altitude,
      this.sunset = false,
      this.radius = 26,
      this.focus = false});
  final Widget child;
  final double? altitude;
  final bool sunset, focus;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final night = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(fit: StackFit.passthrough, children: [
        Positioned.fill(
            child: RepaintBoundary(
                child: CustomPaint(painter: _Lake(night, sunset, focus)))),
        if (altitude != null)
          Positioned.fill(child: IgnorePointer(child: LayoutBuilder(
            builder: (_, box) {
              final w = math.min(box.maxWidth * .17, 74.0);
              return TweenAnimationBuilder<double>(
                duration: motionDuration(context, 850),
                curve: Curves.easeOutCubic,
                tween: Tween(begin: 0, end: altitude!.clamp(0, 1).toDouble()),
                builder: (_, t, balloon) => Stack(children: [
                  Positioned(
                      left: box.maxWidth * .125,
                      top: box.maxHeight * (.205 - .15 * t),
                      child:MotionBeat(event:altitude,milliseconds:1550,
                        builder:(_,phase,child){
                          final sway=math.sin(phase*math.pi*2)*math.sin(phase*math.pi);
                          return Transform.translate(offset:Offset(10*sway,5*(1-phase)),
                            child:Transform.rotate(angle:-.1*sway,alignment:Alignment.topCenter,child:child));
                        },child:balloon!)),
                ]),
                child: RepaintBoundary(
                    child: CustomPaint(
                        size: Size(w, w * 1.36), painter: const _Balloon())),
              );
            },
          ))),
        child,
      ]),
    );
  }
}

class _Lake extends CustomPainter {
  const _Lake(this.night, this.sunset, this.focus);
  final bool night, sunset, focus;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 400, size.height / 208);
    Color tone(int day, int dark) => Color(night ? dark : day);
    void path(Path p, Color c) => canvas.drawPath(p, Paint()..color = c);
    void poly(List<double> v, Color c) {
      final p = Path()..moveTo(v[0], v[1]);
      for (var i = 2; i < v.length; i += 2) {
        p.lineTo(v[i], v[i + 1]);
      }
      path(p..close(), c);
    }

    void circle(double x, double y, double r, Color c) =>
        canvas.drawCircle(Offset(x, y), r, Paint()..color = c);
    void line(double x, double y, double dx, double dy, Color c,
            [double width = 1]) =>
        canvas.drawLine(
            Offset(x, y),
            Offset(x + dx, y + dy),
            Paint()
              ..color = c
              ..strokeWidth = width
              ..strokeCap = StrokeCap.round);
    void gradient(Rect bounds, List<Color> colors) => canvas.drawRect(
        bounds,
        Paint()
          ..shader = LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: colors)
              .createShader(bounds));
    final sky = tone(
        sunset ? 0xffffd6a0 : 0xff9bdefb, sunset ? 0xff285177 : 0xff102f50);
    gradient(const Rect.fromLTWH(0, 0, 400, 208),
        [sky, tone(0xffe6f8f6, 0xff235475), tone(0xffffebbe, 0xff438c99)]);
    if (night) {
      for (int i = 0; i < 32; i++) {
        circle((i * 73 + 17) % 396.0, (i * 43 + 6) % 102.0,
            i % 5 == 0 ? 1.2 : .6, Colors.white.withValues(alpha: .62));
      }
    }
    if (focus) {
      // Layered canopy frames the timer, leaving the seedling a clear center.
      final glow = tone(0xfffff5d1, 0xff85e9de);
      canvas.drawCircle(
          const Offset(200, 148),
          89,
          Paint()
            ..shader = RadialGradient(colors: [
              glow.withValues(alpha: .64),
              glow.withValues(alpha: 0)
            ]).createShader(const Rect.fromLTWH(111, 59, 178, 178)));
      for (int i = 0; i < 3; i++) {
        final y = 110.0 + i * 20;
        path(
            Path()
              ..moveTo(0, y)
              ..cubicTo(98, y - 5, 168, 184, 275, y + 23)
              ..quadraticBezierTo(346, y - 18, 400, y - 4)
              ..lineTo(400, 208)
              ..lineTo(0, 208)
              ..close(),
            [
              tone(0xff97d8bd, 0xff347887),
              tone(0xff4dbc9f, 0xff225d71),
              tone(0xff168987, 0xff124759)
            ][i]);
      }
      for (final right in [true, false]) {
        canvas.save();
        if (right) {
          canvas.translate(400, 0);
          canvas.scale(-1, 1);
        }
        for (int i = 0; i < 6; i++) {
          canvas.save();
          canvas.translate(8.0 + i * 16, 201);
          canvas.rotate(-.30 + i * .16);
          final h = 117.0 - i * 10 + (right ? 4 : 0);
          final leaf = i.isEven
              ? tone(0xff105e63, 0xff0a3549)
              : tone(0xff21856e, 0xff115366);
          path(
              Path()
                ..moveTo(0, 0)
                ..quadraticBezierTo(-44, -h * .7, 6, -h)
                ..quadraticBezierTo(31, -h * .48, 0, 0),
              leaf);
          line(0, 0, 4, -h * .86, Colors.white.withValues(alpha: .25));
          canvas.restore();
        }
        for (int i = 0; i < 14; i++) {
          final x = (i * 41) % 114.0;
          circle(x, 94 + (i * 19) % 72.0, 1.3,
              i % 2 == 0 ? Colors.white : const Color(0xffffda80));
        }
        canvas.restore();
      }
      return;
    }
    const sun = Offset(138, 84);
    final light = tone(0xffffdc7c, 0xffceeefc);
    canvas.drawCircle(
        sun,
        60,
        Paint()
          ..shader = RadialGradient(colors: [
            light.withValues(alpha: .82),
            light.withValues(alpha: 0)
          ]).createShader(Rect.fromCircle(center: sun, radius: 60)));
    canvas.save();
    canvas.translate(sun.dx, sun.dy);
    canvas.scale(1, size.width * 208 / (400 * size.height));
    circle(0, 0, 19, tone(0xfffffae0, 0xfffffbdb));
    if (night) circle(7, -6, 16, const Color(0xff275273));
    canvas.restore();
    for (final (x, y, w) in [
      (0.0, 41.0, 48.0),
      (117.0, 58.0, 43.0),
      (198.0, 115.0, 70.0),
      (349.0, 109.0, 57.0)
    ]) {
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(w / 60);
      path(
          Path()
            ..moveTo(-9, 0)
            ..quadraticBezierTo(-5, -4, 8, -4)
            ..cubicTo(11, -15, 22, -14, 26, -9)
            ..cubicTo(31, -22, 46, -15, 45, -7)
            ..quadraticBezierTo(54, -8, 57, -3)
            ..quadraticBezierTo(76, -1, 64, 0)
            ..close(),
          Colors.white.withValues(alpha: night ? .14 : .74));
      canvas.restore();
    }
    for (final (x, y, w) in [
      (136.0, 35.0, 6.0),
      (141.0, 23.0, 4.0),
      (143.0, 44.0, 4.0)
    ]) {
      canvas.drawPath(
          Path()
            ..moveTo(x - w, y - 2)
            ..quadraticBezierTo(x - 3, y - 3, x, y + 1)
            ..quadraticBezierTo(x + 2, y - 3, x + w, y - 4),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = tone(0xff326d86, 0xffd0f9fc)
            ..strokeCap = StrokeCap.round);
    }

    poly([
      0,
      105,
      24,
      84,
      66,
      119,
      124,
      99,
      194,
      139,
      227,
      117,
      239,
      125,
      287,
      107,
      308,
      116,
      369,
      98,
      400,
      107,
      400,
      170,
      0,
      170
    ], tone(0xff9bcbd8, 0xff386787));
    final snow = tone(0xfffaffff, 0xff91bdcc);
    for (final (x, y, s) in [
      (165.0, 91.0, .72),
      (21.0, 68.0, 1.0),
      (322.0, 108.0, .68)
    ]) {
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(s);
      poly([
        -89,
        95,
        -42,
        45,
        -27,
        34,
        -18,
        17,
        -12,
        16,
        0,
        0,
        9,
        13,
        16,
        14,
        30,
        31,
        44,
        39,
        88,
        84,
        88,
        95
      ], tone(0xff66a9c5, 0xff205276));
      poly([
        0,
        0,
        -6,
        25,
        -2,
        32,
        -24,
        62,
        -8,
        56,
        -17,
        84,
        88,
        84,
        44,
        39,
        30,
        31,
        16,
        14,
        9,
        13
      ], tone(0xffa4dce4, 0xff457e96));
      poly([
        -30,
        38,
        -18,
        17,
        -12,
        16,
        0,
        0,
        9,
        13,
        16,
        14,
        30,
        31,
        40,
        37,
        22,
        32,
        14,
        23,
        11,
        26,
        3,
        14,
        -4,
        23,
        -7,
        19,
        -16,
        30,
        -15,
        24
      ], snow);
      canvas.restore();
    }
    path(
        Path()
          ..moveTo(0, 117)
          ..cubicTo(85, 106, 108, 159, 187, 145)
          ..cubicTo(278, 134, 313, 155, 400, 102)
          ..lineTo(400, 165)
          ..lineTo(0, 165)
          ..close(),
        tone(0xff42999f, 0xff1a4862));
    gradient(const Rect.fromLTWH(0, 154, 400, 54),
        [tone(0xffa4eee4, 0xff3f899c), tone(0xff28acbc, 0xff155373)]);
    for (int i = 0; i < 37; i++) {
      line((i * 61) % 397.0, 156 + (i * 29) % 49.0, i % 6 * 4 + 4.0, 0,
          Colors.white.withValues(alpha: i % 4 == 0 ? .58 : .24), 1.3);
    }
    void pine(double x, double y, double s, Color c) {
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(s);
      line(0, 0, 0, -11, c, 2.4);
      poly([
        0,
        -40,
        -6,
        -23,
        -3,
        -24,
        -9,
        -14,
        -5,
        -16,
        -11,
        -5,
        0,
        -7,
        11,
        -5,
        5,
        -16,
        9,
        -14,
        3,
        -24,
        6,
        -23
      ], c);
      canvas.restore();
    }

    final shore = tone(0xff147c78, 0xff10374b);
    path(
        Path()
          ..moveTo(0, 122)
          ..quadraticBezierTo(56, 129, 130, 159)
          ..lineTo(0, 159)
          ..close(),
        shore);
    path(
        Path()
          ..moveTo(400, 120)
          ..quadraticBezierTo(365, 160, 262, 162)
          ..lineTo(272, 166)
          ..lineTo(400, 166)
          ..close(),
        shore);
    for (int i = 0; i < 16; i++) {
      pine(i * 7.0, 130 + i * 1.65, .18 + (i * 17 % 33) / 75, shore);
      pine(400 - i * 8.0, 140 + math.sqrt(i) * 6, .14 + (i * 23 % 39) / 78,
          shore);
    }
    final green = tone(0xff65c994, 0xff216275);
    path(
        Path()
          ..moveTo(400, 138)
          ..cubicTo(370, 158, 326, 154, 298, 173)
          ..quadraticBezierTo(376, 188, 400, 182)
          ..close(),
        green);
    for (final x in [388.0, 372.0, 362.0]) {
      pine(x, 159, (x - 342) / 33, shore);
    }
    // Lakeside lodge with its triangular roof and warm window.
    poly([322, 167, 322, 150, 334, 138, 346, 150, 346, 167],
        const Color(0xffffcf86));
    poly([346, 167, 346, 150, 363, 150, 363, 165], const Color(0xff994f39));
    poly([332, 138, 351, 138, 368, 153, 345, 153], const Color(0xffed7046));
    line(319, 152, 14, -15, const Color(0xff783934), 3);
    line(333, 137, 14, 15, const Color(0xff783934), 3);
    poly([330, 167, 330, 154, 337, 154, 337, 167], const Color(0xff844533));
    line(352, 158, 5, 0, const Color(0xffffe39b), 5);
    for (final (x, y, r) in [(160.0, 184.0, 1.0), (234.0, 164.0, .63)]) {
      poly([x, y - 2, x, y - 20 * r, x + 10 * r, y - 2], snow);
      line(x - 4, y, 16 * r, 0, tone(0xff247287, 0xffe3ab6e), 2);
    }
    path(
        Path()
          ..moveTo(0, 145)
          ..quadraticBezierTo(74, 169, 93, 182)
          ..quadraticBezierTo(126, 199, 192, 209)
          ..lineTo(0, 209)
          ..close(),
        green);
    final near = tone(0xff076363, 0xff092c3c);
    for (final (x, y, s) in [
      (6.0, 190.0, 2.5),
      (30.0, 185.0, 1.7),
      (54.0, 187.0, 1.03),
      (38.0, 197.0, 1.27),
      (396.0, 214.0, 1.9),
      (367.0, 216.0, 1.23),
      (348.0, 218.0, 1.0)
    ]) {
      pine(x, y, s, near);
    }
    path(
        Path()
          ..moveTo(0, 171)
          ..quadraticBezierTo(85, 184, 139, 208)
          ..lineTo(0, 208)
          ..close(),
        near);
    path(
        Path()
          ..moveTo(400, 168)
          ..quadraticBezierTo(340, 200, 234, 208)
          ..lineTo(400, 208)
          ..close(),
        near);
    for (int i = 0; i < 17; i++) {
      final x = 9.0 + (i * 29) % 92;
      circle(i.isEven ? x : 400 - x, 181 + x * .22 + i % 5 * 2, 1.7,
          i % 3 == 0 ? Colors.white : const Color(0xffffb856));
    }
  }

  @override
  bool shouldRepaint(_Lake old) =>
      night != old.night || sunset != old.sunset || focus != old.focus;
}

class _Balloon extends CustomPainter {
  const _Balloon();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 64);
    final paint = Paint();
    for (final (w, col) in [
      (31.0, 0xffed572e),
      (22.0, 0xffffe6af),
      (11.0, 0xffff8137)
    ]) {
      canvas.drawPath(
          Path()
            ..moveTo(32, 1)
            ..cubicTo(32 + w * .84, 1, 32 + w, 19, 32 + w, 29)
            ..cubicTo(32 + w, 45, 32 + w * .42, 55, 32 + w * .22, 65)
            ..lineTo(32 - w * .22, 65)
            ..cubicTo(32 - w * .42, 55, 32 - w, 45, 32 - w, 29)
            ..cubicTo(32 - w, 19, 32 - w * .84, 1, 32, 1),
          paint..color = Color(col));
    }
    canvas.drawOval(Rect.fromLTWH(14, 9, 14, 7),
        paint..color = Colors.white.withValues(alpha: .42));
    for (final x in [-1, 1]) {
      canvas.drawLine(
          Offset(32 + x * 6.0, 64),
          Offset(32 + x * 4.0, 75),
          paint
            ..color = const Color(0xff713b2c)
            ..strokeWidth = 1.4);
    }
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(25, 73, 14, 10), const Radius.circular(3)),
        paint..color = const Color(0xff995339));
    canvas.drawRect(const Rect.fromLTWH(24, 72, 16, 3),
        paint..color = const Color(0xffef9b42));
  }

  @override
  bool shouldRepaint(_Balloon old) => false;
}

class RewardFlare extends CustomPainter {
  const RewardFlare(this.phase);
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    if (phase<=0 || phase>=1) return;
    final center=size.center(Offset.zero);
    final radius=size.shortestSide*(.4 + .42*Curves.easeOut.transform(phase));
    const ink=[Color(0xffffb947),Color(0xff42d7bb),Color(0xff79beff)];
    for(int i=0;i<12;i++){
      final angle=i*math.pi/6+phase*.3;
      final tip=Offset.fromDirection(angle,radius);
      final paint=Paint()..color=ink[i%3].withValues(alpha:math.sin(math.pi*phase))
          ..strokeCap=StrokeCap.round..strokeWidth=3;
      canvas.drawLine(center+tip*.84,center+tip,paint);
    }
  }

  @override
  bool shouldRepaint(RewardFlare old)=>phase!=old.phase;
}
