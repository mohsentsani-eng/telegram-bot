import '../theme/apex_motion.dart';
import 'growth_space.dart';
import 'package:flutter/material.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../services/mobile_auth_service.dart';
import '../theme/apex_components.dart';
import '../services/study_momentum.dart';
import 'student_sections.dart';
import 'study_companion_screen.dart';
import 'advisor_screen.dart';
import 'adventure_screen.dart';
import 'equation_screen.dart';
import 'learning_start.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'apex_demo_screen.dart';
import 'apex_dashboard.dart';
import 'focus_screen.dart';
import 'wellbeing_screen.dart';
import '../theme/journey_art.dart';
import '../theme/world_scene.dart';

class StudentHomeScreen extends StatefulWidget {
  const StudentHomeScreen({
    super.key,
    required this.onLoggedOut,
    this.onThemeChanged,
  });
  final ValueChanged<bool>? onThemeChanged;
  final VoidCallback onLoggedOut;

  @override
  State<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends State<StudentHomeScreen> {
  int _selectedIndex = 0;
  bool _labOpened = false;
  bool _loggingOut = false;
  List<Map<String, dynamic>> _activities = [];

  Future<void> _logout() async {
    if (_loggingOut) return;
    setState(() => _loggingOut = true);
    try {
      await MobileAuthService().logout();
      if (mounted) widget.onLoggedOut();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'خروج امن کامل نشد. اتصال اینترنت را بررسی و دوباره تلاش کنید.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  void _goToTab(int index) {
    setState(() {
      _selectedIndex = index;
      if (index == 2) _labOpened = true;
    });
    if (index == 0) _loadLearningContext();
  }

  int? _timerMinutes;
  int _timerRevision = 0;
  bool _openingTool = false;
  int? _studentId;
  String? _learningScope;
  String _grade = '', _track = '';
  List<String> _plannedSubjects = [];
  bool _lowEnergy = false;
  bool _newPlan = false;
  int _learningRevision = 0;

  @override
  void initState() {
    super.initState();
    _loadLearningContext();
  }

  Future<void> _loadLearningContext() async {
    try {
      final auth = MobileAuthService();
      final id = await auth.cachedStudentId();
      if (id == null || !mounted) return;
      final scope = auth.studyToolScope(id);
      final profile = await auth.cachedLearningProfile(id);
      final counselor = await auth.cachedCounselor(id);
      final plan = counselor?['plan'] as Map<String, dynamic>?;
      final day = const [
        'دوشنبه',
        'سهشنبه',
        'چهارشنبه',
        'پنجشنبه',
        'جمعه',
        'شنبه',
        'یکشنبه',
      ][DateTime.now().weekday - 1];
      final subjects = (plan?['schedule'] as List? ?? [])
          .whereType<List>()
          .where(
            (block) =>
                block.length > 3 &&
                block[0].toString().replaceAll(RegExp(r'[‌ ]'), '') == day,
          )
          .map((block) => block[3].toString())
          .toList();
      final mood = await WellbeingScreen.savedMood(
        '${MobileAuthService.isLocalTest ? "demo" : "student"}_$id',
      );
      if (!mounted || await auth.cachedStudentId() != id || !mounted) return;
      setState(() {
        _studentId = id;
        _learningScope = scope;
        _grade = profile?['grade']?.toString() ?? '';
        _track = profile?['track']?.toString() ?? '';
        _plannedSubjects = subjects;
        _lowEnergy = mood != null && mood < 2;
      });
    } catch (_) {
      // The offline dashboard remains available if cached context cannot be read.
    }
  }

  Future<void> _openEquation(int id) async {
    final scope = MobileAuthService().studyToolScope(id);
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: EquationScreen(
            scope: scope,
            studentId: id,
            avatar: (prefs.getInt('apex360_avatar_v1_$scope') ?? 0).clamp(0, 2),
          ),
        ),
      ),
    );
    if (mounted) setState(() => _learningRevision++);
  }

  Future<void> _openTool({
    required bool wellbeing,
    bool challenge = false,
    int? initialMinutes,
    bool autoStart = false,
  }) async {
    if (_openingTool) return;
    _openingTool = true;
    try {
      final id = await MobileAuthService().cachedStudentId();
      if (!mounted) return;
      if (id == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'برای باز کردن این بخش، ابتدا حساب دانش‌آموز را دریافت کن.',
            ),
          ),
        );
        return;
      }
      final scope = '${MobileAuthService.isLocalTest ? "demo" : "student"}_$id';
      final duration = await Navigator.of(context).push(
        MaterialPageRoute<int>(
          builder: (_) => Directionality(
            textDirection: TextDirection.rtl,
            child: wellbeing
                ? WellbeingScreen(scope: scope)
                : FocusScreen(
                    scope: challenge
                        ? "challenge_${MobileAuthService().studyToolScope(id)}"
                        : scope,
                    challenge: challenge,
                    initialMinutes: initialMinutes,
                    autoStart: autoStart,
                  ),
          ),
        ),
      );
      if (wellbeing) await _loadLearningContext();
      if (duration != null && mounted)
        setState(() {
          _timerMinutes = duration;
          _timerRevision++;
          _selectedIndex = 3;
        });
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('باز کردن این بخش ممکن نشد. دوباره تلاش کن.'),
          ),
        );
    } finally {
      _openingTool = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      _homePage(),
      StudyPlanScreen(
        active: _selectedIndex == 1,
        onPersonal: _openPersonal,
        onNewPlan: (available) {
          if (mounted && _newPlan != available)
            setState(() => _newPlan = available);
        },
      ),
      _labOpened
          ? TestsScreen(scope: _learningScope, grade: _grade, track: _track)
          : const SizedBox.shrink(),
      DailyReportScreen(
        active: _selectedIndex == 3,
        timerMinutes: _timerMinutes,
        timerRevision: _timerRevision,
        onActivitiesChanged: (activities) =>
            setState(() => _activities = activities),
      ),
      StudentProfileScreen(
        onLoggedOut: _loggingOut ? null : _logout,
        onProfileLoaded: _loadLearningContext,
        onThemeChanged: widget.onThemeChanged,
      ),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: MotionBeat(
          event: _selectedIndex,
          playOnMount: false,
          milliseconds: 225,
          builder: motionArrival,
          child: IndexedStack(
            index: _selectedIndex,
            children: [
              for (final (index, page) in pages.indexed)
                TickerMode(enabled: index == _selectedIndex, child: page),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: _goToTab,
          destinations: const [
            NavigationDestination(
              icon: WorldMark(World.observatory, size: 30),
              label: 'خانه',
            ),
            NavigationDestination(
              icon: WorldMark(World.calendar, size: 30),
              label: 'برنامه',
            ),
            NavigationDestination(
              icon: WorldMark(World.learning, size: 30),
              label: 'آزمون‌ها',
            ),
            NavigationDestination(
              icon: WorldMark(World.progress, size: 30),
              label: 'گزارش',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              label: 'حساب من',
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAdvisor() async {
    int? id;
    try {
      id = await MobileAuthService().cachedStudentId();
    } catch (_) {
      // The local voice route remains usable if session storage is unavailable.
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Directionality(
          textDirection: TextDirection.rtl,
          child: AdvisorScreen(
            studentId: id,
            onSignIn: id == null
                ? () {
                    Navigator.of(context).pop();
                    _logout();
                  }
                : null,
            onPlan: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => Directionality(
                  textDirection: TextDirection.rtl,
                  child: StudyPlanScreen(
                    active: true,
                    onPersonal: _openPersonal,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (mounted) await _loadLearningContext();
  }

  void _openPersonal() => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ApexDemoScreen(onThemeChanged: widget.onThemeChanged),
        ),
      );

  Widget _homePage() {
    final now = DateTime.now();
    final jalali = Jalali.fromDateTime(now);
    final entries = <StudyEntry>[
      for (final row in _activities)
        if (DateTime.tryParse(row['created_at'] as String? ?? '')?.toLocal()
            case final DateTime date)
          (
            day: date,
            minutes: row['duration_minutes'] as int,
            tests: row['test_count'] as int,
          ),
    ];
    final momentum = StudyMomentum(entries, now);
    final active = momentum.todayMinutes > 0 || momentum.todayTests > 0;
    final pending = _activities
        .where((activity) => activity['sync_state'] != 'synced')
        .length;
    Future<void> openCompanion() async {
      int? id;
      try {
        id = await MobileAuthService().cachedStudentId();
      } catch (_) {}
      final studentId = id;
      if (!mounted) return;
      if (studentId == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'نشست دانش‌آموز در دسترس نیست. از داشبورد آفلاین استفاده کن.'),
        ));
        _openPersonal();
        return;
      }
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (routeContext) => StudyCompanionScreen(
            studentId: studentId,
            activities: _activities,
            momentum: momentum,
            onChallenge: () {
              Navigator.of(routeContext).pop();
              _openEquation(studentId);
            },
            onReport: () {
              Navigator.of(routeContext).pop();
              _goToTab(3);
            },
          ),
        ),
      );
    }

    void openProgress() => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('پیشرفت مطالعه')),
              body: WorldBackdrop(
                world: World.progress,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const WorldScene(
                        world: World.progress,
                        title: 'گزارش پیشرفت',
                        detail: 'مهارت‌ها و آمار هفتگی خودت را مرور کن.',
                        height: 200),
                    MissionBoard(
                      momentum: momentum,
                      lowEnergy: _lowEnergy,
                      onFocus: () {
                        Navigator.of(context).pop();
                        _openTool(wellbeing: false);
                      },
                      onStartMission: (minutes) {
                        Navigator.of(context).pop();
                        _openTool(
                          wellbeing: false,
                          initialMinutes: minutes,
                          challenge: minutes == 5,
                          autoStart: true,
                        );
                      },
                      onReport: () {
                        Navigator.of(context).pop();
                        _goToTab(3);
                      },
                    ),
                    StudyReportCharts(entries: entries, now: now),
                    if (_learningScope case final String scope)
                      SavedEquationSkillMap(scope: scope),
                    RewardsEntry(momentum: momentum),
                    StudyAchievements(momentum: momentum),
                  ],
                ),
              ),
            ),
          ),
        );
    return SafeArea(
      bottom: false,
      child: WorldBackdrop(
        world: World.observatory,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          children: [
            Row(
              children: [
                const Expanded(child: TaranomBrand()),
                if (MobileAuthService.isLocalTest)
                  const Chip(label: Text('حساب آزمایشی')),
              ],
            ),
            StudyLaunch(
              detail: active
                  ? '${fa(momentum.todayMinutes)} دقیقه مطالعه امروز ثبت شده است.'
                  : 'یک مبحث آشنا انتخاب کن و با یک نوبت کوتاه شروع کن.',
              active: active,
              onStart: () => _openTool(
                  wellbeing: false,
                  challenge: true,
                  initialMinutes: 5,
                  autoStart: true),
            ),
            const SizedBox(height: 12),
            StudyShortcuts(actions: [
              (
                World.calendar,
                _newPlan ? 'برنامهٔ جدید' : 'برنامهٔ درسی',
                () => _goToTab(1)
              ),
              (World.learning, 'آزمون و تمرین', () => _goToTab(2)),
              (World.advisor, 'مشاور من', _openAdvisor),
              (World.progress, 'رشد من', openProgress),
            ]),
            const SizedBox(height: 6),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const WorldMark(World.sanctuary, size: 38),
              title: const Text('حال امروز'),
              subtitle: const Text('اختیاری · پیشنهاد متناسب با حال تو'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => _openTool(wellbeing: true),
            ),
            Text(fa('${jalali.year}/${jalali.month}/${jalali.day}'),
                style: Theme.of(context).textTheme.labelSmall),
            if (_learningScope case final String scope)
              LearningStart(
                key: ValueKey(_learningRevision),
                scope: scope,
                studentId: _studentId,
                grade: _grade,
                track: _track,
                plannedSubjects: _plannedSubjects,
                history: _activities,
                lowEnergy: _lowEnergy,
                onFocus: (minutes) => _openTool(
                  wellbeing: false,
                  challenge: minutes == 5,
                  initialMinutes: minutes,
                  autoStart: minutes == 5,
                ),
              ),
            if (_learningScope case final String scope)
              AdventureEntry(scope: scope, studentId: _studentId),
            if (_learningScope == null)
              FilledButton.tonal(
                onPressed: _openPersonal,
                child: const Text('شروع یادگیری آفلاین'),
              ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.auto_awesome_rounded),
                title: const Text('همراه مطالعه'),
                subtitle: const Text('چالش پنج‌دقیقه‌ای و قدم بعدی مطالعه'),
                trailing: const Icon(Icons.chevron_left),
                onTap: openCompanion,
              ),
            ),
            if (_learningScope case final String scope)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.self_improvement_outlined),
                title: const Text('بازتاب خصوصی مطالعه'),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => Directionality(
                    textDirection: TextDirection.rtl,
                    child: ReflectionScreen(scope: scope),
                  ),
                )),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.people_outline),
              title: const Text('خلاصه برای خانواده'),
              onTap: () {
                final first =
                    DateUtils.dateOnly(now).subtract(const Duration(days: 6));
                final recent = entries.where((entry) =>
                    !entry.day.isBefore(first) && !entry.day.isAfter(now));
                Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => Directionality(
                    textDirection: TextDirection.rtl,
                    child: FamilySummaryScreen(
                      minutes:
                          recent.fold(0, (sum, entry) => sum + entry.minutes),
                      tests: recent.fold(0, (sum, entry) => sum + entry.tests),
                    ),
                  ),
                ));
              },
            ),
            RewardsEntry(momentum: momentum),
            MissionBoard(
              momentum: momentum,
              lowEnergy: _lowEnergy,
              onStartMission: (minutes) => _openTool(
                wellbeing: false,
                initialMinutes: minutes,
                challenge: minutes == 5,
                autoStart: true,
              ),
              onFocus: () => _openTool(wellbeing: false),
              onReport: () => _goToTab(3),
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('ابزارهای مطالعه'),
              children: [
                JourneyActions(
                  onMood: () => _openTool(wellbeing: true),
                  onProgress: openProgress,
                ),
              ],
            ),
            if (pending > 0)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.cloud_upload_outlined),
                  title: Text('${fa(pending)} گزارش در صف ارسال'),
                  onTap: () => _goToTab(3),
                ),
              ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.phone_android_rounded),
                title: const Text('باز کردن داشبورد آفلاین'),
                onTap: _openPersonal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
