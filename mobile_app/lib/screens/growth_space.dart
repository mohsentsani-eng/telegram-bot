import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../theme/apex_components.dart';
import '../theme/world_scene.dart';

const reflectionPrompts = [
  (
    'تمرکز',
    'وقتی حواسم پرت شد، توانستم به کار برگردم.',
    'یک مزاحم را کنار بگذار و پنج دقیقه روی یک کار بمان.'
  ),
  (
    'اهمال‌کاری',
    'برای کاری که عقب افتاده بود، یک قدم کوچک برداشتم.',
    'اولین قدم را آن‌قدر کوچک کن که در دو دقیقه انجام شود.'
  ),
  (
    'انگیزه',
    'می‌دانستم چرا این کار برایم مهم است.',
    'یک دلیل شخصی برای انجام کار را در یک جمله بنویس.'
  ),
  (
    'اضطراب تحصیلی',
    'با وجود نگرانی، توانستم قدم اول را بردارم.',
    'پیش از شروع یک مکث کوتاه کن و فقط اولین قدم را انتخاب کن.'
  ),
  (
    'مهارت مطالعه',
    'آنچه یاد گرفتم بدون نگاه به جزوه به یاد آوردم.',
    'جزوه را ببند و یک نکته را با کلمات خودت بگو.'
  ),
  (
    'خودتنظیمی',
    'وقتی برنامه پیش نرفت، قدم بعدی را دوباره تنظیم کردم.',
    'یک هدف کوتاه انتخاب کن و بعد از انجام آن بررسی کن چه چیزی کمک کرد.'
  ),
];

class ReflectionScreen extends StatefulWidget {
  const ReflectionScreen({super.key, this.scope});
  final String? scope;

  @override
  State<ReflectionScreen> createState() => _ReflectionScreenState();
}

class _ReflectionScreenState extends State<ReflectionScreen> {
  static const _storage = FlutterSecureStorage();
  final _answers = <int, int>{};
  bool _busy = false;
  String? _notice;
  String get _key => 'apex_reflection_v1_${widget.scope}';

  @override
  void initState() {
    super.initState();
    if (widget.scope != null) _load();
  }

  Future<void> _load() async {
    _busy = true;
    try {
      final raw = await _storage.read(key: _key);
      if (raw != null && mounted) {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        _answers.addAll(
            map.map((key, value) => MapEntry(int.parse(key), value as int)));
      }
    } catch (_) {
      if (mounted) _notice = 'خواندن یادداشت خصوصی ممکن نشد.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _persist({bool erase = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (widget.scope != null) {
        if (erase) {
          await _storage.delete(key: _key);
        } else {
          await _storage.write(
              key: _key,
              value: jsonEncode(
                _answers.map((key, value) => MapEntry(key.toString(), value)),
              ));
        }
      }
      if (!mounted) return;
      setState(() {
        if (erase) _answers.clear();
        _notice = erase ? 'پاسخ‌ها پاک شدند.' : 'پاسخ‌ها در همین فضا ثبت شدند.';
      });
    } catch (_) {
      if (mounted) setState(() => _notice = 'ثبت پاسخ ممکن نشد.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('بازتاب خصوصی مطالعه')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const WorldScene(world: World.sanctuary, title: 'یک قدم برای هفتهٔ بعد'),
            const Text(
                'به هفتهٔ اخیر فکر کن. این خودسنجی برای انتخاب قدم بعدی است و نتیجهٔ بالینی ندارد. پاسخ‌ها برای مشاور یا والدین فرستاده نمی‌شوند.'),
            for (final (index, (title, question, action))
                in reflectionPrompts.indexed) ...[
              ApexSection(title),
              Text(question),
              Wrap(
                spacing: 8,
                children: [
                  for (final (value, label) in const [
                    (0, 'به‌ندرت'),
                    (1, 'گاهی'),
                    (2, 'بیشتر وقت‌ها')
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _answers[index] == value,
                      onSelected: _busy
                          ? null
                          : (_) => setState(() => _answers[index] = value),
                    ),
                ],
              ),
              if (_answers[index] case 0 || 1) Text(action),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                    onPressed:
                        _busy || _answers.isEmpty ? null : () => _persist(),
                    child: const Text('ذخیرهٔ پاسخ‌ها')),
                TextButton(
                    onPressed: _busy || _answers.isEmpty
                        ? null
                        : () => _persist(erase: true),
                    child: const Text('پاک کردن پاسخ‌ها')),
              ],
            ),
            if (_notice != null)
              Semantics(liveRegion: true, child: Text(_notice!)),
          ],
        ),
      );
}

class FamilySummaryScreen extends StatefulWidget {
  const FamilySummaryScreen(
      {super.key,
      required this.minutes,
      required this.tests,
      this.demo = false, this.planned = 0, this.completed = 0, this.planLabel = 'اجرای برنامه', this.advice});
  final int planned, completed;
  final String planLabel;
  final String? advice;
  final int minutes, tests;
  final bool demo;

  @override
  State<FamilySummaryScreen> createState() => _FamilySummaryScreenState();
}

class _FamilySummaryScreenState extends State<FamilySummaryScreen> {
  bool _minutes = false, _tests = false, _plan = false, _advice = false;

  @override
  Widget build(BuildContext context) {
    final summary = [
      if (widget.demo) 'نمونهٔ ساختگی همایش',
      if (_plan) '${widget.planLabel}: ${fa(widget.completed)} از ${fa(widget.planned)} انجام شد',
      if (_advice && widget.advice != null) widget.advice!,
      if (_minutes) '${fa(widget.minutes)} دقیقه مطالعه در هفت روز اخیر',
      if (_tests) '${fa(widget.tests)} تمرین در هفت روز اخیر',
    ].join('\n');
    return Scaffold(
      appBar: AppBar(title: const Text('خلاصه برای خانواده')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          WorldScene(world: World.journal, title: 'پیش‌نمایش خلاصه', event: (_minutes, _tests)),
          const Text(
              'خودت انتخاب کن چه آماری در خلاصه بیاید. فقط موارد انتخاب‌شده در پیش‌نمایش قرار می‌گیرند.'),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _minutes,
            onChanged: (value) => setState(() => _minutes = value ?? false),
            title: const Text('زمان مطالعهٔ هفتگی'),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _tests,
            onChanged: (value) => setState(() => _tests = value ?? false),
            title: const Text('تعداد تمرین‌های هفتگی'),
          ),
          CheckboxListTile(value: _plan, title: Text(widget.planLabel),
            onChanged: (v) => setState(() => _plan = v ?? false)),
          if (widget.advice?.isNotEmpty == true)
            CheckboxListTile(value: _advice, title: const Text('پیشنهاد قابل اشتراک مشاور'),
              onChanged: (v) => setState(() => _advice = v ?? false))
          else const Text('مشاور پیشنهادی برای اشتراک با خانواده ثبت نکرده است.'),
          if (_minutes || _tests || _plan || _advice) ...[
            const ApexSection('پیش‌نمایش'),
            SelectableText(summary),
            if (!widget.demo)
              FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: summary));
                  if (context.mounted)
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('خلاصه در حافظهٔ موقت کپی شد.')),
                    );
                },
                icon: const Icon(Icons.copy),
                label: const Text('کپی خلاصه'),
              ),
          ],
        ],
      ),
    );
  }
}
