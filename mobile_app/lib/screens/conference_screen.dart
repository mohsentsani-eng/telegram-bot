import '../services/study_momentum.dart';
import '../theme/apex_motion.dart';
import 'focus_screen.dart';
import 'advisor_screen.dart';
import 'package:flutter/material.dart';

import '../theme/apex_components.dart';
import 'apex_dashboard.dart';
import 'growth_space.dart';
import 'learning_lab.dart';
import '../theme/world_scene.dart';

class ConferenceScreen extends StatefulWidget {
  const ConferenceScreen({super.key});
  static const demoCode = 'DEMO-42';
  static const demoPassword = 'ApexDemo-42!';

  @override
  State<ConferenceScreen> createState() => _ConferenceScreenState();
}

class _ConferenceScreenState extends State<ConferenceScreen> {
  final _inbox = ValueNotifier<Map<String, dynamic>?>(null);
  final _reports = <({String subject, int minutes})>[(subject: 'ریاضی', minutes: 15)];
  bool _personalDone = false;

  @override
  void dispose() {
    _inbox.dispose();
    super.dispose();
  }

  Future<void> _record() async {
    String subject = 'ریاضی';
    String input = '';
    final result = await showDialog<({String subject, int minutes})>(context: context,
      builder: (context) => StatefulBuilder(builder: (context, update) {
        final minutes = int.tryParse(latinDigits(input));
        return AlertDialog(title: const Text('گزارش عملکرد نمونه'), content: Column(
          mainAxisSize: MainAxisSize.min, children: [
            DropdownButton<String>(value: subject, items: [
              for (final name in ['ریاضی', 'زبان']) DropdownMenuItem(value: name, child: Text(name)),
            ], onChanged: (value) => update(() => subject = value!)),
            TextField(keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'دقیقهٔ مطالعه'),
              onChanged: (value) => update(() => input = value)),
          ]), actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
            FilledButton(onPressed: minutes == null || minutes < 1 || minutes > 600 ? null :
              () => Navigator.pop(context, (subject: subject, minutes: minutes)), child: const Text('ثبت گزارش نمونه')),
          ]);
      }));
    if (result != null && mounted) setState(() => _reports.add(result));
  }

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
            WorldScene(
              world: World.observatory,
              label: 'حساب ساختگی · آفلاین',
              title: _done ? 'یک قدم جلوتر رفتی' : 'سلام، دانش‌آموز نمونه',
              companion: AvaCompanion(celebrating: _done),
              event: _done,
            ),
            OutlinedButton.icon(
              onPressed: () =>
                  Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (route) => Directionality(
                  textDirection: TextDirection.rtl,
                  child: AdvisorScreen(
                    simulation: true,
                    demoInbox: _inbox,
                    onPlan: () => Navigator.of(route).pop(),
                  ),
                ),
              )),
              icon: const Icon(Icons.support_agent),
              label: const Text('مشاور نمونه · تمرین ضبط'),
            ),
            MotionPress(
              child: OutlinedButton.icon(
                onPressed: () => _open(_ConferenceTrail(onReport: (minutes) {
                  setState(() => _reports.add((subject: 'ریاضی', minutes: minutes)));
                })),
                icon: const Icon(Icons.explore_outlined),
                label: const Text('آزمودن حرکت نقشه و تایمر'),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                final minutes = await Navigator.of(context).push(MaterialPageRoute<int>(
                  builder: (_) => const FocusScreen(
                    scope: 'conference_motion',
                    challenge: true,
                    transient: true,
                  ),
                ));
                if (!mounted || minutes == null || minutes <= 0) return;
                setState(() => _reports.add((subject: 'ریاضی', minutes: minutes)));
              },
              icon: const Icon(Icons.timer_outlined),
              label: const Text('زمان‌سنج مطالعهٔ ریاضی نمونه'),
            ),
            const ApexSection('تقویم نمونهٔ مشاور'),
            ColoredBox(
              color: colors.secondaryContainer,
              child: ListTile(
                title: Text(
                    _read ? 'برنامهٔ مرور ریاضی' : 'برنامهٔ جدید · مرور ریاضی'),
                subtitle: const Text('امروز · ریاضی · ۲۰ دقیقه'),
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
            const ApexSection('برنامهٔ شخصی نمونه'),
            CheckboxListTile(value: _personalDone, onChanged: (value) => setState(() => _personalDone = value ?? false),
              title: const Text('مرور لغت‌های زبان'), subtitle: const Text('امروز · ۱۰ دقیقه')),
            const ApexSection('برنامه و عملکرد امروز'),
            for (final (source, subject, target) in [('مشاور', 'ریاضی', 20), ('شخصی', 'زبان', 10)])
              ListTile(title: Text('$source · $subject'), subtitle: Text(
                'برنامه ${fa(target)} دقیقه · عملکرد ${fa(_reports.where((r) => r.subject == subject).fold<int>(0, (n, r) => n + r.minutes))} دقیقه')),
            OutlinedButton.icon(onPressed: _record, icon: const Icon(Icons.edit_note), label: const Text('افزودن گزارش عملکرد')),
            for (final report in _reports.reversed)
              ListTile(title: Text('گزارش · ${report.subject}'), trailing: Text('${fa(report.minutes)} دقیقه')),
            FilledButton.icon(
              onPressed: () => _open(const LearningLab()),
              icon: const Icon(Icons.auto_awesome_outlined),
              label: const Text('شروع تمرین نمونه'),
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
                  FamilySummaryScreen(
                    minutes: _reports.fold<int>(0, (total, report) => total + report.minutes),
                    tests: 8,
                    demo: true,
                  )),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConferenceTrail extends StatefulWidget {
  const _ConferenceTrail({required this.onReport});
  final ValueChanged<int> onReport;

  @override
  State<_ConferenceTrail> createState() => _ConferenceTrailState();
}

class _ConferenceTrailState extends State<_ConferenceTrail> {
  bool _completed = false;

  Future<void> _focus() async {
    final minutes = await Navigator.of(context).push(MaterialPageRoute<int>(
        builder: (_) => const FocusScreen(
          scope: 'conference_motion',
          challenge: true,
          transient: true,
        ),
      ));
    if (mounted && minutes != null) {
      widget.onReport(minutes);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('زمان به عملکرد نمونه افزوده شد.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('مسیر نمونهٔ مطالعه')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          WorldScene(
            world: World.trail,
            label: 'نمایش همایش · فعالیت ساختگی',
            title: _completed ? 'تلاش نمونه ثبت شد' : 'یک قدم نمونه بردار',
            companion: AvaCompanion(celebrating: _completed),
            event: _completed,
          ),
          MotionPress(
            enabled: !_completed,
            child: FilledButton.icon(
              onPressed:
                  _completed ? null : () => setState(() => _completed = true),
              icon: const Icon(Icons.check_rounded),
              label: const Text('ثبت تمرین نمونه'),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
              onPressed: _focus,
              icon: const Icon(Icons.timer_outlined),
              label: const Text('زمان‌سنج نمونه')),
          MissionBoard(
            momentum: StudyMomentum([
              if (_completed) (day: now, minutes: 25, tests: 2),
            ], now),
            onFocus: _focus,
            onReport: () => setState(() => _completed = true),
          ),
        ],
      ),
    );
  }
}
