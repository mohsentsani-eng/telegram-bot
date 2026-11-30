import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/equation_lesson.dart';
import '../theme/apex_components.dart';
import 'equation_screen.dart';

class AdventureEntry extends StatelessWidget {
  const AdventureEntry({super.key, required this.scope, this.studentId});

  final String scope;
  final int? studentId;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.explore_outlined),
    title: const Text('نقشهٔ ماجراجویی آوا'),
    subtitle: const Text('انتخاب مسیر تمرین معادله'),
    trailing: const Icon(Icons.chevron_left),
    onTap: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdventureScreen(scope: scope, studentId: studentId),
      ),
    ),
  );
}

class AdventureScreen extends StatefulWidget {
  const AdventureScreen({super.key, required this.scope, this.studentId});

  final String scope;
  final int? studentId;

  @override
  State<AdventureScreen> createState() => _AdventureScreenState();
}

class _AdventureScreenState extends State<AdventureScreen> {
  late Future<EquationProgress> _progress;

  @override
  void initState() {
    super.initState();
    _progress = EquationStore(widget.scope).load();
  }

  Future<void> _open(EquationSkill skill) async {
    final prefs = await SharedPreferences.getInstance();
    final avatar = prefs.getInt('apex360_avatar_v1_${widget.scope}') ?? 0;
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EquationScreen(
          scope: widget.scope,
          studentId: widget.studentId,
          startingSkill: skill,
        avatar: avatar.clamp(0, 2),
        ),
      ),
    );
    if (mounted) {
      setState(() {
        _progress = EquationStore(widget.scope).load();
      });
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('نقشهٔ ماجراجویی آوا')),
      body: FutureBuilder<EquationProgress>(
        future: _progress,
        builder: (context, snapshot) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.asset(
                'assets/illustrations/observatory.webp',
                cacheWidth: 960,
                fit: BoxFit.cover,
                height: 136,
                excludeFromSemantics: true,
              ),
            ),
            const ApexSection('معادلهٔ پایه نهم'),
            if (snapshot.hasError) const Text('خواندن پیشرفت ممکن نشد.'),
            for (final (skill, name, icon) in const [
              (EquationSkill.balance, 'پل تساوی', Icons.balance),
              (EquationSkill.brackets, 'رصدخانهٔ پرانتز', Icons.explore),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(child: Icon(icon)),
                title: Text(name),
                subtitle: Text(
                  '${skill.label}\n${fa(snapshot.data?.independentVariants(skill) ?? 0)} حل مستقل',
                ),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => _open(skill),
              ),
          ],
        ),
      ),
    ),
  );
}
