import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/focus_session.dart';
import '../theme/apex_components.dart';
import '../theme/apex_motion.dart';
import 'apex_dashboard.dart';

class FocusScreen extends StatefulWidget {
  const FocusScreen(
      {super.key,
      required this.scope,
      this.challenge = false,
      this.initialMinutes,
      this.transient = false});

  final String scope;
  final bool challenge;
  final int? initialMinutes;
  final bool transient;

  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> with WidgetsBindingObserver {
  late final Future<SharedPreferences> _prefs;
  FocusSession? _session;
  Timer? _ticker;
  late int _minutes = widget.challenge ? 5 : widget.initialMinutes ?? 25;
  bool _busy = true;
  bool _loadFailed = false;
  bool _roomLit = false;

  String get _key => 'apex360_focus_v1_${widget.scope}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.transient) {
      _busy = false;
    } else {
      _prefs = SharedPreferences.getInstance();
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final raw = (await _prefs).getString(_key);
      final session = raw == null ? null : FocusSession.decode(raw);
      if (!mounted) return;
      setState(() {
        _session = session;
        _busy = false;
      });
      _refreshTicker();
    } catch (_) {
      if (mounted)
        setState(() {
          _busy = false;
          _loadFailed = true;
        });
    }
  }

  void _refreshTicker() {
    _ticker?.cancel();
    if (_session?.endsAt == null || _session!.remaining(DateTime.now()) == 0) {
      return;
    }
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (ModalRoute.of(context)?.isCurrent == false) return;
      setState(() {});
      if (_session!.remaining(DateTime.now()) == 0) timer.cancel();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() {});
      _refreshTicker();
    } else {
      _ticker?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    super.dispose();
  }

  Future<bool> _persist(FocusSession? next) async {
    if (_busy) return false;
    if (widget.transient) {
      setState(() => _session = next);
      _refreshTicker();
      return true;
    }
    setState(() => _busy = true);
    try {
      final prefs = await _prefs;
      final saved = next == null
          ? await prefs.remove(_key)
          : await prefs.setString(_key, next.encode());
      if (!saved) throw StateError('Focus session could not be saved');
      if (!mounted) return false;
      setState(() => _session = next);
      _refreshTicker();
      return true;
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('ذخیرهٔ وضعیت تمرکز ممکن نشد. دوباره تلاش کن.'),
          ),
        );
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _discard() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('زمان‌سنج را بازنشانی کنیم؟'),
        content: const Text('زمان این نوبت از زمان‌سنج پاک می‌شود.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('ادامهٔ نوبت'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('بازنشانی'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) await _persist(null);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final session = _session;
    final remaining = session?.remaining(now) ?? _minutes * 60;
    final elapsed = session?.elapsedMinutes(now) ?? 0;
    final complete = session != null && remaining == 0;
    final running = session?.endsAt != null && !complete;
    final clock = fa(
      '${(remaining ~/ 60).toString().padLeft(2, '0')}:${(remaining % 60).toString().padLeft(2, '0')}',
    );
    final progress = session == null
        ? 0.0
        : (1 - remaining / session.total).clamp(0, 1).toDouble();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.challenge ? 'چالش پنج‌دقیقه‌ای' : 'محیط تمرکز'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_loadFailed)
            const ApexSection(
              'خواندن زمان‌سنج ممکن نشد',
              detail: 'صفحه را دوباره باز کن.',
            )
          else if (_busy && session == null)
            const LinearProgressIndicator()
          else ...[
            _FocusRoom(
              clock: clock,
              progress: progress,
              running: running,
              complete: complete,
              started: session != null,
              lit: _roomLit,
              onToggleLight: () => setState(() => _roomLit = !_roomLit),
              onToggle: session == null || complete || _busy
                  ? null
                  : () {
                      final now = DateTime.now();
                      _persist(
                          running ? session.pause(now) : session.resume(now));
                    },
            ),
            const SizedBox(height: 26),
            if (session == null) ...[
              if (!widget.challenge)
                MinuteChoices(
                  selected: _minutes,
                  onSelect: (minutes) => setState(() => _minutes = minutes),
                ),
              const SizedBox(height: 12),
              MotionPress(
                  enabled: !_busy,
                  child: FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _persist(
                              FocusSession.start(_minutes, DateTime.now()),
                            ),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('شروع تمرکز'),
                  )),
            ] else ...[
              if (elapsed > 0)
                OutlinedButton.icon(
                  icon: const Icon(Icons.edit_note),
                  label: Text('انتقال ${fa(elapsed)} دقیقه به گزارش'),
                  onPressed: _busy
                      ? null
                      : () async {
                          if (!await _persist(null) || !context.mounted) return;
                          Navigator.of(context).pop(elapsed);
                        },
                ),
              TextButton(
                onPressed: _busy ? null : _discard,
                child: const Text('بازنشانی زمان‌سنج'),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _FocusRoom extends StatelessWidget {
  const _FocusRoom({
    required this.clock,
    required this.progress,
    required this.running,
    required this.complete,
    required this.started,
    required this.onToggle,
    required this.lit,
    required this.onToggleLight,
  });

  final String clock;
  final double progress;
  final bool running, complete, started, lit;
  final VoidCallback? onToggle;
  final VoidCallback onToggleLight;

  @override
  Widget build(BuildContext context) {
    final status = complete
        ? 'نوبت تمرکز کامل شد'
        : running
            ? 'در حال مطالعه'
            : started
                ? 'مکث کوتاه'
                : 'آمادهٔ تمرکز';
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: Stack(
        children: [
          const Positioned.fill(
            child: Image(
              image: AssetImage('assets/worlds/focus-room.webp'),
              fit: BoxFit.cover,
              excludeFromSemantics: true,
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x380c1033),
                    Color(0x000c1033),
                    Color(0xf0131033)
                  ],
                  stops: [0, .63, 1],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: lit ? 1 : 0,
                duration: motionDuration(context, 350),
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(.83, .25),
                      radius: .72,
                      colors: [Color(0x5fffb960), Color(0x00ffb960)],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (running && !MediaQuery.disableAnimationsOf(context))
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: MotionBeat(
                    event: clock,
                    milliseconds: 1000,
                    child: const SizedBox.expand(),
                    builder: (_, phase, child) => CustomPaint(
                      painter: _WindowRain(phase),
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 38, 12, 14),
            child: Column(
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final diameter = math.min(232.0, constraints.maxWidth);
                    return Center(
                      child: SizedBox.square(
                        dimension: diameter,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Color(0xe319153f),
                                boxShadow: [
                                  BoxShadow(
                                      color: Color(0x98675cff), blurRadius: 24),
                                ],
                              ),
                            ),
                            Semantics(
                              container: true,
                              child: TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0.0, end: progress),
                                duration: motionDuration(context, 280),
                                builder: (_, value, __) =>
                                    CircularProgressIndicator(
                                  value: value,
                                  strokeWidth: 7,
                                  strokeCap: StrokeCap.round,
                                  color: const Color(0xffc7fa85),
                                  backgroundColor: const Color(0xffa997f1),
                                  semanticsLabel: 'پیشرفت نوبت تمرکز',
                                ),
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.all(diameter * .13),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    status,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Color(0xffeee6ff)),
                                  ),
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        clock,
                                        textDirection: TextDirection.ltr,
                                        style: Theme.of(context)
                                            .textTheme
                                            .displaySmall
                                            ?.copyWith(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures()
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (started && !complete)
                                    MotionPress(
                                      enabled: onToggle != null,
                                      child: IconButton.filledTonal(
                                        onPressed: onToggle,
                                        tooltip:
                                            running ? 'مکث' : 'ادامهٔ تمرکز',
                                        icon: Icon(running
                                            ? Icons.pause_rounded
                                            : Icons.play_arrow_rounded),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: progress),
                  duration: motionDuration(context, 480),
                  builder: (_, value, __) => CustomPaint(
                    size: const Size(130, 110),
                    painter: _FocusSeedling(value),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xffd9c2f5),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            complete
                                ? 'خوب پیش رفتی! می‌توانی زمان مطالعه را به گزارش منتقل کنی.'
                                : 'با هر دقیقه تمرکز، جوانهٔ آوا کمی بزرگ‌تر می‌شود.',
                            style: const TextStyle(color: Color(0xff23163c)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AvaCompanion(
                        celebrating: complete, focused: running, size: 74),
                  ],
                ),
              ],
            ),
          ),
          PositionedDirectional(
            top: 4,
            end: 4,
            child: IconButton(
              tooltip: lit ? 'خاموش کردن نور صحنه' : 'روشن کردن نور صحنه',
              onPressed: onToggleLight,
              color: const Color(0xfff1deff),
              style: IconButton.styleFrom(
                  backgroundColor: const Color(0xcf262040)),
              icon: Icon(
                  lit ? Icons.light_mode_rounded : Icons.light_mode_outlined),
            ),
          ),
        ],
      ),
    );
  }
}

