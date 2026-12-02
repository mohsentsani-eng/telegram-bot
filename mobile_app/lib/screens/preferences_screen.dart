import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/world_scene.dart';

class PreferencesScreen extends StatefulWidget {
  const PreferencesScreen({
    super.key,
    required this.dark,
    required this.onThemeChanged,
  });

  final bool dark;
  final ValueChanged<bool> onThemeChanged;

  @override
  State<PreferencesScreen> createState() => _PreferencesScreenState();
}

class _PreferencesScreenState extends State<PreferencesScreen> {
  late bool _dark = widget.dark;

  @override
  Widget build(BuildContext context) => Theme(
      data: _dark ? AppTheme.dark : AppTheme.light,
      child: Scaffold(
        appBar: AppBar(title: const Text('تنظیمات ظاهر')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            WorldScene(
              world: _dark ? World.advisor : World.sanctuary,
              title: _dark ? 'نمای شب' : 'نمای روز',
              detail: 'ظاهر را برای مطالعه تنظیم کن.',
              event: _dark,
            ),
            Card(
              child: SwitchListTile(
                value: _dark,
                secondary: Icon(_dark ? Icons.dark_mode : Icons.light_mode),
                title: const Text('حالت شب'),
                onChanged: (dark) {
                  setState(() => _dark = dark);
                  widget.onThemeChanged(dark);
                },
              ),
            ),
            const ListTile(
              leading: Icon(Icons.motion_photos_off_outlined),
              title: Text('کاهش حرکت'),
              subtitle: Text(
                  'حرکت صحنه‌ها از تنظیم دسترس‌پذیری دستگاه پیروی می‌کند.'),
            ),
          ],
        ),
      ));
}
