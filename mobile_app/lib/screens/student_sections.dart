import '../services/active_curriculum.dart';
import 'report_task_picker.dart';
import '../services/plan_reminders.dart';
import '../services/live_plan.dart';
import '../theme/apex_motion.dart';
import 'apex_dashboard.dart' show AvaCompanion, StudyMedalNotice;
import '../services/study_momentum.dart';
import '../services/study_medals.dart';
import '../theme/learning_landmark.dart';
import 'dart:async';

import '../services/mobile_auth_service.dart';
import '../services/plan_task_queue.dart';
import '../services/personal_workspace.dart';
import 'learning_lab.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../theme/apex_components.dart';
import '../theme/education_profile.dart';
import '../theme/world_scene.dart';
import 'preferences_screen.dart';

class StudyPlanScreen extends StatefulWidget {
  const StudyPlanScreen({super.key, this.active = true, this.onPersonal, this.onNewPlan, this.onPlanChanged});
  final FutureOr<void> Function()? onPersonal;
  final ValueChanged<bool>? onNewPlan;
  final ValueChanged<Map<String, dynamic>?>? onPlanChanged;

  final bool active;

  @override
  State<StudyPlanScreen> createState() => _StudyPlanScreenState();
}

class _StudyPlanScreenState extends State<StudyPlanScreen>
    with WidgetsBindingObserver {
  final _auth = MobileAuthService();
  Map<String, dynamic>? _counselor;
  ActiveCurriculum _curriculum=ActiveCurriculum('','');
  List<Map<String, dynamic>> _personalTasks = [];
  List<Map<String, dynamic>> _personalReports = [], _centralReports = [];
  bool _personalReadFailed = false;
  bool _loading = false;
  bool _offline = false;
  bool _confirming = false;
  String? _receiptError;
  DateTime? _dateFilter;
  int _weekOffset = 0;
  static const _days = ['شنبه', 'یکشنبه', 'دوشنبه', 'سه‌شنبه', 'چهارشنبه', 'پنجشنبه', 'جمعه'];

  String _dayName(DateTime date) => _days[(date.weekday + 1) % 7];

  DateTime _calendarDate(DateTime today, int day) =>
      DateTime(today.year, today.month, today.day - (today.weekday + 1) % 7 + 7 * _weekOffset + day);

  String _dateKey(DateTime date) => date.toIso8601String().substring(0, 10);
  Set<PendingPlanTask> _pending = {};
  Timer? _retry;

  void _updatePlanNotice(Map<String, dynamic>? counselor) {
    final plan = counselor?['plan'] as Map?;
    widget.onPlanChanged?.call(plan?.cast<String, dynamic>());
    widget.onNewPlan?.call(plan != null && plan['received_at'] == null);
  }

  Future<void> _homeworkReport(int assignment, Map<String,dynamic> plan, Map<String,dynamic> task) async {
    final day=localDay(task['due'].toString());
    final date=DateTime.tryParse(day);
    if(date==null)return;
    final ref='h-${plan['id']}-${task['index']}';
    final rows=dailyPlan(date,_personalTasks,plan,[..._personalReports,..._centralReports],curriculum:_curriculum);
    final target=rows.where((r)=>r.ref==ref).firstOrNull;
    if(target==null)return;
    if(!target.active || target.studied<target.minutes){
      await Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>Directionality(
        textDirection:TextDirection.rtl,child:DailyReportScreen(
          liveRows:rows.where((r)=>!r.free).toList(),initialRef:ref,initialDay:day,timerSubject:target.reportSubject,
          onActivitiesChanged:(items){if(mounted)setState(()=>_centralReports=items);}))));
      if(!mounted)return;
    }
    final result=dailyPlan(date,_personalTasks,plan,[..._personalReports,..._centralReports],curriculum:_curriculum)
      .where((r)=>r.ref==ref).firstOrNull;
    if(result==null || !result.active || result.studied<result.minutes)return;
    await _recordTask(assignment,plan['id'] as int,task['index'] as int);
  }

  Future<void> _recordTask(int assignment, int plan, int index) async {
    if (_loading || _confirming) return;
    setState(() {
      _confirming = true;
      _receiptError = null;
    });
    try {
      final id = await _auth.cachedStudentId();
      if (id == null) throw StateError('Student session unavailable');
      final pending = await _auth.queuePlanTask(id, (assignment: assignment, plan: plan, index: index));
      if (mounted) setState(() => _pending = pending);
    } catch (_) {
      if (mounted) setState(() => _receiptError = 'ذخیرهٔ تکلیف روی گوشی ممکن نشد.');
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
    await _load();
  }

  Future<void> _discardPrior(int? assignment, int? plan) async {
    if (_loading || _confirming || _offline) return;
    setState(() => _confirming = true);
    try {
      final id = await _auth.cachedStudentId();
      if (id == null) throw StateError('Student session unavailable');
      final pending = await _auth.discardPriorPlanTasks(id, assignment, plan);
      if (mounted) setState(() => _pending = pending);
    } catch (_) {
      if (mounted) setState(() => _receiptError = 'پاک کردن صف قبلی ممکن نشد.');
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  @override
  void didUpdateWidget(covariant StudyPlanScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) unawaited(_load());
  }

  Future<void> _confirm(int planId) async {
    if (_confirming || _loading) return;
    setState(() {
      _confirming = true;
      _receiptError = null;
    });
    try {
      final id = await _auth.cachedStudentId();
      if (id == null) throw StateError('Student session unavailable');
      final context = await _auth.confirmPlan(id, planId);
      if (mounted) {
        setState(() => _counselor = context);
        _updatePlanNotice(context);
      }
    } catch (_) {
      if (mounted)
        setState(() {
          _receiptError = 'تأیید دریافت انجام نشد. برنامه را تازه‌سازی و دوباره تلاش کن.';
        });
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _retry = Timer.periodic(const Duration(seconds: 30), (_) {
      if (widget.active && _pending.isNotEmpty &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          ModalRoute.of(context)?.isCurrent == true) {
        unawaited(_load());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  @override
  void dispose() {
    _retry?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted || _loading || _confirming) return;
    setState(() {
      _loading = true;
      _receiptError = null;
    });
    try {
      final id = await _auth.cachedStudentId();
      if (id == null) throw StateError('حساب دانش‌آموز در دسترس نیست.');
      try {
        final profile=await _auth.cachedLearningProfile(id);
        final personal = await readPersonalPlanAndReports(_auth.studyToolScope(id));
        final reports = await _auth.activityStore().read(id);
        if (!mounted) return;
        setState(() {
          _curriculum=ActiveCurriculum.fromProfile(profile);
          _personalTasks = personal.tasks;
          _personalReports = personal.reports;
          _centralReports = reports;
          _personalReadFailed = false;
        });
      } catch (_) {
        if (mounted) setState(() {
          _personalReadFailed = true;
          _personalTasks = []; _personalReports = []; _centralReports = [];
        });
      }
      final cached = await _auth.cachedCounselor(id);
      final pending = await _auth.pendingPlanTasks(id);
      if (!mounted) return;
      setState(() {
        _counselor = cached;
        _pending = pending;
      });
      _updatePlanNotice(cached);
      final counselor = await _auth.fetchCounselor(id);
      if (!mounted) return;
      setState(() {
        _counselor = counselor;
        _offline = false;
      });
      _updatePlanNotice(counselor);
      if (pending.isNotEmpty) {
        final result = await _auth.syncPlanTasks(id, counselor);
        if (!mounted) return;
        setState(() => _pending = result);
        _updatePlanNotice(counselor);
      }
    } catch (_) {
      final id = await _auth.cachedStudentId();
      if (mounted)
        setState(() {
          if (id == null) {
            _counselor = null;
            _personalTasks = []; _personalReports = []; _centralReports = [];
            _pending = {};
          }
          _offline = true;
        });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _time(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

  String _taskDate(String value) {
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return fa(value);
    final jalali = Jalali.fromDateTime(parsed);
    return fa('${jalali.year}/${jalali.month}/${jalali.day}');
  }

  Widget _dateChip(DateTime date, DateTime today) => ChoiceChip(
    label: Text('${DateUtils.isSameDay(date, today) ? 'امروز' : _dayName(date)} ${_taskDate(_dateKey(date))}'),
    selected: DateUtils.isSameDay(date, _dateFilter),
    onSelected: (selected) => setState(() => _dateFilter = selected ? date : null),
  );

  @override
  Widget build(BuildContext context) {
    final assignment = _counselor?['assignment'] as Map<String, dynamic>?;
    final plan = _counselor?['plan'] as Map<String, dynamic>?;
    final schedule = plan?['schedule'] as List<dynamic>? ?? [];
    final tasks = (plan?['tasks'] as List? ?? []).cast<Map<String, dynamic>>().where(_curriculum.homework).toList();
    final assignmentId = assignment?['id'] as int?;
    final planId = plan?['id'] as int?;
    bool queued(Map<String, dynamic> task) => _pending.any((entry) =>
        entry.assignment == assignmentId && entry.plan == planId && entry.index == task['index']);
    final now = DateTime.now();
    final today = DateUtils.dateOnly(now);
    final selectedDate = _dateFilter;
    final compareDay = selectedDate ?? today;
    final rows=dailyPlan(compareDay,_personalTasks,publishedForWeek(plan,compareDay),[..._personalReports,..._centralReports],curriculum:_curriculum);
    final advisorMinutes=PlanTotals(rows.where((r)=>r.advisor)).minutes;
    final mine=PlanTotals(rows.where((r)=>r.task!=null)).minutes;
    final local=PlanTotals(dailyPlan(compareDay,[],null,_personalReports)).studied;
    final central=PlanTotals(rows).studied-local;
    final urgent = tasks.where((task) {
      final due = DateTime.tryParse(task['due'] as String);
      return due != null && !due.isAfter(today) && task['completed'] != true && !queued(task);
    }).length;
    final completed = tasks.where((task) => task['completed'] == true).length;
    final queuedCount = tasks.where((task) => task['completed'] != true && queued(task)).length;
    final prior = _pending.where((entry) => entry.assignment != assignmentId || entry.plan != planId).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('تقویم من و مشاور'),
        actions: [
          IconButton(
            tooltip: 'دریافت دوباره برنامه',
            onPressed: _loading || _confirming ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16,16,16,28+MediaQuery.paddingOf(context).bottom),
        children: [
          LearningLandmark(
            world: World.calendar,
            interactiveLight: false,
            title: plan?['title']?.toString() ?? 'مسیر مطالعه با مشاور',
            subtitle: _offline ? 'برنامهٔ ذخیره‌شده' : 'تقویم و تکلیف‌ها',
            sceneEvent: (selectedDate, _weekOffset, plan?['received_at']),
          ),
          if (plan != null && plan['received_at'] == null)
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.notifications_active_outlined),
              title: Text('برنامهٔ جدید مشاور دریافت شد'),
            ),
          if (tasks.isNotEmpty)
            Card(
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('${fa(completed)} از ${fa(tasks.length)} تکلیف تأیید شد'),
                    const SizedBox(height: 7),
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: completed / tasks.length),
                      duration: motionDuration(context, 230),
                      builder: (_, value, __) => LinearProgressIndicator(
                        value: value,
                        borderRadius: BorderRadius.circular(8),
                        semanticsLabel: 'پیشرفت برنامهٔ مشاور',
                      ),
                    ),
                    if (urgent > 0 || queuedCount > 0) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 10,
                        children: [
                          if (urgent > 0) Text('${fa(urgent)} تکلیف با مهلت امروز یا قبل'),
                          if (queuedCount > 0) Text('${fa(queuedCount)} تکلیف در صف ارسال'),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (widget.onPersonal != null)
            OutlinedButton.icon(
              onPressed: () async {
                await widget.onPersonal!();
                if (mounted) await _load();
              },
              icon: const Icon(Icons.calendar_month_outlined),
              label: const Text('باز کردن برنامهٔ شخصی'),
            ),
          if (_loading) const LinearProgressIndicator(),
          if (_offline)
            Text(
              _counselor == null
                  ? 'دریافت اطلاعات مشاور ممکن نشد.'
                  : 'نمایش آخرین وضعیت ذخیره‌شده؛ سرور در دسترس نیست.',
            ),
          if (assignment != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.person_outline_rounded),
                title: Text(assignment['name'] as String),
                subtitle: const Text('مشاور تخصیص‌یافته'),
              ),
            ),
          if (!_loading && !_offline && assignment == null)
            const Text('هنوز مشاوری به حساب شما تخصیص داده نشده است.'),
          if (assignment != null && plan == null)
            const Text('مشاور هنوز برنامه‌ای منتشر نکرده است.'),
          if (!_personalReadFailed)
            ListTile(title: Text('مقایسهٔ برنامه و عملکرد · ${_taskDate(_dateKey(compareDay))}'),
              subtitle: Text('برنامهٔ مشاور: ${fa(advisorMinutes)} · برنامهٔ شخصی: ${fa(mine)} دقیقه\n'
                'گزارش روزانه: ${fa(central)} · گزارش فضای شخصی: ${fa(local)} دقیقه')),
          if (_personalTasks.isNotEmpty || schedule.isNotEmpty || tasks.isNotEmpty || _centralReports.isNotEmpty || _personalReports.isNotEmpty) ...[
            Row(
              children: [
                Expanded(child: ApexSection(_weekOffset == 0 ? 'این هفته' : 'تقویم هفتگی')),
                IconButton(
                  tooltip: 'هفتهٔ قبل', icon: const Icon(Icons.chevron_right),
                  onPressed: () => setState(() {
                    _weekOffset--;
                    _dateFilter = _calendarDate(today, 0);
                  }),
                ),
                IconButton(
                  tooltip: 'هفتهٔ بعد', icon: const Icon(Icons.chevron_left),
                  onPressed: () => setState(() {
                    _weekOffset++;
                    _dateFilter = _calendarDate(today, 0);
                  }),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(label: const Text('همه'), selected: selectedDate == null,
                  onSelected: (_) => setState(() {
                    _dateFilter = null;
                  }),
                ),
                for (var index = 0; index < _days.length; index++)
                  _dateChip(_calendarDate(today, index), today),
              ],
            ),
          ],
          const ApexSection('برنامهٔ شخصی دانش‌آموز'),
          if (_personalReadFailed) const Text('خواندن برنامهٔ شخصی از گوشی ممکن نشد.'),
          for (final task in _personalTasks.where(_curriculum.personal).where((task) => selectedDate == null || localDay(task['date'].toString()) == _dateKey(selectedDate)))
            Card(color: Lesson.of(task['title'].toString()).paper(context),child: ListTile(
              leading: SubjectMark(task['title'].toString()),
              trailing: Icon(task['done'] == true ? Icons.check_circle_outline : Icons.person_outline),
              title: Text(task['title']?.toString() ?? ''),
              subtitle: Text('شخصی · ${_taskDate(task['date']?.toString() ?? '')}'),
            )),
          const ApexSection('برنامهٔ ارسالی مشاور'),
          for (final block in ((publishedForWeek(plan,compareDay)?['schedule'] as List?)??const []).cast<List<dynamic>>().where(
            (block) => _curriculum.allows(block[3].toString(),day:dayKey(compareDay)) && (selectedDate == null ||
                block[0].toString().replaceAll('سه شنبه', 'سه‌شنبه') == _dayName(selectedDate)),
          ))
            Card(
              color: Lesson.of(block[3].toString()).paper(context),
              child: ListTile(
                leading: SubjectMark(block[3].toString()),
                title: Text(block[3].toString()),
                subtitle: Text(
                  'مشاور · ${block[0]} · ${fa(_time(block[1] as int))} تا ${fa(_time(block[2] as int))}'
                  '${block.length>=7?"\n${block[4]} · ${fa(block[5])} تست · ${fa(block[6])} تشریحی":""}',
                ),
              ),
            ),
          if (tasks.isNotEmpty) const ApexSection('تقویم تکالیف مشاور'),
          if (prior > 0)
            ListTile(
              title: Text('${fa(prior)} ثبت محلی مربوط به برنامهٔ قبلی'),
              trailing: TextButton(
                onPressed: _loading || _confirming || _offline ? null : () => _discardPrior(assignmentId, planId),
                child: const Text('پاک کردن صف قبلی'),
              ),
            ),
          for (final task in tasks.where((task) => selectedDate == null || task['due'] == _dateKey(selectedDate)))
            ListTile(
              title: Text(task['title'] as String),
              subtitle: Text('مشاور · ${_taskDate(task['due'] as String)}${queued(task) ? ' · در صف ارسال' : ''}'),
              trailing: task['completed'] == true
                  ? const Icon(Icons.check_circle_outline, semanticLabel: 'انجام شد')
                  : TextButton(
                      onPressed: _loading || _confirming || queued(task) || assignmentId == null || planId == null ? null
                          : () => _homeworkReport(assignmentId, plan!, task),
                      child: const Text('ثبت عملکرد'),
                    ),
            ),
          if (plan != null)
            if (plan['received_at'] != null)
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.check_circle_outline),
                title: Text('دریافت برنامه تأیید شده است'),
              )
            else
              OutlinedButton.icon(
                onPressed: _loading || _confirming || _offline
                    ? null
                    : () => _confirm(plan['id'] as int),
                icon: const Icon(Icons.download_done_rounded),
                label: Text(
                  _confirming ? 'در حال تأیید…' : 'تأیید دریافت برنامه',
                ),
              ),
          if (_receiptError != null) Text(_receiptError!),
        ],
      ),
    );
  }
}

class TestsScreen extends StatelessWidget {
  const TestsScreen({super.key, this.scope, this.studentId, this.grade = '', this.track = ''});
  final int? studentId;
  final String? scope;
  final String grade, track;
  @override
  Widget build(BuildContext context) => LearningLab(scope: scope, studentId: studentId, initialGrade: grade, initialTrack: track);
}

class DailyReportScreen extends StatefulWidget {
  const DailyReportScreen({
    super.key,
    this.active = true,
    this.timerMinutes, this.timerSubject,this.timerId,this.subjects=const [], this.liveRows=const [], this.initialRef,this.initialDay,
    this.timerRevision = 0,
    this.onActivitiesChanged,
  });

  final bool active;
  final String? timerSubject,initialRef,initialDay,timerId;
  final List<String> subjects;
  final List<LiveRow> liveRows;
  final int? timerMinutes;
  final int timerRevision;
  final ValueChanged<List<Map<String, dynamic>>>? onActivitiesChanged;
  @override
  State<DailyReportScreen> createState() => _DailyReportScreenState();
}

class _DailyReportScreenState extends State<DailyReportScreen>
    with WidgetsBindingObserver {
  Timer? _retryTimer;
  final _store = MobileAuthService().activityStore();
  final _subject = TextEditingController();
  String _activityType = 'study';
  final _minutes = TextEditingController(text: '۴۵');
  final _written = TextEditingController(text:'۰');
  String? _ref;
  final _tests = TextEditingController(text: '۰');
  List<Map<String, dynamic>> _feedback = [];
  bool _feedbackLoading = false;
  bool _feedbackUnavailable = false;
  int? _studentId;
  bool _saving = false;
  bool _loadingAccount = false;
  bool _syncing = false;
  String? _error;
  bool _retryNeeded = false;
  int get _pending =>
      _activities.where((item) => item['sync_state'] != 'synced').length;
  List<Map<String, dynamic>> _activities = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.timerMinutes != null) _minutes.text = fa(widget.timerMinutes);
    if (widget.timerSubject != null) _subject.text = widget.timerSubject!;
    _ref=widget.initialRef;
    _draftDay=widget.initialDay??dayKey(DateTime.now());
    if(widget.timerMinutes==null && _ref!=null){
      final selected=widget.liveRows.where((r)=>r.ref==_ref && r.day==_draftDay).firstOrNull;
      if(selected!=null)_minutes.text=selected.minutes>selected.studied?fa(selected.minutes-selected.studied):'';
    }
    _subject.addListener(_paceChanged);
    _tests.addListener(_paceChanged);
    _minutes.addListener(_paceChanged);
    unawaited(_retry());
    _startRetryTimer();
  }

  @override
  void didUpdateWidget(covariant DailyReportScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) unawaited(_loadFeedback());
    if (widget.timerRevision != oldWidget.timerRevision &&
        widget.timerMinutes != null) {
      _timerId=widget.timerId;_ref=widget.initialRef;_draftDay=widget.initialDay;
      _minutes.text = fa(widget.timerMinutes);
      if (widget.timerSubject != null) _subject.text = widget.timerSubject!;
    }
  }

  void _paceChanged() { if (mounted) setState(() {}); }

  Future<void> _loadFeedback() async {
    final id = _studentId;
    if (!mounted || id == null || _feedbackLoading) return;
    setState(() => _feedbackLoading = true);
    try {
      final feedback = await MobileAuthService().fetchReportFeedback(id);
      if (mounted)
        setState(() {
          _feedback = feedback;
          _feedbackUnavailable = false;
        });
    } catch (_) {
      if (mounted) setState(() => _feedbackUnavailable = true);
    } finally {
      if (mounted) setState(() => _feedbackLoading = false);
    }
  }

  void _startRetryTimer() {
    _retryTimer?.cancel();
    _retryTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(_retry());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_retry());
      if (widget.active) unawaited(_loadFeedback());
      _startRetryTimer();
    } else {
      _retryTimer?.cancel();
    }
  }

  Future<void> _retry() async {
    if (!mounted || _loadingAccount) return;
    if (_studentId == null) await _load();
    await _sync(quiet: true);
  }

  Future<void> _load() async {
    if (_loadingAccount) return;
    _loadingAccount = true;
    try {
      final auth = MobileAuthService();
      final studentId =
          await auth.cachedStudentId() ??
          (await auth.fetchStudentProfile())['student_id'] as int;
      final activities = await _store.read(studentId);
      if (!mounted) return;
      setState(() {
        _studentId = studentId;
        _activities = activities;
        _error = null;
      });
      widget.onActivitiesChanged?.call(activities);
      if (widget.active) unawaited(_loadFeedback());
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'برای ثبت گزارش، یک بار با اینترنت مشخصات حساب را دریافت کنید.',
        );
      }
    } finally {
      _loadingAccount = false;
    }
  }

  final _reportScroll=ScrollController();
  String? _lastSavedId;
  String? _draftDay;
  late String? _timerId=widget.timerId;
  Future<void> _save() async {
    if (_studentId == null || _saving) return;
    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      final before = StudyMomentum(studyEntriesFromActivities(_activities), now);
      final written=int.tryParse(latinDigits(_written.text.trim()))??-1;
      if(written<0||written>1000)throw ArgumentError('تعداد تشریحی باید بین ۰ تا ۱۰۰۰ باشد.');
      final day=_draftDay??dayKey(now);
      final row=reportTarget(widget.liveRows,day,_subject.text,_ref);
      final saved = await _store.add(
        timerId:_timerId,live:row?.link(written)??{'day':day,'answered':written},
        studentId: _studentId!,
        subject: _subject.text,
        activityType: _activityType,
        durationMinutes: int.tryParse(latinDigits(_minutes.text.trim())) ?? 0,
        testCount: int.tryParse(latinDigits(_tests.text.trim())) ?? -1,
      );
      final updated = await _store.read(_studentId!);
      if (!mounted) return;
      setState(() {
        _activities = updated;
        _lastSavedId = saved['event_id'] as String;
        _error = null;
      });
      widget.onActivitiesChanged?.call(updated);
      _ref=null;_draftDay=dayKey(DateTime.now());_timerId=null;_minutes.clear();_tests.text='۰';
      _written.text='۰';
      _subject.clear();
      FocusScope.of(context).unfocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if(mounted && _reportScroll.hasClients) _reportScroll.jumpTo(0);
      });
      final medal = StudyMedal.unlocked(
        before, StudyMomentum(studyEntriesFromActivities(updated), now),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (medal != null) StudyMedalNotice(medal),
              Row(children: [
                if (medal == null) ...[
                  const AvaCompanion(celebrating: true, size: 38),
                  const SizedBox(width: 8),
                ],
                const Expanded(child: Text('روی گوشی ذخیره شد · در انتظار ارسال')),
              ]),
            ],
          ),
        ),
      );
      unawaited(_sync(quiet: true));
    } catch (error) {
      if (mounted)
        setState(
          () => _error = error.toString().replaceFirst(
            'Invalid argument(s): ',
            '',
          ),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _sync({bool quiet = false}) async {
    if (!mounted || _studentId == null || _syncing) return;
    if (_pending == 0) return;
    setState(() => _syncing = true);
    try {
      final count = await MobileAuthService().syncStudyActivities(
        _studentId!,
        _store,
      );
      final updated = await _store.read(_studentId!);
      if (!mounted) return;
      setState(() {
        _activities = updated;
        _retryNeeded = false;
      });
      widget.onActivitiesChanged?.call(updated);
      if (widget.active) unawaited(_loadFeedback());
      if (!quiet)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${fa(count)} فعالیت با سرور همگام شد.')),
        );
    } catch (_) {
      final updated = await _store.read(_studentId!);
      if (mounted) {
        setState(() {
          _activities = updated;
          _retryNeeded = true;
        });
        widget.onActivitiesChanged?.call(updated);
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _subject.dispose();
    _minutes.dispose();
    _reportScroll.dispose();
    _written.dispose();
    _tests.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('ثبت مطالعه')),
    body: ListView(
      controller:_reportScroll,
      padding: EdgeInsets.fromLTRB(16, 8, 16, 28+MediaQuery.paddingOf(context).bottom),
      children: [
        if(_lastSavedId!=null)
          for(final item in _activities.where((a)=>a['event_id']==_lastSavedId))
            ListTile(dense:true,
              leading:Icon(item['sync_state']=='synced'?Icons.cloud_done:Icons.schedule),
              title:Text('${item['subject']} · ${item['sync_state']=='synced'?'همگام شد':'ذخیره شد · در صف ارسال'}'),
              subtitle:Text(fa("${item['duration_minutes']} دقیقه · ${item['test_count']} تست · ${item['live']?['answered']??0} تشریحی"))),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              if(_draftDay!=null && _draftDay!=dayKey(DateTime.now())) Text('تاریخ مطالعه · ${fa(_draftDay)}'),
              Text(_timerId==null?'ثبت دستی':'انتقال از زمان‌سنج · زمان را بررسی کن'),
              Builder(builder:(_){
                final rows=widget.liveRows.where((r)=>!r.free && r.day==(_draftDay??dayKey(DateTime.now()))).toList();
                final selected=_ref==''?null:matchLive(rows,_subject.text,ref:_ref);
                return ReportTaskPicker(rows:rows,selected:selected,onChanged:(row)=>setState((){
                  _ref=row?.ref??'';
                  _subject.text=row?.reportSubject??'';
                  _lastSavedId=null;
                  if(_timerId==null && row!=null)_minutes.text=row.minutes>row.studied?fa(row.minutes-row.studied):'';
                }));
              }),
              if (_timerId==null && (widget.liveRows.isEmpty || _ref=='')) Wrap(
                spacing: 8,
                children: [
                  for (final subject in widget.subjects)
                    ActionChip(
                      label: Text(subject),
                      onPressed: () {_ref=null;_subject.text = subject;},
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _subject,
                onChanged:(_)=>setState((){if(_ref!='')_ref=null;}),
                maxLength: 80,
                decoration: const InputDecoration(
                  isDense:true,labelText: 'نام درس',
                  hintText: 'مثلاً زیست‌شناسی',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  for (final (type, label, icon) in [
                    ('study', 'مطالعه', Icons.book_outlined),
                    ('practice', 'تمرین', Icons.quiz_outlined),
                    ('review', 'مرور', Icons.replay),
                    ('video', 'فیلم آموزشی', Icons.play_circle_outline),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      avatar: Icon(icon, size: 18),
                      selected: type == _activityType,
                      onSelected: (_) => setState(() => _activityType = type),
                    ),
                ],
              ),
              if(_timerId==null)MinuteChoices(
                selected: int.tryParse(latinDigits(_minutes.text.trim())),
                onSelect: (value) => setState(() => _minutes.text = fa(value)),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _numberField(_minutes, 'دقیقه مطالعه')),
                  const SizedBox(width: 10),
                  Expanded(child: _numberField(_tests, 'تعداد تست')),
                ],
              ),
              const SizedBox(height:8),
              _numberField(_written, 'تعداد تشریحی'),
              ],
            ),
          ),
        ),
        if (unusualStudyPace(int.tryParse(latinDigits(_minutes.text)) ?? -1, int.tryParse(latinDigits(_tests.text)) ?? 0))
          const Text('تعداد تست نسبت به زمان زیاد است. اگر عددها درست‌اند، گزارشت را ثبت کن.'),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          TextButton(
            onPressed: _retry,
            child: const Text('تلاش مجدد برای دریافت حساب'),
          ),
        ],
        const SizedBox(height: 14),
        MotionPress(
          enabled: _studentId != null && !_saving,
          child: FilledButton.icon(
            onPressed: _studentId == null || _saving ? null : _save,
            icon: const Icon(Icons.save_rounded),
            label: Text(_saving ? 'در حال ذخیره...' : 'ذخیره روی گوشی'),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: Icon(
              _retryNeeded
                  ? Icons.cloud_off_outlined
                  : Icons.cloud_sync_outlined,
            ),
            title: Text(
              _syncing
                  ? 'در حال ارسال'
                  : _pending > 0
                  ? '${fa(_pending)} گزارش در صف ارسال'
                  : _activities.isEmpty
                  ? 'هنوز گزارشی ثبت نشده'
                  : 'گزارش‌ها همگام شدند',
            ),
            subtitle: Text(
              _retryNeeded
                  ? 'ارسال در آخرین تلاش کامل نشد. گزارش‌ها روی گوشی محفوظ‌اند.'
                  : _pending>0?'گزارش‌ها با اتصال دوباره ارسال می‌شوند.':'گزارش‌ها روی این گوشی ذخیره می‌شوند.',
            ),
          ),
        ),
        OutlinedButton.icon(
          onPressed: _studentId == null || _syncing || _pending == 0
              ? null
              : () => _sync(),
          icon: const Icon(Icons.sync_rounded),
          label: Text(
            _syncing
                ? 'در حال همگام‌سازی...'
                : 'ارسال گزارش‌های ذخیره‌شده به سرور',
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                'بازخورد مشاور',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              tooltip: 'دریافت بازخورد',
              onPressed: _studentId == null || _feedbackLoading
                  ? null
                  : _loadFeedback,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (_feedbackLoading) const LinearProgressIndicator(),
        if (_feedbackUnavailable) const Text('تازه‌سازی بازخورد ممکن نشد.'),
        if (_feedback.isEmpty && !_feedbackLoading && !_feedbackUnavailable)
          const Text('هنوز بازخوردی دریافت نشده است.'),
        for (final item in _feedback)
          Card(
            child: ListTile(
              leading: const Icon(Icons.chat_bubble_outline),
              title: Text('${item['subject']} · ${item['counselor_name']}'),
              subtitle: Text(item['message'] as String),
            ),
          ),
        const SizedBox(height: 24),
        Text(
          fa('فعالیت‌های ثبت‌شده (${_activities.length})'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        for (final activity in _activities.where((a)=>_lastSavedId==null||a['event_id']!=_lastSavedId).take(20))
          Card(
            child: ListTile(
              title: Text((activity['timer_id']==null?'':'زمان‌سنج · ')+(activity['subject'] as String)),
              subtitle: Text(
                '${fa(activity['duration_minutes'])} دقیقه · ${fa(activity['test_count'])} تست · ${fa(activity['live']?['answered']??0)} تشریحی',
              ),
              leading: Icon(
                activity['sync_state'] == 'synced'
                    ? Icons.cloud_done_outlined
                    : Icons.schedule_rounded,
              ),
              trailing: Text(
                activity['sync_state'] == 'synced'
                    ? 'همگام شد'
                    : 'در صف ارسال',
              ),
            ),
          ),
      ],
    ),
  );

  Widget _numberField(TextEditingController controller, String label) =>
      TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [
          persianNumber,
          FilteringTextInputFormatter.allow(RegExp('[۰-۹]')),
          LengthLimitingTextInputFormatter(4),
        ],
        decoration: InputDecoration(labelText: label, contentPadding:const EdgeInsets.symmetric(horizontal:8,vertical:14)),
      );
}

