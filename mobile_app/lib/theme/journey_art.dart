import 'package:flutter/material.dart';

import 'field_art.dart';

class TaranomBrand extends StatelessWidget {
  const TaranomBrand({super.key, this.light = false});
  final bool light;

  @override
  Widget build(BuildContext context) {
    final color =
        light ? const Color(0xFFD5E6FF) : Theme.of(context).colorScheme.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const FieldMark(FieldIcon.brand, size: 31),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            'ترنم همدلی',
            style:
                Theme.of(context).textTheme.titleMedium?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

class TrailPainter extends CustomPainter {
  const TrailPainter(this.color, this.rtl);
  final Color color;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final x = rtl ? size.width - 26 : 26.0;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (double y = 25; y < size.height - 25; y += 9) {
      final wave = ((y ~/ 9) % 14 - 7).abs().toDouble() * .55;
      canvas.drawLine(Offset(x - wave, y), Offset(x - wave, y + 2), paint);
    }
  }

  @override
  bool shouldRepaint(TrailPainter oldDelegate) =>
      color != oldDelegate.color || rtl != oldDelegate.rtl;
}
