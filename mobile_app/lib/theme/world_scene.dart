import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

import 'apex_motion.dart';
import 'appearance.dart';

enum World {
  observatory(Icons.wb_sunny_outlined, Color(0xffBDEBFF)),
  focus(Icons.timer_outlined, Color(0xffAEEADA)),
  pause(Icons.spa_outlined, Color(0xffD1F1D9)),
  advisor(Icons.forum_outlined, Color(0xffC6E8FF)),
  learning(Icons.auto_stories_outlined, Color(0xffC7EFDF)),
  calendar(Icons.calendar_month_outlined, Color(0xffFFE2BA)),
  journal(Icons.edit_note_rounded, Color(0xffFFE4CA)),
  sanctuary(Icons.favorite_border_rounded, Color(0xffCFEFDE)),
  trail(Icons.route_outlined, Color(0xffBDEBDD)),
  adventure(Icons.explore_outlined, Color(0xffB9EDFA)),
  progress(Icons.insights_rounded, Color(0xffC9ECDA)),
  reward(Icons.emoji_events_outlined, Color(0xffFFE4AE)),
  rewardChest(Icons.inventory_2_outlined, Color(0xffFFD4A0));

  const World(this.icon, this.tint);
  final IconData icon;
  final Color tint;
}

BoxDecoration apexSurface(
  BuildContext context,
  World world, {
  bool lifted = false,
  double radius = 22,
}) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  final dark = theme.brightness == Brightness.dark;
  final style = ApexAppearance.current.value.style;
  final tint = Color.lerp(
    colors.surface,
    world.tint,
    dark
        ? .13
        : switch (style) {
            ApexStyle.energetic => .86,
            ApexStyle.calm => .47,
            ApexStyle.minimal => .08,
          },
  )!;
  return BoxDecoration(
    color: tint,
    gradient: style == ApexStyle.minimal
        ? null
        : LinearGradient(
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
            colors: [Color.lerp(tint, colors.surface, .64)!, tint],
          ),
    border: Border.all(color: colors.outlineVariant),
    borderRadius: BorderRadius.circular(radius),
    boxShadow: lifted && style == ApexStyle.energetic
        ? [
            BoxShadow(
              color: colors.primary.withValues(alpha: .10),
              offset: const Offset(0, 5),
              blurRadius: 16,
            ),
          ]
        : null,
  );
}

class WorldMark extends StatelessWidget {
  const WorldMark(this.world, {super.key, this.size = 46});

  final World world;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox.square(
          dimension: size,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: world.tint,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(world.tint, Colors.white, .65)!,
                  Color.lerp(world.tint, const Color(0xff248789), .27)!,
                ],
              ),
              borderRadius: BorderRadius.circular(size * .31),
              border: Border.all(color: const Color(0xbfffffff)),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x22416566),
                    offset: Offset(0, 3),
                    blurRadius: 4),
              ],
            ),
            child: switch (world) {
              World.focus ||
              World.learning ||
              World.advisor ||
              World.calendar ||
              World.progress ||
              World.reward ||
              World.rewardChest =>
                CustomPaint(painter: _WorldGlyph(world)),
              _ => Icon(world.icon,
                  color: const Color(0xff125668), size: size * .55),
            },
          ),
        ),
      );
}

