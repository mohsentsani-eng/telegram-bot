import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'apex_motion.dart';

enum World {
  observatory('home-observatory', Color(0xff171333), Color(0xffeed3ff)),
  focus('focus', Color(0xff102c31), Color(0xffa4f3d9)),
  pause('pause', Color(0xff222039), Color(0xffffd6a2)),
  advisor('advisor-room', Color(0xff132342), Color(0xffbddbff)),
  learning('learning', Color(0xff182940), Color(0xffb3e4ff)),
  calendar('calendar', Color(0xff3e202d), Color(0xffffd6aa)),
  journal('journal', Color(0xff38213b), Color(0xffffcfe4)),
  sanctuary('sanctuary', Color(0xff112e36), Color(0xffbdf8e8)),
  trail('trail', Color(0xff251842), Color(0xffdbc9ff)),
  adventure('islands', Color(0xff141e48), Color(0xffa4deff)),
  progress('report-hall', Color(0xff181b44), Color(0xffe6d3ff)),
  reward('reward-hall', Color(0xff38242e), Color(0xffffdb9c));

  const World(this.art, this.ink, this.light);
  final String art;
  final Color ink;
  final Color light;
}

/// The scene moves into place once. Meaningful state changes can replay its
/// lighting without waking a timer while the student reads or works.
class WorldScene extends StatefulWidget {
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
  State<WorldScene> createState() => _WorldSceneState();
}

class _WorldSceneState extends State<WorldScene> {
  int _lights = 0;

  @override
  Widget build(BuildContext context) {
    final WorldScene(
      :world,
      :title,
      :detail,
      :label,
      :companion,
      :footer,
      :height,
      :event,
    ) = widget;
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
                    event: (world, event, _lights),
                    milliseconds: 920,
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
                          Transform.translate(
                            offset: Offset(
                              -10 * math.sin(math.pi * arrival),
                              0,
                            ),
                            child: Transform.scale(
                              scale: 1.04 + .14 * (1 - arrival),
                              alignment: Alignment.centerRight,
                              child: child,
                            ),
                          ),
                          CustomPaint(
                            painter: _Atmosphere(
                              world,
                              progress,
                              _lights.isOdd,
                            ),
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
                      stops: const [0, .43, .76, 1],
                      colors: [
                        world.ink.withValues(alpha: .05),
                        world.ink.withValues(alpha: .14),
                        world.ink.withValues(alpha: .79),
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
                                  Text(
                                    label,
                                    style: text.labelMedium?.copyWith(
                                      color: world.light,
                                    ),
                                  ),
                                Text(
                                  title,
                                  style: text.headlineSmall?.copyWith(
                                    color: Colors.white,
                                  ),
                                ),
                                if (detail != null) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    detail,
                                    style: text.bodyMedium?.copyWith(
                                      color: const Color(0xfff0edf8),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (companion != null) ...[
                            const SizedBox(width: 8),
                            companion,
                          ],
                        ],
                      ),
                      if (footer != null) ...[
                        const SizedBox(height: 10),
                        footer,
                      ],
                    ],
                  ),
                ),
              ),
              PositionedDirectional(
                top: 4,
                end: 5,
                child: IconButton(
                  tooltip: _lights.isOdd
                      ? 'خاموش کردن نور صحنه'
                      : 'روشن کردن نور صحنه',
                  color: world.light,
                  style: IconButton.styleFrom(
                    backgroundColor: world.ink.withValues(alpha: .85),
                  ),
                  icon: Icon(
                    _lights.isOdd
                        ? Icons.auto_awesome
                        : Icons.auto_awesome_outlined,
                    size: 19,
                  ),
                  onPressed: () => setState(() => _lights++),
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
  const _Atmosphere(this.world, this.progress, this.lit);
  final World world;
  final double progress;
  final bool lit;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(
      size.width * (.14 + .58 * progress),
      size.height * .20,
    );
    final foreground = Offset(size.width * .20, size.height * .35);
    final pulse = math.sin(math.pi * progress);
    final radius = size.width * (.3 + .18 * progress);
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [
          world.light.withValues(alpha: .37 * pulse + (lit ? .17 : 0)),
          world.light.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: origin, radius: radius));
    canvas.drawCircle(origin, radius, glow);
    if (lit) {
      final halo = Paint()
        ..color = world.light.withValues(alpha: .18 + .35 * pulse)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3;
      canvas.drawOval(
        Rect.fromCenter(
          center: foreground,
          width: 42 + 34 * progress,
          height: 19 + 21 * progress,
        ),
        halo,
      );
    }
    final paint = Paint()
      ..color = world.light.withValues(alpha: .21 + .45 * pulse);
    for (final (x, y, scale) in const [
      (.13, .31, .9),
      (.34, .18, .8),
      (.78, .35, 1.0),
      (.88, .22, .8),
      (.65, .11, .65),
    ]) {
      final center = Offset(
        size.width * x + 13 * (1 - progress),
        size.height * y + 20 * (1 - progress),
      );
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
      oldDelegate.world != world ||
      oldDelegate.progress != progress ||
      oldDelegate.lit != lit;
}

/// Scenic art and effects are positioned behind the existing interactive view.
class WorldBackdrop extends StatelessWidget {
  const WorldBackdrop({
    super.key,
    required this.world,
    required this.child,
    this.event,
  });

  final World world;
  final Widget child;
  final Object? event;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: MotionBeat(
                event: (world, event),
                milliseconds: 1300,
                child: Image.asset(
                  'assets/worlds/${world.art}.webp',
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                ),
                builder: (_, progress, art) => Stack(
                  fit: StackFit.expand,
                  children: [
                    art,
                    CustomPaint(painter: _Atmosphere(world, progress, false)),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            theme.scaffoldBackgroundColor.withValues(
                              alpha: dark ? .65 : .89,
                            ),
                            theme.scaffoldBackgroundColor,
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}
