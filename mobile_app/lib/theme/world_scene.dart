import 'package:flutter/material.dart';

import 'apex_motion.dart';
import 'appearance.dart';
import 'field_art.dart';

enum World {
  observatory(Icons.wb_sunny_outlined, Color(0xffB3DCFF)),
  focus(Icons.timer_outlined, Color(0xffA3F2DE)),
  pause(Icons.spa_outlined, Color(0xffC4F2D8)),
  advisor(Icons.forum_outlined, Color(0xffB6F0FC)),
  learning(Icons.auto_stories_outlined, Color(0xffB2F1E8)),
  calendar(Icons.calendar_month_outlined, Color(0xffFFDBAA)),
  journal(Icons.edit_note_rounded, Color(0xffFFE1BE)),
  sanctuary(Icons.favorite_border_rounded, Color(0xffCEF4E5)),
  trail(Icons.route_outlined, Color(0xffBCF5DB)),
  adventure(Icons.explore_outlined, Color(0xffBBEAFB)),
  progress(Icons.insights_rounded, Color(0xffB5F1D8)),
  reward(Icons.emoji_events_outlined, Color(0xffFFDA8F)),
  rewardChest(Icons.inventory_2_outlined, Color(0xffFFC685));

  const World(this.icon, this.tint);
  final IconData icon;
  final Color tint;

  FieldIcon get mark => switch (this) {
        World.observatory => FieldIcon.home,
        World.focus => FieldIcon.timer,
        World.pause => FieldIcon.pause,
        World.advisor => FieldIcon.chat,
        World.learning => FieldIcon.book,
        World.calendar => FieldIcon.plan,
        World.journal => FieldIcon.report,
        World.sanctuary => FieldIcon.heart,
        World.trail || World.adventure || World.progress => FieldIcon.map,
        World.reward => FieldIcon.medal,
        World.rewardChest => FieldIcon.chest,
      };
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
  final style = ScopedAppearance.of(context).value.style;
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

/// Compact identity header shared by the student's everyday screens.
class ApexPanel extends StatelessWidget {
  const ApexPanel({super.key, required this.world, required this.title,
    this.subtitle, this.art, this.child});

  final World world;
  final String title;
  final String? subtitle;
  final Widget? art;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: apexSurface(context, world, lifted: true),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(header: true, child: Text(title, style: theme.textTheme.titleLarge)),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(subtitle!, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ],
          ])),
          const SizedBox(width: 12),
          art ?? WorldMark(world, size: 44),
        ]),
        if (child != null) ...[const SizedBox(height: 14), child!],
      ]),
    );
  }
}

class WorldMark extends StatelessWidget {
  const WorldMark(this.world, {super.key, this.size = 46});

  final World world;
  final double size;

  @override
  Widget build(BuildContext context) => FieldMark(world.mark, size: size);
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
    this.interactiveLight = true,
  });

  final World world;
  final String title;
  final String? detail, label;
  final Widget? companion, footer;
  final double height;
  final bool interactiveLight;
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
        clipBehavior: Clip.antiAlias,
        decoration: apexSurface(context, _lit ? World.calendar : widget.world,
            lifted: true),
        constraints: BoxConstraints(
            minHeight: widget.height.clamp(72.0, 96.0).toDouble()),
        padding: EdgeInsetsDirectional.fromSTEB(
          14,
          10,
          widget.interactiveLight ? 8 : 14,
          10,
        ),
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
                    if (widget.companion == null ||
                        widget.interactiveLight) ...[
                      WorldMark(widget.world, size: 36),
                      const SizedBox(width: 12),
                    ],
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
                    if (widget.companion case final Widget companion) ...[
                      const SizedBox(width: 8),
                      companion,
                    ],
                    if (widget.interactiveLight)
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
      ..color = Color.lerp(tint, const Color(0xff248fa1), .30)!
          .withValues(alpha: lit ? .68 : .30);
    final center = Offset(size.width * .085, size.height * .37);
    for (final radius in [24.0, 38.0, 52.0, 66.0]) {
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
    final strength = switch (ScopedAppearance.of(context).value.style) {
      ApexStyle.energetic => Theme.of(context).brightness == Brightness.dark ? .045 : .095,
      ApexStyle.calm => .04,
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