class _WorldGlyph extends CustomPainter {
  const _WorldGlyph(this.world);
  final World world;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 40, size.height / 40);
    final ink = Paint()
      ..color = const Color(0xff125668)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    switch (world) {
      case World.focus:
        canvas.drawCircle(const Offset(20, 21), 9, ink);
        canvas.drawLine(const Offset(17, 8), const Offset(23, 8), ink);
        canvas.drawPath(
            Path()
              ..moveTo(20, 16)
              ..lineTo(20, 21)
              ..lineTo(24, 23),
            ink);
      case World.learning:
        canvas.drawPath(
          Path()
            ..moveTo(20, 13)
            ..quadraticBezierTo(15, 9, 9, 12)
            ..lineTo(9, 27)
            ..quadraticBezierTo(15, 24, 20, 29)
            ..quadraticBezierTo(25, 24, 31, 27)
            ..lineTo(31, 12)
            ..quadraticBezierTo(25, 9, 20, 13)
            ..lineTo(20, 29),
          ink,
        );
      case World.advisor:
        canvas.drawPath(
          Path()
            ..moveTo(13, 11)
            ..lineTo(27, 11)
            ..quadraticBezierTo(31, 11, 31, 15)
            ..lineTo(31, 22)
            ..quadraticBezierTo(31, 26, 27, 26)
            ..lineTo(17, 26)
            ..lineTo(11, 30)
            ..lineTo(11, 24)
            ..quadraticBezierTo(9, 23, 9, 20)
            ..lineTo(9, 15)
            ..quadraticBezierTo(9, 11, 13, 11),
          ink,
        );
        canvas.drawLine(const Offset(15, 18), const Offset(25, 18), ink);
      case World.calendar:
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                const Rect.fromLTRB(10, 12, 30, 30), const Radius.circular(4)),
            ink);
        canvas.drawLine(const Offset(10, 18), const Offset(30, 18), ink);
        for (final x in [15.0, 25.0]) {
          canvas.drawLine(Offset(x, 9), Offset(x, 14), ink);
          canvas.drawPoints(PointMode.points, [Offset(x, 23)], ink);
        }
      case World.progress:
        for (final (x, y) in [(12.0, 23.0), (20.0, 19.0), (28.0, 12.0)]) {
          canvas.drawLine(Offset(x, 29), Offset(x, y), ink..strokeWidth = 3);
        }
      case World.reward:
        canvas.drawPath(
          Path()
            ..moveTo(9, 17)
            ..lineTo(14, 11)
            ..lineTo(26, 11)
            ..lineTo(31, 17)
            ..lineTo(20, 31)
            ..close()
            ..moveTo(9, 17)
            ..lineTo(31, 17)
            ..moveTo(17, 17)
            ..lineTo(20, 31)
            ..lineTo(23, 17),
          ink,
        );
      case World.rewardChest:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTRB(8, 12, 32, 29), const Radius.circular(4)),
          Paint()..color = const Color(0xffDE9257),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTRB(8, 12, 32, 29), const Radius.circular(4)),
          ink,
        );
        canvas.drawLine(const Offset(9, 20), const Offset(31, 20), ink);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTRB(17, 18, 23, 24), const Radius.circular(2)),
          Paint()..color = const Color(0xffFFE6A5),
        );
      default:
        break;
    }
  }

  @override
  bool shouldRepaint(_WorldGlyph oldDelegate) => oldDelegate.world != world;
}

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
  bool _lit = false;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AnimatedContainer(
        duration: motionDuration(context, 240),
        decoration: apexSurface(context, _lit ? World.calendar : widget.world,
            lifted: true),
        constraints: BoxConstraints(
            minHeight: widget.height.clamp(76.0, 120.0).toDouble()),
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 8, 12),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: MotionBeat(
                  event: (widget.event, _lit),
                  milliseconds: 420,
                  playOnMount: false,
                  child: const SizedBox.expand(),
                  builder: (_, progress, child) => CustomPaint(
                    painter: _SceneLines(widget.world.tint, _lit, progress),
                    child: child,
                  ),
                ),
              ),
            ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    WorldMark(widget.world, size: 40),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (widget.label case final String label)
                            Text(label, style: text.labelSmall),
                          Text(widget.title, style: text.titleLarge),
                          if (widget.detail case final String detail)
                            Text(detail, style: text.bodyMedium),
                        ],
                      ),
                    ),
                    if (widget.companion case final Widget companion) companion,
                    IconButton(
                      tooltip:
                          _lit ? 'خاموش کردن نور صحنه' : 'روشن کردن نور صحنه',
                      color: colors.primary,
                      icon: Icon(
                          _lit ? Icons.wb_sunny : Icons.wb_sunny_outlined,
                          size: 19),
                      onPressed: () => setState(() => _lit = !_lit),
                    ),
                  ],
                ),
                if (widget.footer case final Widget footer) ...[
                  const SizedBox(height: 8),
                  footer,
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SceneLines extends CustomPainter {
  const _SceneLines(this.tint, this.lit, this.progress);

  final Color tint;
  final bool lit;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = tint.withValues(alpha: lit ? .68 : .27);
    final center = Offset(size.width * .15, size.height * .25);
    for (final radius in [24.0, 40.0, 59.0]) {
      canvas.drawCircle(center, radius + 9 * progress, stroke);
    }
  }

  @override
  bool shouldRepaint(_SceneLines oldDelegate) =>
      oldDelegate.tint != tint ||
      oldDelegate.lit != lit ||
      oldDelegate.progress != progress;
}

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
    final background = Theme.of(context).scaffoldBackgroundColor;
    final strength = switch (ApexAppearance.current.value.style) {
      ApexStyle.energetic => .16,
      ApexStyle.calm => .07,
      ApexStyle.minimal => 0.0,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(background, world.tint, strength)!, background],
          stops: const [0, .66],
        ),
      ),
      child: child,
    );
  }
}
