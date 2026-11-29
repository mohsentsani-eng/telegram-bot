import 'package:flutter/material.dart';

/// A vector field journal landscape. Drawn once at the panel's actual size.
class AtlasPanel extends StatelessWidget {
  const AtlasPanel({super.key, required this.title, this.detail, this.badge,
    this.companion, this.actions, this.terrain = 0});
  final String title;
  final String? detail, badge;
  final Widget? companion, actions;
  final int terrain;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: ColoredBox(
          color: const Color(0xff103c3b),
          child: CustomPaint(
            painter: _Terrain(terrain),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(18, 15, 18, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (badge != null) Text(badge!, style: text.labelLarge?.copyWith(color: const Color(0xffc4edd8))),
                if (companion != null) Align(alignment: AlignmentDirectional.centerEnd, child: companion),
                Text(title, style: text.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
                if (detail != null) Text(detail!, style: text.bodyMedium?.copyWith(color: const Color(0xffe4f4eb))),
                if (actions != null) Padding(padding: const EdgeInsets.only(top: 8), child: actions),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Terrain extends CustomPainter {
  const _Terrain(this.terrain);
  final int terrain;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 400, size.height / 210);
    const skies = [Color(0xff174d47), Color(0xff334364), Color(0xff51405b), Color(0xff244956)];
    final paint = Paint()..color = skies[terrain % skies.length];
    canvas.drawRect(const Rect.fromLTWH(0,0,400,210), paint);
    paint.color = const Color(0xfff2b776);
    canvas.drawCircle(const Offset(65,54), 26, paint);
    void ridge(List<Offset> points, Color color) {
      final path = Path()..moveTo(0,210);
      for (final p in points) { path.lineTo(p.dx,p.dy); }
      path.lineTo(400,210); path.close();
      canvas.drawPath(path,paint..color=color);
    }
    ridge(const [Offset(0,74),Offset(51,48),Offset(80,68),Offset(113,34),Offset(189,91),Offset(244,62),Offset(340,98),Offset(400,76)],const Color(0xff408278));
    ridge(const [Offset(0,93),Offset(72,66),Offset(133,98),Offset(203,71),Offset(310,112),Offset(400,88)],const Color(0xff286354));
    for (int i=0;i<24;i++) {
      final x=i*18.0;
      final y=87+(i*13%21);
      final tree=Path()..moveTo(x,y-15)..lineTo(x-7,y+8)..lineTo(x+7,y+8)..close();
      canvas.drawPath(tree,paint..color=const Color(0xff245446));
    }
    final hill=Path()..moveTo(0,112)..cubicTo(83,72,129,132,212,101)..quadraticBezierTo(325,67,400,106)..lineTo(400,210)..lineTo(0,210)..close();
    canvas.drawPath(hill,paint..color=const Color(0xff123e39));
    canvas.drawRect(const Rect.fromLTWH(0,0,400,210), Paint()..shader=const LinearGradient(begin: Alignment.centerLeft,end: Alignment.centerRight,colors:[Color(0x00153030),Color(0xb810302f),Color(0xef10302f)]).createShader(const Rect.fromLTWH(0,0,400,210)));
    canvas.restore();
  }
  @override
  bool shouldRepaint(_Terrain old) => terrain != old.terrain;
}
