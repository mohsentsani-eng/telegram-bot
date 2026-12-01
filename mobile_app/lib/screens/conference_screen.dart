import 'advisor_screen.dart';
import 'package:flutter/material.dart';

import '../theme/apex_components.dart';
import 'apex_dashboard.dart';
import 'growth_space.dart';
import 'learning_lab.dart';

class ConferenceScreen extends StatefulWidget {
  const ConferenceScreen({super.key});

  @override
  State<ConferenceScreen> createState() => _ConferenceScreenState();
}

class _ConferenceScreenState extends State<ConferenceScreen> {
  bool _done = false;
  bool _read = false;

  void _open(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) =>
            Directionality(textDirection: TextDirection.rtl, child: page),
      ));

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('نمایش همایش')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('حساب ساختگی · آفلاین'),
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.asset(
                'assets/illustrations/study-garden.webp',
                height: 128,
                fit: BoxFit.cover,
                cacheWidth: 720,
                excludeFromSemantics: true,
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: AvaCompanion(celebrating: _done, size: 48),
              title:
                  Text(_done ? 'یک قدم جلوتر رفتی' : 'سلام، دانش‌آموز نمونه'),
              subtitle: const Text('ترنم همدلی · هفتم تا دهم'),
            ),
            FilledButton.icon(
              onPressed: () => _open(const LearningLab()),
              icon: const Icon(Icons.auto_awesome_outlined),
              label: const Text('شروع تمرین نمونه'),
            ),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (route) => Directionality(
                  textDirection: TextDirection.rtl,
                  child: AdvisorScreen(
                    simulation: true,
                    onPlan: () => Navigator.of(route).pop(),
                  ),
                ),
              )),
              icon: const Icon(Icons.support_agent),
              label: const Text('مشاور نمونه · تمرین ضبط'),
            ),
            const ApexSection('تقویم نمونهٔ مشاور'),
            ColoredBox(
              color: colors.secondaryContainer,
              child: ListTile(
                title: Text(
                    _read ? 'برنامهٔ مرور ریاضی' : 'برنامهٔ جدید · مرور ریاضی'),
                subtitle: const Text('امروز · مرور دو فلش‌کارت'),
                trailing: _read
                    ? const Icon(Icons.done)
                    : TextButton(
                        onPressed: () => setState(() => _read = true),
                        child: const Text('دریافت کردم'),
                      ),
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _done,
              onChanged: (value) => setState(() => _done = value ?? false),
              title: const Text('حل دو تمرین نمونه'),
              subtitle: Text(_done
                  ? 'انجام‌ شد · فقط در نمایش همایش'
                  : 'مهلت نمونه: امروز'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.self_improvement_outlined),
              title: const Text('بازتاب خصوصی مطالعه'),
              onTap: () => _open(const ReflectionScreen()),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.people_outline),
              title: const Text('پیش‌نمایش خلاصهٔ خانواده'),
              onTap: () => _open(
                  const FamilySummaryScreen(minutes: 45, tests: 8, demo: true)),
            ),
          ],
        ),
      ),
    );
  }
}
