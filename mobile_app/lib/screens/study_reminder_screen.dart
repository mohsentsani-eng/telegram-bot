import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/apex_components.dart';

typedef ReminderSuggestion = ({String message, DateTime? at});

ReminderSuggestion suggestReminder(DateTime now, {required Iterable<DateTime> meetings,
    required int unfinished, required bool reported}) {
  final upcoming = meetings.where((m) => m.isAfter(now.add(const Duration(minutes: 1))) &&
      !m.isAfter(now.add(const Duration(hours: 24)))).toList()..sort();
  if (upcoming.isNotEmpty) {
    final before = upcoming.first.subtract(const Duration(minutes: 10));
    return (message: 'جلسهٔ مشاوره نزدیک است. زمانی برای آماده شدن کنار بگذار.',
      at: before.isAfter(now) ? before : now.add(const Duration(minutes: 1)));
  }
  if (unfinished > 0) return (message: 'برای ${fa(unfinished)} تکلیف باقی‌مانده، یک نوبت کوتاه در نظر بگیر.', at: null);
  return (message: reported ? 'مطالعه ثبت شده است. اگر مایل بودی، برای مرور بعدی یادآور بگذار.'
      : 'امروز هنوز گزارشی ثبت نکرده‌ای. زمانی برای بررسی و ثبت مطالعه انتخاب کن.', at: null);
}

class StudyReminderScreen extends StatefulWidget {
  const StudyReminderScreen({super.key, required this.scope, required this.suggestion});
  final String scope;
  final ReminderSuggestion suggestion;

  @override
  State<StudyReminderScreen> createState() => _StudyReminderScreenState();
}

class _StudyReminderScreenState extends State<StudyReminderScreen> with WidgetsBindingObserver {
  static const _channel = MethodChannel('apex360/focus');
  late int _minutes = widget.suggestion.at == null ? 30 : 0;
  bool _enabled = true, _busy = true, _allowed = true, _exact = true;
  String _sound = 'calm';
  int _before=10,_late=5,_reviewHour=17;
  Future<void> _options() async {
    final values = await _channel.invokeMapMethod<String, dynamic>('planOptions');
    if (!mounted || values == null) return;
    setState(() {
      _before=values['before'] as int? ?? 10;
      _late=values['late'] as int? ?? 5;
      _reviewHour=values['reviewHour'] as int? ?? 17;
      _enabled = values['enabled'] == true;
      _sound = values['sound'] as String? ?? 'calm';
      _allowed = values['allowed'] == true;
      _exact = values['exact'] == true;
    });
  }