class StudentProfileScreen extends StatefulWidget {
  const StudentProfileScreen({
    super.key,
    this.onLoggedOut,
    this.onThemeChanged,
    this.onProfileLoaded,
  });
  final VoidCallback? onLoggedOut;
  final ValueChanged<bool>? onThemeChanged;
  final VoidCallback? onProfileLoaded;

  @override
  State<StudentProfileScreen> createState() => _StudentProfileScreenState();
}

class _StudentProfileScreenState extends State<StudentProfileScreen> {
  late Future<Map<String, dynamic>> _profile;

  @override
  void initState() {
    super.initState();
    _profile = _fetchProfile();
  }

  Future<Map<String, dynamic>> _fetchProfile() async {
    final profile = await MobileAuthService().fetchStudentProfile();
    if (mounted) widget.onProfileLoaded?.call();
    return profile;
  }

  void _retry() => setState(() {
    _profile = _fetchProfile();
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('حساب من'),
      actions: [
        if (widget.onThemeChanged != null)
          IconButton(
            tooltip: Theme.of(context).brightness == Brightness.dark
                ? 'حالت روز'
                : 'حالت شب',
            onPressed: () => widget.onThemeChanged!(
              Theme.of(context).brightness != Brightness.dark,
            ),
            icon: Icon(
              Theme.of(context).brightness == Brightness.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
          ),
        IconButton(
          tooltip: 'خروج از حساب',
          onPressed: widget.onLoggedOut,
          icon: const Icon(Icons.logout),
        ),
      ],
    ),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _profile,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.wifi_off_rounded, size: 42),
                  const SizedBox(height: 12),
                  const Text(
                    'دریافت مشخصات ممکن نشد. اتصال اینترنت را بررسی کنید.',
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _retry,
                    child: const Text('تلاش دوباره'),
                  ),
                ],
              ),
            ),
          );
        }
        final data = snapshot.data!;
        String value(String key) {
          final v = data[key]?.toString().trim() ?? '';
          return v.isEmpty ? 'ثبت نشده' : v;
        }

        final fullName = '${value('first_name')} ${value('last_name')}';
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const WorldScene(world: World.sanctuary, title: 'پروفایل دانش‌آموز'),
            Card(
              child: ListTile(
                leading: SubjectMark(fullName),
                title: Text(
                  fullName,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                subtitle: const Text('اطلاعات تأییدشدهٔ مرکز ترنم همدلی'),
              ),
            ),
            const SizedBox(height: 14),
            _profileItem('پایه تحصیلی', value('grade')),
            if (!isNinthGrade(value('grade')))
              _profileItem('رشته تحصیلی', value('track')),
            _profileItem('شهر', value('city')),
            if (widget.onThemeChanged case final ValueChanged<bool> changeTheme)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.tune_rounded),
                  title: const Text('تنظیمات ظاهر'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => PreferencesScreen(
                      dark: Theme.of(context).brightness == Brightness.dark,
                      onThemeChanged: changeTheme,
                    ),
                  )),
                ),
              ),

            const SizedBox(height: 18),
            const Text(
              'این اطلاعات از پرونده ثبت‌شده شما در مرکز دریافت می‌شود. '
              'در صورت نیاز به اصلاح، با مرکز ترنم همدلی تماس بگیرید.',
              style: TextStyle(fontSize: 14, height: 1.8),
            ),
          ],
        );
      },
    ),
  );

  Widget _profileItem(String label, String value) => Card(
    child: ListTile(
      title: Text(label, style: const TextStyle(fontSize: 14)),
      subtitle: Text(
        value,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
  );
}
