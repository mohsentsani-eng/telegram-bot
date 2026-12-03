import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../theme/apex_components.dart';
import 'apex_dashboard.dart';
import '../theme/world_scene.dart';

class WellbeingScreen extends StatefulWidget {
  const WellbeingScreen({super.key, required this.scope});

  final String scope;

  static String moodKey(String scope) {
    final day = DateTime.now().toIso8601String().substring(0, 10);
    return 'apex360_wellbeing_v1_${scope}_$day';
  }

  static Future<int?> savedMood(String scope) async {
    final stored = await const FlutterSecureStorage().read(key: moodKey(scope));
    final value = int.tryParse(stored ?? '');
    return value != null && value >= 0 && value <= 4 ? value : null;
  }

  @override
  State<WellbeingScreen> createState() => _WellbeingScreenState();
}

class _WellbeingScreenState extends State<WellbeingScreen> {
  static const _storage = FlutterSecureStorage();
  static const _moods = [
    (
      Icons.sentiment_dissatisfied_rounded,
      'دل‌گرفته',
      'امروز می‌توانی از خودت انتظار کمتری داشته باشی. یک مکث کوتاه هم خوب است.',
    ),
    (
      Icons.sentiment_very_dissatisfied_rounded,
      'پرفشار',
      'چند نفس آرام بکش. اگر خواستی از کسی که به او اعتماد داری کمک بگیر.',
    ),
    (
      Icons.sentiment_neutral_rounded,
      'معمولی',
      'برای شروع، کاری را انتخاب کن که همین حالا از دستت برمی‌آید.',
    ),
    (
      Icons.sentiment_satisfied_alt_rounded,
      'آرام',
      'اگر دوست داری، این آرامش را با یک مرور کوتاه همراه کن.',
    ),
    (
      Icons.sentiment_very_satisfied_rounded,
      'پرانرژی',
      'می‌توانی انرژی‌ات را برای کاری بگذاری که دوست داری جلو برود.',
    ),
  ];

  late String _key;
  int? _selected;
  int? _saved;
  bool _busy = true;
  bool _unavailable = false;

  @override
  void initState() {
    super.initState();
    _updateDate();
    _load();
  }

  void _updateDate() {
    _key = WellbeingScreen.moodKey(widget.scope);
  }

  Future<void> _load() async {
    try {
      final value = int.tryParse(await _storage.read(key: _key) ?? '');
      if (mounted && value != null && value >= 0 && value < _moods.length) {
        setState(() => _selected = _saved = value);
      }
    } catch (_) {
      if (mounted) setState(() => _unavailable = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save(int? value) async {
    if (_busy) return;
    setState(() => _busy = true);
    if (value != null) _updateDate();
    try {
      if (value == null) {
        await _storage.delete(key: _key);
      } else {
        await _storage.write(key: _key, value: value.toString());
      }
      if (!mounted) return;
      setState(() => _saved = _selected = value);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            value == null
                ? 'حال ثبت‌شده پاک شد.'
                : 'حال امروز روی گوشی ثبت شد.',
          ),
        ),
      );
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ثبت تغییر ممکن نشد. دوباره تلاش کن.')),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _moodTile(
    BuildContext context,
    int index,
    IconData face,
    String label,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = _selected == index;
    final foreground = selected ? colors.onPrimaryContainer : colors.onSurface;
    void select() => setState(() => _selected = index);
    return Semantics(
      label: label,
      selected: selected,
      button: true,
      onTap: _busy ? null : select,
      child: ExcludeSemantics(
        child: Material(
          color:
              selected ? colors.primaryContainer : colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: selected ? colors.primary : colors.outlineVariant,
            ),
          ),
          child: InkWell(
            onTap: _busy ? null : select,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 19,
                    backgroundColor: const Color(0xFFFFD875),
                    foregroundColor: const Color(0xFF533512),
                    child: Icon(face, size: 30),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: foreground,
                    ),
                  ),
                  Icon(
                    selected ? Icons.check_circle : Icons.circle_outlined,
                    color: foreground,
                    size: 16,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('حال روزانه')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          WorldScene(
            world: World.sanctuary,
            interactiveLight: false,
            event: _selected,
            title: 'امروز چه حسی داری؟',
            height: 154,
            detail: _selected == null
                ? 'ثبت حال اختیاری است و فقط روی همین گوشی می‌ماند.'
                : _moods[_selected!].$3,
            companion: AvaCompanion(
              celebrating: false,
              mood: _selected == null ? null : _selected! + 1,
            ),
          ),
          if (_busy && _selected == null)
            const LinearProgressIndicator()
          else if (_unavailable)
            const ApexSection('خواندن حال امروز ممکن نشد')
          else ...[
            LayoutBuilder(
              builder: (context, constraints) => Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final (index, (face, label, _)) in _moods.indexed)
                    SizedBox(
                      width: (constraints.maxWidth - 16) / 3,
                      child: _moodTile(context, index, face, label),
                    ),
                ],
              ),
            ),
            FilledButton.icon(
              onPressed:
                  _busy || _selected == null ? null : () => _save(_selected),
              icon: const Icon(Icons.check_rounded),
              label: Text(
                _saved != null && _saved == _selected
                    ? 'حال امروز ثبت شده'
                    : 'ثبت حال امروز',
              ),
            ),
            if (_saved != null)
              TextButton(
                onPressed: _busy ? null : () => _save(null),
                child: const Text('پاک‌کردن حال ثبت‌شده'),
              ),
          ],
        ],
      ),
    );
  }
}
