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
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (icon == FieldIcon.brand) {
      return CustomPaint(size: Size.square(size), painter: const _BrandMark());
    }
    final (glyph, ink) = switch (icon) {
      FieldIcon.brand => (Icons.change_history_rounded, colors.primary),
      FieldIcon.home => (Icons.home_outlined, colors.primary),
      FieldIcon.plan => (Icons.calendar_month_outlined, colors.tertiary),
      FieldIcon.map => (Icons.explore_outlined, colors.secondary),
      FieldIcon.report => (Icons.edit_note_outlined, colors.primary),
      FieldIcon.account => (Icons.account_circle_outlined, colors.primary),
      FieldIcon.book => (Icons.menu_book_outlined, colors.secondary),
      FieldIcon.chat => (Icons.forum_outlined, colors.secondary),
      FieldIcon.timer => (Icons.timer_outlined, colors.secondary),
      FieldIcon.heart => (Icons.favorite_border_rounded, colors.secondary),
      FieldIcon.medal => (Icons.workspace_premium_outlined, colors.tertiary),
      FieldIcon.chest => (Icons.redeem_outlined, colors.tertiary),
      FieldIcon.pause => (Icons.spa_outlined, colors.secondary),
    };
    return ExcludeSemantics(child: Icon(glyph, size: size,
        color: quiet ? colors.onSurfaceVariant : ink));
  }
}

class _BrandMark extends CustomPainter {
  const _BrandMark();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48, size.height / 48);
    final peak = Path()..addPolygon(const [
      Offset(4, 33), Offset(20, 7), Offset(27, 7), Offset(44, 33),
      Offset(37, 39), Offset(24, 19), Offset(11, 39),
    ], true);
    canvas.drawPath(peak, Paint()..shader = const LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: [Color(0xff70bcff), Color(0xff1859b4)],
    ).createShader(peak.getBounds()));
    final orbit = Path()..moveTo(3, 35)..quadraticBezierTo(20, 26, 42, 19);
    canvas.drawPath(orbit, Paint()..color = const Color(0xff24b995)
      ..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeWidth = 3.2);
    canvas.drawCircle(const Offset(42, 19), 2.8, Paint()..color = const Color(0xff24b995));
  }

  @override
  bool shouldRepaint(_BrandMark old) => false;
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