  Future<void> _change({int? before,int? late,int? hour,bool? enabled, String? sound, bool pick = false, bool preview = false}) async {
    if (_busy) return;
    setState(() { _busy = true; _notice = null; });
    try {
      if (pick) {
        await _channel.invokeMethod('planSound');
      } else if (preview) {
        final playing = await _channel.invokeMethod<bool>('planPreview');
        if (playing != true && mounted) setState(() => _notice = 'پیش‌شنیدن این صدا روی دستگاه ممکن نشد.');
      } else {
        await _channel.invokeMethod('planSet', {'before':before??_before,'late':late??_late,'reviewHour':hour??_reviewHour,'enabled':enabled ?? _enabled, 'sound':sound ?? _sound});
        if (enabled == true) await _channel.invokeMethod('permission');
      }
      await _options();
    } catch (_) {
      if (mounted) setState(() => _notice = 'این تنظیم روی دستگاه در دسترس نیست.');
    } finally { if (mounted) setState(() => _busy = false); }
  }
  DateTime? _at;
  String? _notice;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy) _load();
  }

  Future<void> _load() async {
    try {
      await _options();
      final time = await _channel.invokeMethod<int>('studyStatus', {'scope': widget.scope});
      final at = DateTime.fromMillisecondsSinceEpoch(time ?? 0);
      if (mounted) setState(() => _at = at.isAfter(DateTime.now()) ? at : null);
    } catch (_) {
      if (mounted) setState(() => _notice = 'یادآور دستگاه در دسترس نیست.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _update({bool cancel = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final now = DateTime.now();
      final at = cancel ? null : _minutes == 0 ? widget.suggestion.at : now.add(Duration(minutes: _minutes));
      if (!cancel && (at == null || !at.isAfter(now))) {
        setState(() => _notice = 'زمان پیشنهادی گذشته است. یک زمان تازه انتخاب کن.');
        return;
      }
      final args = {'scope': widget.scope, 'at': at?.millisecondsSinceEpoch};
      var result = await _channel.invokeMethod<String>('studyUpdate', args);
      if (result == 'denied') {
        await _channel.invokeMethod<bool>('permission');
        result = await _channel.invokeMethod<String>('studyUpdate', args);
      }
      if (!mounted) return;
      setState(() {
        if (result == 'scheduled' || result == 'off') _at = at;
        _notice = switch (result) {
          'scheduled' => 'یادآور روی دستگاه تنظیم شد.',
          'off' => 'یادآور لغو شد.',
          _ => 'مجوز اعلان یا کانال یادآوری را در تنظیمات اندروید فعال کن.',
        };
      });
    } catch (_) {
      if (mounted) setState(() => _notice = 'تغییر یادآور ممکن نشد.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('یادآور مطالعه')),
    body: ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom), children: [
      SwitchListTile(title: const Text('یادآوری برنامه‌ها'), value: _enabled,
        subtitle: Text('${fa(_before)} دقیقه پیش از شروع، سر وقت، پس از ${fa(_late)} دقیقه تأخیر و موقع پایان'),
        onChanged: _busy ? null : (v) => _change(enabled:v)),
      ExpansionTile(title:const Text('زمان‌بندی اعلان‌ها'),children:[
        for(final setting in [
          ('پیش از شروع',_before,[5,10,15,20,30,45,60],(int v)=>_change(before:v)),
          ('اگر شروع نکردم',_late,[1,3,5,10,15],(int v)=>_change(late:v)),
          ('مرور تکالیف بدون ساعت',_reviewHour,List<int>.generate(24,(i)=>i),(int v)=>_change(hour:v)),
        ])ListTile(title:Text(setting.$1),trailing:DropdownButton<int>(
          value:setting.$2,menuMaxHeight:300,
          items:[for(final v in setting.$3)DropdownMenuItem(value:v,child:Text(
            setting.$3.length==24?'ساعت ${fa(v)}':'${fa(v)} دقیقه'))],
          onChanged:_busy?null:(v){if(v!=null)setting.$4(v);})),
        const Text('اگر زمان تأخیر به پایان نوبت برسد، اعلان تأخیر حذف می‌شود.'),
      ]),
      if (!_allowed || !_exact) ListTile(title: Text(!_allowed ? 'اجازهٔ اعلان در گوشی بسته است' : 'زمان اعلان ممکن است کمی جابه‌جا شود'),
        trailing: TextButton(onPressed: () async {
          if (!_allowed) await _channel.invokeMethod('permission');
          await _options();
          if (!_exact || !_allowed) await _channel.invokeMethod('settings');
        }, child: const Text('تنظیمات گوشی'))),
      ListTile(title: const Text('صدای یادآوری'), subtitle: Text(switch (_sound) {
        'calm' => 'آهنگ آرام آپکس', 'persian' => 'گفتار فارسی آفلاین · مصنوعی', 'silent' => 'بی‌صدا', 'default' => 'صدای معمول گوشی', _ => 'صدای انتخابی گوشی'}),
        trailing: IconButton(tooltip: 'پیش‌شنیدن', onPressed: _busy || _sound == 'silent' ? null : () => _change(preview:true),
          icon: const Icon(Icons.volume_up_outlined))),
      Wrap(spacing: 8, children: [
        TextButton(onPressed: _busy ? null : () => _change(sound:'calm'), child: const Text('آهنگ آرام')),
        TextButton(onPressed: _busy ? null : () => _change(sound:'persian'), child: const Text('گفتار فارسی')),
        TextButton(onPressed: _busy ? null : () => _change(pick:true), child: const Text('انتخاب صدا')),
        TextButton(onPressed: _busy ? null : () => _change(sound:'default'), child: const Text('صدای معمول')),
        TextButton(onPressed: _busy ? null : () => _change(sound:'silent'), child: const Text('بی‌صدا')),
      ]),
      if (_sound == 'persian')
        const Text('این صدای رایانه‌ای روی گوشی پخش می‌شود. برای شنیدن، بلندگو را بزن.'),
      const Text('برای صدای خودت، ضبط کوتاهت را از صداهای اعلان گوشی انتخاب کن.'),
      const Divider(),
      Text('یادآور جداگانه', style: Theme.of(context).textTheme.titleMedium),
      Text(widget.suggestion.message),
      Wrap(spacing: 8, children: [
        if (widget.suggestion.at != null) ChoiceChip(label: const Text('پیش از جلسه'),
          selected: _minutes == 0, onSelected: (_) => setState(() => _minutes = 0)),
        for (final m in [1, 15, 30, 60]) ChoiceChip(label: Text('${fa(m)} دقیقه دیگر'),
          selected: _minutes == m, onSelected: (_) => setState(() => _minutes = m)),
      ]),
      if (_at != null) Text('زمان یادآور: ${fa(TimeOfDay.fromDateTime(_at!).format(context))}'),
      Wrap(alignment: WrapAlignment.center, spacing: 12, children: [
        FilledButton(onPressed: _busy || !_enabled ? null : () => _update(), child: const Text('تنظیم یادآور')),
        if (_at != null) TextButton(onPressed: _busy ? null : () => _update(cancel: true), child: const Text('لغو یادآور')),
      ]),
      if (_notice != null) Text(_notice!),
    ]),
  );
}
