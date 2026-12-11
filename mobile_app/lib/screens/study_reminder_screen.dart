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

class _StudyReminderScreenState extends State<StudyReminderScreen> {
  static const _channel = MethodChannel('apex360/focus');
  late int _minutes = widget.suggestion.at == null ? 30 : 0;
  bool _voice = false, _busy = true;
  DateTime? _at;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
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
      final args = {'scope': widget.scope, 'at': at?.millisecondsSinceEpoch, 'voice': _voice};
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
    body: ListView(padding: const EdgeInsets.all(16), children: [
      Text(widget.suggestion.message),
      Wrap(spacing: 8, children: [
        if (widget.suggestion.at != null) ChoiceChip(label: const Text('پیش از جلسه'),
          selected: _minutes == 0, onSelected: (_) => setState(() => _minutes = 0)),
        for (final m in [1, 15, 30, 60]) ChoiceChip(label: Text('${fa(m)} دقیقه دیگر'),
          selected: _minutes == m, onSelected: (_) => setState(() => _minutes = m)),
      ]),
      SwitchListTile(title: const Text('گفتار فارسی'), subtitle: const Text('اعلان، یک یادآوری کوتاه را با صدای دستگاه پخش می‌کند.'),
        value: _voice, onChanged: _busy ? null : (v) => setState(() => _voice = v)),
      if (_at != null) Text('زمان یادآور: ${fa(TimeOfDay.fromDateTime(_at!).format(context))}'),
      FilledButton(onPressed: _busy ? null : () => _update(), child: const Text('تنظیم یادآور')),
      if (_at != null) TextButton(onPressed: _busy ? null : () => _update(cancel: true), child: const Text('لغو یادآور')),
      if (_notice != null) Text(_notice!),
    ]),
  );
}
