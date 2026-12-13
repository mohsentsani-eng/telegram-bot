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
import '../theme/summit.dart';

class FocusScreen extends StatefulWidget {
  const FocusScreen(
      {super.key,
      required this.scope,
      this.challenge = false,
      this.initialMinutes,
      this.transient = false,
      this.autoStart = false,
      this.intendedTask,this.taskRef,this.taskDay,this.onSessionTransferred, this.onStarted, this.onSubjectTransferred});

  final String scope;
  final bool challenge;
  final int? initialMinutes;
  final bool transient, autoStart;

  final Future<void> Function(String? subject)? onStarted;
  final String? intendedTask,taskRef,taskDay;
  final ValueChanged<FocusSession>? onSessionTransferred;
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
        _session = _startSession();
        _refreshTicker();
      }
    } else {
      _prefs = SharedPreferences.getInstance();
      _load();
    }
  }

  FocusSession _startSession()=>FocusSession.start(_minutes,DateTime.now(),subject:_subject,
    ref:_subject==widget.intendedTask?widget.taskRef:null,day:_subject==widget.intendedTask?widget.taskDay:null);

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
        await _persist(_startSession());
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
    final dockChoices = MediaQuery.sizeOf(context).height >= 540 &&
        MediaQuery.textScalerOf(context).scale(14) <= 23;
    final durations = MinuteChoices(
      selected: _minutes, onSelect: (minutes) => setState(() => _minutes = minutes));
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.challenge ? 'مطالعهٔ پنج‌دقیقه‌ای' : 'محیط تمرکز'),
      ),
      bottomNavigationBar: _loadFailed || _busy && session == null || session != null && elapsed == 0
          ? null : SafeArea(top:false,minimum:const EdgeInsets.fromLTRB(16,6,16,14),
              child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                if (session == null && !widget.challenge && dockChoices) durations,
                session==null ? MotionPress(
                  enabled: !_busy,
                  child: FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _persist(
                              _startSession(),
                            ),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('شروع تمرکز'),
                  )) : FilledButton.icon(
                  icon: const Icon(Icons.edit_note),
                  label: Text('انتقال ${fa(elapsed)} دقیقه به گزارش'),
                  onPressed: _busy
                      ? null
                      : () async {
                          if (!await _persist(null) || !context.mounted) return;
                          widget.onSessionTransferred?.call(session);
                          if (_subject != null) widget.onSubjectTransferred?.call(_subject!);
                          Navigator.of(context).pop(elapsed);
                        },
                )])),
      body: SafeArea(top:false, child:ListView(
        padding: const EdgeInsets.fromLTRB(16,12,16,28),
        children: [
          if (_loadFailed)
            const ApexSection(
              'خواندن زمان‌سنج ممکن نشد',
              detail: 'صفحه را دوباره باز کن.',
            )
          else if (_busy && session == null)
            const LinearProgressIndicator()
          else ...[
            DropdownButtonFormField<String>(key: ValueKey(_subject), initialValue: _subject,
              isExpanded: true,
              decoration: InputDecoration(labelText: widget.intendedTask == null ? 'درس این نوبت' : 'تکلیف این نوبت'),
              items: [for (final name in {if (_subject != null) _subject!, 'ریاضی','علوم تجربی','فارسی','عربی','انگلیسی','فیزیک','شیمی','زیست‌شناسی','انسانی','سایر دروس'})
                DropdownMenuItem(value: name, child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis))],
              onChanged: _busy ? null : (value) async {
                if (value == null) return;
                if (session != null && !await _persist(session.withSubject(value))) return;
                if (mounted) setState(() => _subject = value);
              }),
            const SizedBox(height: 14),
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
            if (session == null && !widget.challenge && !dockChoices) durations,
            if (session != null) ...[
              TextButton(
                onPressed: _busy ? null : _discard,
                child: const Text('بازنشانی زمان‌سنج'),
              ),
            ],
            ExpansionTile(title: const Text('راهنمای زمان‌سنج'), children: const [
              Padding(padding: EdgeInsets.all(12), child: Text(
                'با صفحهٔ خاموش هم زمان ثبت می‌شود. برای استراحت مکث کن. در پایان، دقیقه‌های کامل را به گزارش بفرست و تأیید کن.')),
            ]),
            if (running && _alarmStatus == 'exact') const Text('اعلان پایان مطالعه تنظیم شد.'),
            if (running && (_alarmStatus == 'denied' || _alarmStatus == 'approx'))
              TextButton(onPressed: _configureReminder, child: Text(_alarmStatus == 'denied'
                ? 'فعال کردن اعلان پایان مطالعه' : 'اعلان ممکن است دیر برسد · تنظیم زمان دقیق')),
            if (running && _alarmStatus == 'unavailable') const Text('اعلان دستگاه در دسترس نیست. زمان‌سنج ادامه دارد.'),
          ],
        ],
      ),
    ));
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
    final compact = MediaQuery.sizeOf(context).height < 710;
    return Summit(
      sunset:lit, focus:true,
      child: Stack(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(12, compact ? 16 : 30, 12, 14),
            child: Column(
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final diameter = math.min(compact ? 196.0 : 226.0, constraints.maxWidth);
                    return Center(
                      child: SizedBox.square(
                        dimension: diameter,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: colors.surface.withValues(alpha:.96),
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
                                  strokeWidth: 8,
                                  strokeCap: StrokeCap.round,
                                  color: colors.secondary,
                                  backgroundColor: colors.secondaryContainer,
                                  semanticsLabel: 'پیشرفت نوبت تمرکز',
                                ),
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.all(diameter * .105),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Flexible(child: Text(
                                    status,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: colors.onSurfaceVariant),
                                  )),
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
                Semantics(
                  label: 'رشد گیاه، ${fa((progress * 100).round())} درصد',
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: progress),
                    curve: Curves.easeInOut,
                    duration: motionDuration(context, 740),
                    builder: (_, value, __) => SizedBox(
                      height: compact ? 80 : 116,
                      child: FittedBox(child:MotionBeat(
                        event:(value*4).floor(),playOnMount:false,milliseconds:920,
                        builder:(_,phase,child)=>Transform.rotate(
                          angle:.095*math.sin(phase*math.pi*2)*(1-phase),
                          alignment:Alignment.bottomCenter,child:child),
                        child:CustomPaint(size:const Size(188,116),painter:_FocusSeedling(value,colors)),
                      )),
                    ),
                  ),
                ),
                Container(
                  decoration:BoxDecoration(color:colors.surface.withValues(alpha:.95),
                    borderRadius:BorderRadius.circular(18)),
                  padding:const EdgeInsets.all(6),
                  child:Row(children: [
                  AvaCompanion(celebrating: complete, focused: running, size: 40, interactive: false),
                  const SizedBox(width: 10),
                  Expanded(child: Text(
                    complete ? 'نوبتت کامل شد. وقت ثبت تلاش امروزت است.'
                      : !started ? 'با چند دقیقه شروع کن.'
                      : !running ? 'هر وقت آماده بودی ادامه بده.'
                      : progress >= .75 ? 'تا شکوفه دادن راهی نمانده.'
                      : progress >= .4 ? 'جوانه‌ات برگ تازه داده. ادامه بده!'
                      : 'با تمرکز تو، این جوانه رشد می‌کند.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  )),
                ])),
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
  const _FocusSeedling(this.progress, this.colors);
  final double progress;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final root = Offset(size.width / 2, size.height - 21);
    final height = 28 + 44 * progress;
    final tip = root.translate(5 * math.sin(progress * math.pi), -height);
    final pot = Rect.fromCenter(center: root.translate(0, 7), width: 41, height: 22);
    canvas.drawOval(Rect.fromCenter(center: root.translate(0, 17), width: 72, height: 7),
        Paint()..color = colors.secondary.withValues(alpha: .18));
    final stem = Paint()..color = const Color(0xff208661)
      ..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeWidth = 3.5;
    canvas.drawPath(Path()..moveTo(root.dx, root.dy)
        ..quadraticBezierTo(root.dx - 8, root.dy - height * .48, tip.dx, tip.dy), stem);
    canvas.drawRRect(RRect.fromRectAndCorners(pot,
        bottomLeft: const Radius.circular(12), bottomRight: const Radius.circular(12)),
        Paint()..shader = const LinearGradient(colors: [Color(0xfff29b55), Color(0xffdc653c)]).createShader(pot));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: root.translate(0,-3),
        width: 47, height: 8), const Radius.circular(4)), Paint()..color = const Color(0xffffb768));
    _leaf(canvas, tip.translate(-2, 5), -1, 21 + 11 * progress);
    _leaf(canvas, tip, 1, 24 + 8 * progress);
    for (final (index, threshold) in [.24, .51, .71].indexed) {
      final growth = ((progress - threshold) / .2).clamp(0.0, 1.0);
      if (growth > 0) {
        _leaf(canvas, root.translate(-3, -height * (.32 + .14 * index)),
            index.isEven ? -1 : 1, (34 - index * 3) * growth);
      }
    }
    final bloom = ((progress - .82) / .18).clamp(0.0, 1.0);
    if (bloom > 0) {
      final center = tip.translate(0, -6);
      for (int i=0;i<7;i++){
        final pos=center+Offset.fromDirection(math.pi*i/6,30+10*bloom);
        canvas.drawCircle(pos,2.4*bloom,Paint()..color=const Color(0xffffda63));
      }
      for (var i = 0; i < 6; i++) {
        canvas.drawCircle(center + Offset.fromDirection(i * math.pi / 3, 7 * bloom),
            5.5 * bloom, Paint()..color = const Color(0xfffffcda));
      }
      canvas.drawCircle(center, 5.5 * bloom, Paint()..color = const Color(0xffffa326));
    }
  }

  void _leaf(Canvas canvas, Offset base, double side, double length) {
    final end = base.translate(side * length, -length * .6);
    final leaf = Path()
      ..moveTo(base.dx, base.dy)
      ..quadraticBezierTo(base.dx, end.dy - length * .35, end.dx, end.dy)
      ..quadraticBezierTo(end.dx - side * length * .2, base.dy + 3, base.dx, base.dy)
      ..close();
    canvas.drawPath(leaf, Paint()..shader = const LinearGradient(
      begin: Alignment.topCenter, end: Alignment.bottomCenter,
      colors: [Color(0xff8adf72), Color(0xff008363)]).createShader(leaf.getBounds()));
    canvas.drawLine(base, end, Paint()..color = const Color(0x99deffbf)..strokeWidth = 1.2);
  }

  @override
  bool shouldRepaint(_FocusSeedling oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.colors != colors;
}
