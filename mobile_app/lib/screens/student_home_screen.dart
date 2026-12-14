import '../services/active_curriculum.dart';
import '../theme/education_profile.dart';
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
import 'equation_screen.dart';
import '../services/live_plan.dart';
import 'learning_lab.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'apex_demo_screen.dart';
import 'apex_dashboard.dart';
import 'focus_screen.dart';
import 'wellbeing_screen.dart';
import '../theme/journey_art.dart';
import '../theme/world_scene.dart';
import '../theme/field_art.dart';
import '../theme/student_navigation.dart';

/// Authenticated students use the same local tools as an offline student, with
/// an encrypted workspace per origin and student and access to central services.
class SignedInDashboard extends StatefulWidget {
  const SignedInDashboard({super.key, required this.onLoggedOut, this.onThemeChanged});
  final VoidCallback onLoggedOut;
  final ValueChanged<bool>? onThemeChanged;

  @override
  State<SignedInDashboard> createState() => _SignedInDashboardState();
}

class _SignedInDashboardState extends State<SignedInDashboard> {
  late final _identity = _resolveStudent();

  Future<int?> _resolveStudent() async {
    final auth = MobileAuthService();
    return await auth.cachedStudentId() ?? (await auth.fetchStudentProfile())['student_id'] as int?;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<int?>(
    future: _identity,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final id = snapshot.data;
      if (id == null) return StudentHomeScreen(onLoggedOut: widget.onLoggedOut, onThemeChanged: widget.onThemeChanged);
      return ApexDemoScreen(
        key: ValueKey(id), studentId: id, accountScope: MobileAuthService().studyToolScope(id),
        onThemeChanged: widget.onThemeChanged,
        onServices: (readRows) => Navigator.of(context).push(MaterialPageRoute<int>(
          builder: (route) => StudentHomeScreen(readRows:readRows,onWorkspace:(index){
            final nav=Navigator.of(route);
            nav.popUntil((r)=>r==ModalRoute.of(route));
            nav.pop(index);
          },onThemeChanged: widget.onThemeChanged, onLoggedOut: () {
            Navigator.of(route).popUntil((page) => page.isFirst);
            widget.onLoggedOut();
          }),
        )),
      );
    },
  );
}

