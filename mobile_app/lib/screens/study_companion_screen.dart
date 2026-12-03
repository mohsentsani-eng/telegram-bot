import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/mobile_auth_service.dart';
import '../services/study_coaching.dart';
import '../services/study_momentum.dart';
import '../theme/apex_components.dart';
import 'apex_dashboard.dart';
import '../theme/world_scene.dart';

class StudyCompanionScreen extends StatefulWidget {
  const StudyCompanionScreen({
    super.key,
    required this.studentId,
    required this.activities,
    required this.momentum,
    required this.onChallenge,
    required this.onReport,
  });

  final int studentId;
  final List<Map<String, dynamic>> activities;
  final StudyMomentum momentum;
  final VoidCallback onChallenge;
  final VoidCallback onReport;

  @override
  State<StudyCompanionScreen> createState() => _StudyCompanionScreenState();
}

class _StudyCompanionScreenState extends State<StudyCompanionScreen> {
  static const _avatars = [
    (Icons.auto_awesome_rounded, 'ستاره'),
    (Icons.rocket_launch_rounded, 'موشک'),
    (Icons.eco_rounded, 'جوانه'),
  ];
  final _auth = MobileAuthService();
  bool _sending = false;
  late final _prefs = SharedPreferences.getInstance();
  late final String _avatarKey =
      'apex360_avatar_v1_${_auth.studyToolScope(widget.studentId)}';
  int _avatar = 0;

  @override
  void initState() {
    super.initState();
    _loadAvatar();
  }

  Future<void> _loadAvatar() async {
    try {
      final saved = (await _prefs).getInt(_avatarKey) ?? 0;
      if (mounted && saved >= 0 && saved < _avatars.length) {
        setState(() => _avatar = saved);
      }
    } catch (_) {
      _notice('خواندن آواتار ممکن نشد.');
    }
  }

  Future<void> _saveAvatar(int value) async {
    setState(() => _avatar = value);
    try {
      if (!await (await _prefs).setInt(_avatarKey, value)) {
        _notice('ذخیره آواتار ممکن نشد.');
      }
    } catch (_) {
      _notice('ذخیره آواتار ممکن نشد.');
    }
  }

  void _notice(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _contact(String topic) async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      final counselor = await _auth.fetchCounselor(widget.studentId);
      if (!mounted) return;
      final assignment = counselor['assignment'] as Map<String, dynamic>?;
      if (assignment == null) {
        _notice('هنوز مشاوری برای این حساب تعیین نشده است.');
        return;
      }
      final reports = widget.activities
          .where((row) => row['sync_state'] == 'synced')
          .toList()
        ..sort(
          (a, b) => (b['created_at'] as String).compareTo(
            a['created_at'] as String,
          ),
        );
      if (reports.isEmpty) {
        _notice('ابتدا یک گزارش مطالعه همگام کن.');
        return;
      }
      final report = reports.first;
      final topicLabel = topic == 'review' ? 'کمک برای مرور' : 'تنظیم برنامه';
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('درخواست از مشاور'),
          content: Text(
            'درخواست «$topicLabel» همراه گزارش «${report['subject']}» برای ${assignment['name']} ثبت شود؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('ارسال درخواست'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      final savedTopic = await _auth.requestCoaching(
        studentId: widget.studentId,
        assignmentId: assignment['id'] as int,
        eventId: report['event_id'] as String,
        topic: topic,
      );
      _notice(
        savedTopic == topic
            ? 'درخواست ثبت شد. پاسخ را در بخش گزارش ببین.'
            : 'برای این گزارش قبلاً یک درخواست ثبت شده است.',
      );
    } catch (_) {
      _notice(
        'ارسال درخواست ممکن نشد. اتصال سامانه را بررسی کن و دوباره تلاش کن.',
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final advice = recommendStudy(widget.activities, DateTime.now());
    final colors = Theme.of(context).colorScheme;
    final stages = [
      ('ثبت اولین مطالعه', widget.momentum.activeDays > 0),
      ('ادامه در سه روز متفاوت', widget.momentum.activeDays >= 3),
      (
        'ثبت تمرین یا تست',
        widget.activities.any((row) => (row['test_count'] as int) > 0),
      ),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('همراه مطالعه')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const WorldScene(
              world: World.reward,
              title: 'تلاش‌های من',
              detail: 'قدم‌هایی را ببین که خودت برداشته‌ای.'),
          Card(
            color: colors.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const AvaCompanion(celebrating: false, size: 76),
                      Tooltip(
                        message: 'آواتار من: ${_avatars[_avatar].$2}',
                        child: CircleAvatar(child: Icon(_avatars[_avatar].$1)),
                      ),
                    ],
                  ),
                  Text(
                    advice.title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(advice.guidance),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: widget.onChallenge,
                    icon: const Icon(Icons.timer_outlined),
                    label: const Text('چالش پنج‌دقیقه‌ای'),
                  ),
                ],
              ),
            ),
          ),
          const ApexSection('آواتار من'),
          Wrap(
            spacing: 8,
            children: [
              for (var i = 0; i < _avatars.length; i++)
                ChoiceChip(
                  avatar: Icon(_avatars[i].$1),
                  label: Text(_avatars[i].$2),
                  selected: _avatar == i,
                  onSelected: (_) => _saveAvatar(i),
                ),
            ],
          ),
          const ApexSection('نقشهٔ پیشرفت'),
          for (final (label, achieved) in stages)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                achieved ? Icons.check_circle : Icons.radio_button_unchecked,
              ),
              title: Text(label),
              subtitle: Text(achieved ? 'انجام شد' : 'قدم پیش رو'),
            ),
          const ApexSection('ارتباط با مشاور'),
          OutlinedButton.icon(
            onPressed: _sending ? null : () => _contact(advice.topic),
            icon: const Icon(Icons.chat_bubble_outline),
            label: Text(
              _sending
                  ? 'در حال بررسی'
                  : 'درخواست راهنمایی برای آخرین گزارش همگام‌شده',
            ),
          ),
          TextButton(
            onPressed: widget.onReport,
            child: const Text('دیدن بازخورد گزارش‌ها'),
          ),
        ],
      ),
    );
  }
}