class _FocusSeedling extends CustomPainter {
  const _FocusSeedling(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final root = Offset(size.width / 2, size.height - 16);
    final bed = Rect.fromCenter(center: root, width: 105, height: 24);
    canvas.drawOval(
      bed.inflate(5),
      Paint()
        ..color = const Color(0xddffab49)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawOval(bed, Paint()..color = const Color(0xff502d25));
    canvas.drawOval(
      bed.deflate(2),
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xff2b1823), Color(0xff79451f), Color(0xfff0a849)],
          stops: [0, .79, 1],
        ).createShader(bed),
    );
    final height = 22 + 36 * progress;
    final tip = root.translate(4, -height);
    canvas.drawPath(
      Path()
        ..moveTo(root.dx, root.dy)
        ..quadraticBezierTo(
            root.dx - 8, root.dy - height * .48, tip.dx, tip.dy),
      Paint()
        ..color = const Color(0xff95d94a)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3,
    );
    _leaf(canvas, tip.translate(-3, 5), -1, 16 + 17 * progress);
    _leaf(canvas, tip, 1, 19 + 14 * progress);
    if (progress >= .38) {
      _leaf(canvas, root.translate(-2, -height * .45), -1, 13 + 13 * progress);
    }
  }

  void _leaf(Canvas canvas, Offset base, double side, double length) {
    final end = base.translate(side * length, -length * .6);
    final leaf = Path()
      ..moveTo(base.dx, base.dy)
      ..quadraticBezierTo(base.dx, end.dy - length * .35, end.dx, end.dy)
      ..quadraticBezierTo(
          end.dx - side * length * .2, base.dy + 3, base.dx, base.dy)
      ..close();
    canvas.drawPath(
      leaf,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xffdefa75), Color(0xff438b36)],
        ).createShader(leaf.getBounds()),
    );
    canvas.drawLine(base, end, Paint()..color = const Color(0x88dffa8a));
  }

  @override
  bool shouldRepaint(_FocusSeedling oldDelegate) =>
      oldDelegate.progress != progress;
}

class _WindowRain extends CustomPainter {
  const _WindowRain(this.phase);

  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final rain = Paint()
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;
    for (var index = 0; index < 18; index++) {
      final travel = (index * .271 + phase) % 1;
      final x = size.width * (.14 + (index * .137 % 1) * .70);
      final y = size.height * (.07 + travel * .59);
      rain.color = const Color(0xff9ec8ff).withValues(
        alpha: .35 * math.sin(math.pi * travel),
      );
      canvas.drawLine(Offset(x, y), Offset(x - 2, y + 9), rain);
    }
  }

  @override
  bool shouldRepaint(_WindowRain oldDelegate) => oldDelegate.phase != phase;
}