class StudentHomeScreen extends StatefulWidget {
  final ValueChanged<int>? onWorkspace;
  final List<LiveRow> Function(DateTime)? readRows;
  const StudentHomeScreen({this.onWorkspace,this.readRows,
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
    if(widget.onWorkspace!=null && (index==1||index==3)){
      widget.onWorkspace!(index);
      return;
    }
    setState(() {
      _selectedIndex = index;
      if (index == 2) _labOpened = true;
    });
    if (index == 0) _loadLearningContext();
  }

  int? _timerMinutes;
  String? _timerSubject,_timerId,_timerDay,_timerRef;
  List<LiveRow> _reportRows(DateTime date){
    final list=widget.readRows?.call(date)??dailyPlan(date,[],publishedForWeek(_advisorPlan,date),_activities,curriculum:ActiveCurriculum(_grade,_track));
    return list.where((r)=>!r.free).toList();
  }
  int _timerRevision = 0;
  bool _openingTool = false;
  int? _studentId;
  String? _learningScope;
  String _grade = '', _track = '';
  Map<String, dynamic>? _advisorPlan;
  List<String> _plannedSubjects = [];
  bool _lowEnergy = false;
  bool _newPlan = false;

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
      final now=DateTime.now();
      final subjects=dailyPlan(now,[],publishedForWeek(plan,now),_activities,curriculum:ActiveCurriculum.fromProfile(profile))
          .where((r)=>r.advisor&&!r.complete).map((r)=>r.subject).toList();
      final mood = await WellbeingScreen.savedMood(
        MobileAuthService().wellbeingScope(id),
      );
      if (!mounted || await auth.cachedStudentId() != id || !mounted) return;
      setState(() {
        _studentId = id;
        _learningScope = scope;
        _grade = profile?['grade']?.toString() ?? '';
        _track = profile?['track']?.toString() ?? '';
        _advisorPlan = plan;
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
    if(mounted)await _loadLearningContext();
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
      final scope = MobileAuthService().wellbeingScope(id);
      String? subject,timerId,taskRef,taskDay;
      final duration = await Navigator.of(context).push(
        MaterialPageRoute<int>(
          builder: (_) => Directionality(
            textDirection: TextDirection.rtl,
            child: wellbeing
                ? WellbeingScreen(scope: scope)
                : FocusScreen(
                    subjects:{..._reportRows(DateTime.now()).map((r)=>r.reportSubject),...curriculumSubjects(_grade,_track)}.toList(),
                    onSessionTransferred:(session){
                      timerId=session.timerId??DateTime.now().microsecondsSinceEpoch.toString();
                      taskRef=session.ref;taskDay=session.day;
                    },
                    scope: challenge
                        ? "challenge_${MobileAuthService().studyToolScope(id)}"
                        : scope,
                    onSubjectTransferred: (value) => subject = value,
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
          _timerSubject = subject;_timerId=timerId;_timerDay=taskDay;_timerRef=taskRef;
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
        onPersonal: () => _openPersonal(plan: true),
        onPlanChanged: (plan) { if (mounted) setState(() => _advisorPlan = plan); },
        onNewPlan: (available) {
          if (mounted && _newPlan != available)
            setState(() => _newPlan = available);
        },
      ),
      _labOpened
          ? TestsScreen(scope: _learningScope, studentId: _studentId, grade: _grade, track: _track)
          : const SizedBox.shrink(),
      DailyReportScreen(
        active: _selectedIndex == 3,
        timerMinutes: _timerMinutes,timerId:_timerId,initialRef:_timerRef,initialDay:_timerDay,
        subjects:curriculumSubjects(_grade,_track),
        liveRows:[..._reportRows(DateTime.now()),if(_timerDay!=null && _timerDay!=dayKey(DateTime.now()))..._reportRows(DateTime.parse(_timerDay!))],
        timerSubject: _timerSubject,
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
        bottomNavigationBar: StudentNavigation(
          selected: _selectedIndex == 4 ? -1 : _selectedIndex,
          onSelect: (index) {
            if (index == 4) {
              _openAdvisor();
            } else {
              _goToTab(index);
            }
          },
          destinations: _destinations,
        ),
      ),
    );
  }

  static const _destinations = [
            (FieldIcon.home, 'خانه'),
            (FieldIcon.plan, 'برنامه من'),
            (FieldIcon.book, 'آزمون‌ها'),
            (FieldIcon.report, 'گزارش'),
            (FieldIcon.chat, 'مشاور من'),
  ];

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
            navigation: StudentNavigation(selected: 4, destinations: _destinations, onSelect: (index) {
              if (index == 4) return;
              Navigator.of(context).pop();
              _goToTab(index);
            }),
            onSignIn: id == null
                ? () {
                    Navigator.of(context).pop();
                    _logout();
                  }
                : null,
            onPlan: () => widget.onWorkspace!=null?_openPersonal(plan:true):Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => Directionality(
                  textDirection: TextDirection.rtl,
                  child: StudyPlanScreen(
                    active: true,
                    onPersonal: () => _openPersonal(plan: true),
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

  Future<void> _openPersonal({bool plan = false}) async {
    if(widget.onWorkspace!=null){
      widget.onWorkspace!(plan?1:0);
      return;
    }
    final auth = MobileAuthService();
    final id = await auth.cachedStudentId();
    if (!mounted || id == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ApexDemoScreen(
          onThemeChanged: widget.onThemeChanged,
          accountScope: auth.studyToolScope(id),
          openPlan: plan,
          studentId: id,
        ),
      ),
    );
  }

  Widget _homePage() {
    final now = DateTime.now();
    final jalali = Jalali.fromDateTime(now);
    final entries = studyEntriesFromActivities(_activities);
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
                        interactiveLight: false,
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
                      ListTile(title: const Text('نقشه یادگیری من'), leading: const Icon(Icons.map_outlined),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
                          LearningLab(scope: scope, studentId: _studentId, initialGrade: _grade, initialTrack: _track, openMap: true)))),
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
                IconButton(tooltip: 'حساب من', icon: const Icon(Icons.account_circle_outlined),
                  onPressed: () => _goToTab(4)),
                if (MobileAuthService.isLocalTest)
                  const Chip(label: Text('حساب آزمایشی'))
                else
                  Text(fa('${jalali.year}/${jalali.month}/${jalali.day}'),
                      style: Theme.of(context).textTheme.labelSmall),
              ],
            ),
            const SizedBox(height: 10),
            StudyLaunch(
              detail: active
                  ? '${fa(momentum.todayMinutes)} دقیقه مطالعه امروز ثبت شده است.'
                  : 'یک مبحث آشنا انتخاب کن و با یک نوبت کوتاه شروع کن.',
              active: active && !_lowEnergy,
              mood: _lowEnergy ? 2 : null,
              onChooseMinutes: (minutes) => _openTool(
                wellbeing: false,
                initialMinutes: minutes,
                autoStart: true,
              ),
              onCheckIn: () => _openTool(wellbeing: true),
              onStart: () => _openTool(
                  wellbeing: false,
                  challenge: true,
                  initialMinutes: 5,
                  autoStart: true),
            ),
            const SizedBox(height: 12),
            StudyShortcuts(actions: [
              (World.calendar, _newPlan ? 'برنامهٔ جدید' : 'برنامهٔ ارسالی مشاور', () => _goToTab(1)),
              (World.sanctuary, 'حال امروز', () => _openTool(wellbeing: true)),
              (World.progress, 'رشد من', openProgress),
            ]),
            const SizedBox(height: 6),
            if (_advisorPlan != null) ListTile(title: Text(_advisorPlan!['title'].toString()),
              subtitle: Text(_plannedSubjects.isEmpty ? 'برنامهٔ مشاور' : 'امروز · ${_plannedSubjects.join('، ')}'),
              onTap: () => _goToTab(1)),
            FilledButton.tonal(
              onPressed:_openPersonal,
              child:Text(_learningScope==null?'شروع یادگیری آفلاین':'پیشنهاد مطالعه از برنامهٔ امروز'),
            ),
            Card(
              child: ListTile(
                leading: const WorldMark(World.learning, size: 38),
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
                      advice: _advisorPlan?['family_advice'] as String?,
                      planned: (_advisorPlan?['tasks'] as List? ?? []).length,
                      completed: (_advisorPlan?['tasks'] as List? ?? []).where((t) => t['completed'] == true).length,
                      planLabel: 'تکلیف‌های برنامهٔ فعال مشاور',
                      minutes:
                          recent.fold(0, (sum, entry) => sum + entry.minutes),
                      tests: recent.fold(0, (sum, entry) => sum + entry.tests),
                    ),
                  ),
                ));
              },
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
