import 'package:package_info_plus/package_info_plus.dart';
import '../theme/journey_art.dart';
import 'package:flutter/material.dart';

import '../theme/appearance.dart';

class AboutApex extends StatelessWidget {
  const AboutApex({super.key});

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.info_outline_rounded),
    title: const Text('درباره برنامه'),
    onTap: () => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const TaranomBrand(),
        content: FutureBuilder<PackageInfo>(
          future: PackageInfo.fromPlatform(),
          builder: (context, snapshot) => Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('فراتر از مطالعه، به سوی رشد.'),
            const SizedBox(height: 12),
            if (snapshot.data case final info?)
              Text('Apex360 · ${info.version}+${info.buildNumber}', textDirection: TextDirection.ltr)
            else if (snapshot.hasError)
              const Text('شمارهٔ نسخه در دسترس نیست.')
            else
              const LinearProgressIndicator(),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('بستن'))],
      ),
    ),
  );
}

class PreferencesScreen extends StatefulWidget {
  const PreferencesScreen({
    super.key,
    required this.dark,
    this.localAppearance,
    required this.onThemeChanged,
  });

  final ValueNotifier<Appearance>? localAppearance;
  final bool dark;
  final ValueChanged<bool> onThemeChanged;

  @override
  State<PreferencesScreen> createState() => _PreferencesScreenState();
}

class _PreferencesScreenState extends State<PreferencesScreen> {
  late bool _dark = widget.dark;

  Future<void> _select(Appearance appearance) async {
    if (widget.localAppearance case final notifier?) {
      notifier.value = appearance;
      return;
    }
    if (await ApexAppearance.select(appearance) || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('ذخیرهٔ ظاهر ممکن نشد. دوباره تلاش کن.')),
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Appearance>(
        valueListenable: widget.localAppearance ?? ApexAppearance.current,
        builder: (context, appearance, _) => Scaffold(
          appBar: AppBar(title: const Text('تنظیمات ظاهر')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const AboutApex(),
              Text('سبک مطالعه', style: Theme.of(context).textTheme.titleLarge),
              for (final style in ApexStyle.values)
                ListTile(
                  leading: Icon(switch (style) {
                    ApexStyle.energetic => Icons.wb_sunny_outlined,
                    ApexStyle.calm => Icons.spa_outlined,
                    ApexStyle.minimal => Icons.horizontal_rule_rounded,
                  }),
                  title: Text(style.label),
                  subtitle: Text(style.detail),
                  selected: appearance.style == style,
                  trailing: appearance.style == style
                      ? const Icon(Icons.check_circle_outline)
                      : null,
                  onTap: () => _select((style: style, guide: appearance.guide)),
                ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('شخصیت همراه'),
                trailing: DropdownButton<ApexGuide>(
                  value: appearance.guide,
                  onChanged: (guide) {
                    if (guide != null) {
                      _select((style: appearance.style, guide: guide));
                    }
                  },
                  items: [
                    for (final guide in ApexGuide.values)
                      DropdownMenuItem(value: guide, child: Text(guide.label)),
                  ],
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _dark,
                title: const Text('حالت شب'),
                subtitle: Text(_dark ? 'نمای شب' : 'نمای روز'),
                onChanged: (dark) {
                  setState(() => _dark = dark);
                  widget.onThemeChanged(dark);
                },
              ),
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.motion_photos_off_outlined),
                title: Text('کاهش حرکت'),
                subtitle:
                    Text('حرکت از تنظیم دسترس‌پذیری دستگاه پیروی می‌کند.'),
              ),
            ],
          ),
        ),
      );
}
