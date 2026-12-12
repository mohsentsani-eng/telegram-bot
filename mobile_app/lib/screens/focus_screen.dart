import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/focus_session.dart';
import '../theme/apex_components.dart';
import '../theme/apex_motion.dart';
import 'apex_dashboard.dart';
import '../theme/world_scene.dart';

class FocusScreen extends StatefulWidget {
  const FocusScreen(
      {super.key,
      required this.scope,
      this.challenge = false,
      this.initialMinutes,
      this.transient = false,
      this.autoStart = false,
      this.intendedTask, this.onStarted, this.onSubjectTransferred});

  final String scope;
  final bool challenge;
  final int? initialMinutes;
  final bool transient, autoStart;

  final Future<void> Function(String? subject)? onStarted;
  final String? intendedTask;
  final ValueChanged<String>? onSubjectTransferred;

  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> with WidgetsBindingObserver {
  late final Future<SharedPreferences> _prefs;
  FocusSession? _session;
  Timer? _ticker;
  late String? _subject = widget.intendedTask;
  late int _minutes = widget.challenge ? 5 : widget.initialMinutes ?? 25;
  bool _busy = true;
  bool _loadFailed = false;
  bool _roomLit = false;

  static const _alarm = MethodChannel('apex360/focus');
  String? _alarmStatus;
  bool get _deviceAlarm => !widget.transient && !kIsWeb && Platform.isAndroid;

  Future<void> _updateAlarm(FocusSession? session) async {
    if (!_deviceAlarm) return;
    try {
      final status = await _alarm.invokeMethod<String>('update',
        {'scope': widget.scope, 'at': session?.endsAt?.millisecondsSinceEpoch});
      if (mounted) setState(() => _alarmStatus = status);
    } on MissingPluginException {
      if (mounted) setState(() => _alarmStatus = 'unavailable');
    } on PlatformException {
      if (mounted) setState(() => _alarmStatus = 'unavailable');
    }
  }

  Future<void> _configureReminder() async {
    try {
      if (_alarmStatus == 'denied') {
        final allowed = await _alarm.invokeMethod<bool>('permission');
        if (allowed == true) {
          if (mounted && (_session?.remaining(DateTime.now()) ?? 0) > 0) await _updateAlarm(_session);
          return;
        }
      }
      await _alarm.invokeMethod<void>('settings');
    } on PlatformException {
      if (mounted) setState(() => _alarmStatus = 'unavailable');
    }
  }

  String get _key => 'apex360_focus_v1_${widget.scope}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.transient) {
      _busy = false;
      if (widget.autoStart) {
        _session = FocusSession.start(_minutes, DateTime.now(), subject: _subject);
        _refreshTicker();
      }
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
        _subject = session?.subject ?? _subject;
        _busy = false;
      });
      _refreshTicker();
      if (session?.endsAt != null && session!.remaining(DateTime.now()) > 0) await _updateAlarm(session);
      if (session == null && widget.autoStart) {
        await _persist(FocusSession.start(_minutes, DateTime.now(), subject: _subject));
      }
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
      if (!_busy && _session?.endsAt != null && _session!.remaining(DateTime.now()) > 0) {
        unawaited(_updateAlarm(_session));
      }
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
      if (next?.endsAt != null && _session == null && widget.onStarted != null) {
        await widget.onStarted!(next?.subject);
      }
      if (next?.endsAt != _session?.endsAt || next == null) await _updateAlarm(next);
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
        title: Text(widget.challenge ? 'مطالعهٔ پنج‌دقیقه‌ای' : 'محیط تمرکز'),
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
            const Text('درس را انتخاب کن. با صفحهٔ خاموش هم زمان ثبت می‌شود و انتقال به گزارش اختیاری است.'),
            DropdownButtonFormField<String>(key: ValueKey(_subject), initialValue: _subject,
              decoration: const InputDecoration(labelText: 'درس این نوبت'),
              items: [for (final name in {if (_subject != null) _subject!, 'ریاضی','علوم تجربی','فارسی','عربی','انگلیسی','فیزیک','شیمی','زیست‌شناسی','انسانی','سایر دروس'})
                DropdownMenuItem(value: name, child: Text(name))],
              onChanged: _busy ? null : (value) async {
                if (value == null) return;
                if (session != null && !await _persist(session.withSubject(value))) return;
                if (mounted) setState(() => _subject = value);
              }),
            ExpansionTile(title: const Text('راهنمای زمان‌سنج'), children: const [
              Padding(padding: EdgeInsets.all(12), child: Text(
                'مدت را انتخاب کن و شروع را بزن. خاموش کردن صفحه زمان را متوقف نمی‌کند. برای استراحت مکث کن. با «انتقال به گزارش»، دقیقه‌های کاملِ سپری‌شده وارد فرم می‌شوند. پس از بررسی، گزارش را ثبت کن.')),
            ]),
            if (running && _alarmStatus == 'exact') const Text('اعلان پایان مطالعه تنظیم شد.'),
            if (running && (_alarmStatus == 'denied' || _alarmStatus == 'approx'))
              TextButton(onPressed: _configureReminder, child: Text(_alarmStatus == 'denied'
                ? 'فعال کردن اعلان پایان مطالعه' : 'اعلان ممکن است دیر برسد · تنظیم زمان دقیق')),
            if (running && _alarmStatus == 'unavailable') const Text('اعلان دستگاه در دسترس نیست. زمان‌سنج ادامه دارد.'),
            if (widget.intendedTask case final task?)
              Card(
                child: ListTile(
                  leading: const SubjectMark('مطالعه'),
                  title:
                      Text(task, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: const Text('تکلیف این نوبت'),
                ),
              ),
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
            const SizedBox(height: 16),
            if (session != null && !complete)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  running
                      ? 'اگر حواست پرت شد، به همان جمله یا سؤال برگرد.'
                      : 'هر وقت آماده بودی ادامه بده.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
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
                              FocusSession.start(_minutes, DateTime.now(), subject: _subject),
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
                          if (_subject != null) widget.onSubjectTransferred?.call(_subject!);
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
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: apexSurface(context, lit ? World.calendar : World.focus,
          lifted: true),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 30, 12, 14),
            child: Column(
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final diameter = math.min(198.0, constraints.maxWidth);
                    return Center(
                      child: SizedBox.square(
                        dimension: diameter,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: colors.surface,
                                boxShadow: [
                                  BoxShadow(
                                      color:
                                          colors.primary.withValues(alpha: .14),
                                      blurRadius: 18),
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
                                  color: colors.primary,
                                  backgroundColor: colors.outlineVariant,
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
                                    style: TextStyle(
                                        color: colors.onSurfaceVariant),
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
                                          color: colors.onSurface,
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
                    size: const Size(100, 84),
                    painter: _FocusSeedling(value),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.secondaryContainer,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            complete
                                ? 'این نوبت را کامل کردی. اگر خواستی یک نکته را از حافظه بگو و زمان را ثبت کن.'
                                : 'با هر دقیقه تمرکز، جوانهٔ تمرکز کمی بزرگ‌تر می‌شود.',
                            style:
                                TextStyle(color: colors.onSecondaryContainer),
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
              color: colors.primary,
              style: IconButton.styleFrom(backgroundColor: colors.surface),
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
