import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'apex_motion.dart';

enum World {
  observatory('observatory', Color(0xff171333), Color(0xffeed3ff)),
  focus('focus', Color(0xff102c31), Color(0xffa4f3d9)),
  advisor('advisor', Color(0xff132342), Color(0xffbddbff)),
  learning('learning', Color(0xff182940), Color(0xffb3e4ff)),
  calendar('calendar', Color(0xff3e202d), Color(0xffffd6aa)),
  journal('journal', Color(0xff38213b), Color(0xffffcfe4)),
  sanctuary('sanctuary', Color(0xff112e36), Color(0xffbdf8e8)),
  trail('trail', Color(0xff251842), Color(0xffdbc9ff)),
  reward('reward', Color(0xff38242e), Color(0xffffdb9c));

  const World(this.art, this.ink, this.light);
  final String art;
  final Color ink;
  final Color light;
}

/// The scene moves into place once. Meaningful state changes can replay its
/// lighting without waking a timer while the student reads or works.
class WorldScene extends StatelessWidget {
  const WorldScene({
    super.key,
    required this.world,
    required this.title,
    this.detail,
    this.label,
    this.companion,
    this.footer,
    this.height = 177,
    this.event,
  });

  final World world;
  final String title;
  final String? detail, label;
  final Widget? companion, footer;
  final double height;
  final Object? event;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: ColoredBox(
          color: world.ink,
          child: Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: MotionBeat(
                    event: (world, event),
                    milliseconds: 740,
                    child: Image.asset(
                      'assets/worlds/${world.art}.webp',
                      fit: BoxFit.cover,
                      alignment: const Alignment(1, -.36),
                      excludeFromSemantics: true,
                    ),
                    builder: (_, progress, child) {
                      final arrival = Curves.easeOutCubic.transform(progress);
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          Transform.scale(
                            scale: 1 + .13 * (1 - arrival),
                            alignment: Alignment.centerRight,
                            child: child,
                          ),
                          CustomPaint(
                            painter: _Atmosphere(world, arrival),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0, .42, .73, 1],
                      colors: [
                        world.ink.withValues(alpha: .05),
                        world.ink.withValues(alpha: .14),
                        world.ink.withValues(alpha: .92),
                        world.ink,
                      ],
                    ),
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: height),
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(19, 52, 19, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (label != null)
                                  Text(label!,
                                      style: text.labelMedium
                                          ?.copyWith(color: world.light)),
                                Text(title,
                                    style: text.headlineSmall
                                        ?.copyWith(color: Colors.white)),
                                if (detail != null) ...[
                                  const SizedBox(height: 3),
                                  Text(detail!,
                                      style: text.bodyMedium?.copyWith(
                                          color: const Color(0xfff0edf8))),
                                ],
                              ],
                            ),
                          ),
                          if (companion != null) ...[
                            const SizedBox(width: 8),
                            companion!,
                          ],
                        ],
                      ),
                      if (footer != null) ...[
                        const SizedBox(height: 10),
                        footer!,
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Atmosphere extends CustomPainter {
  const _Atmosphere(this.world, this.progress);
  final World world;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width * .72, size.height * .18);
    final pulse = math.sin(math.pi * progress);
    final radius = size.width * (.3 + .18 * progress);
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [
          world.light.withValues(alpha: .20 * pulse),
          world.light.withValues(alpha: 0)
        ],
      ).createShader(Rect.fromCircle(center: origin, radius: radius));
    canvas.drawCircle(origin, radius, glow);
    final paint = Paint()
      ..color = world.light.withValues(alpha: .21 + .45 * pulse);
    for (final (x, y, scale) in const [
      (.13, .31, .9),
      (.34, .18, .8),
      (.78, .35, 1.0),
      (.88, .22, .8),
      (.65, .11, .65)
    ]) {
      final center = Offset(size.width * x + 13 * (1 - progress),
          size.height * y + 20 * (1 - progress));
      final reach = scale * (2.1 + 1.4 * pulse);
      canvas.drawPath(
        Path()
          ..moveTo(center.dx, center.dy - reach)
          ..lineTo(center.dx + reach / 3, center.dy - reach / 3)
          ..lineTo(center.dx + reach, center.dy)
          ..lineTo(center.dx + reach / 3, center.dy + reach / 3)
          ..lineTo(center.dx, center.dy + reach)
          ..lineTo(center.dx - reach / 3, center.dy + reach / 3)
          ..lineTo(center.dx - reach, center.dy)
          ..lineTo(center.dx - reach / 3, center.dy - reach / 3)
          ..close(),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Atmosphere oldDelegate) =>
      oldDelegate.world != world || oldDelegate.progress != progress;
}
