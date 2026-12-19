import '../services/active_curriculum.dart';
import '../services/plan_insights.dart';
import 'report_task_picker.dart';
import 'dart:async';
import '../services/live_plan.dart';
import '../services/plan_choice.dart';
import 'live_plan_sheet.dart';
import 'lesson_time.dart';
import '../services/plan_reminders.dart';
import '../theme/apex_motion.dart';
import 'advisor_screen.dart';
import '../services/personal_workspace.dart';
import '../services/mobile_auth_service.dart';
import 'student_sections.dart';
import 'learning_lab.dart';
import 'learning_start.dart';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/encrypted_backup.dart';
import 'growth_space.dart';
import '../theme/appearance.dart';
import '../theme/app_theme.dart';
import '../theme/apex_components.dart';
import '../services/study_momentum.dart';
import '../services/study_medals.dart';
import 'apex_dashboard.dart';
import 'focus_screen.dart';
import 'study_reminder_screen.dart';
import 'wellbeing_screen.dart';
import '../theme/journey_art.dart';
import '../theme/education_profile.dart';
import '../theme/world_scene.dart';
import '../theme/field_art.dart';
import '../theme/student_navigation.dart';
import 'preferences_screen.dart';

/// Shared agenda for local, simulated and authenticated student scopes.
class ApexDemoScreen extends StatefulWidget {
  const ApexDemoScreen({
    super.key,
    this.onThemeChanged,
    this.accountScope, this.onServices,
    this.studentId,
    this.openPlan = false,
    this.simulation = false,
  });
  final Future<int?> Function(List<LiveRow> Function(DateTime) rows)? onServices;
  final int? studentId;
  final bool openPlan, simulation;
  final String? accountScope;
  final ValueChanged<bool>? onThemeChanged;
  @override
  State<ApexDemoScreen> createState() => _ApexDemoScreenState();
}

class _ApexDemoScreenState extends State<ApexDemoScreen> with WidgetsBindingObserver {
  Timer? _refreshTimer;
  bool _refreshingDashboard = false;
  final _demoAppearance = ValueNotifier<Appearance>((style: ApexStyle.energetic, guide: ApexGuide.ava));
  bool _demoReceipt = false, _demoTaskDone = false;
  String? _demoDay;
  String get _samplePlanDay => _demoDay ?? today;
  String get storageKey => personalWorkspaceKey(widget.accountScope);
  String get _scope => widget.accountScope == null
      ? 'personal'
      : 'personal_${widget.accountScope}';
  static const _secureStorage = FlutterSecureStorage();

  Future<String?> _readWorkspace(String key) async {
    return readPersonalWorkspace(key, widget.accountScope);
  }

  Future<bool> _writeWorkspace(String key, String value) async {
    try {
      if (widget.accountScope == null) {
        final prefs = await SharedPreferences.getInstance();
        return await prefs.setString(key, value);
      }
      await _secureStorage.write(key: key, value: value);
      return true;
    } catch (_) {
      return false;
    }
  }

  String get themeKey => widget.simulation ? 'conference_student_v1_dark' : 'apex360_dark_mode';
  bool? darkMode;

  Future<void> toggleTheme(bool dark) async {
    setState(() => darkMode = dark);
    if (widget.onThemeChanged case final callback?) {
      callback(dark);
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (await prefs.setBool(themeKey, dark)) return;
    } catch (_) {
      // The current appearance can still be used for this session.
    }
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ذخیره تنظیم نمایش ممکن نشد.')),
      );
  }

  final planScroll = ScrollController();
  final reportScroll = ScrollController();
  final taskController = TextEditingController();
  final subjectController = TextEditingController();
  final topicController = TextEditingController();
  final noteController = TextEditingController();
  Map? _published;
  DateTime _anchor=DateTime.now();
  bool _weekly=true;
  bool _fromLive=false;
  int _goalTests=0,_goalWritten=0,_answered=0;
  List<PlanMap> _activities=[];
  String? _reportRef,_reportDay,_timerId;

  ActiveCurriculum get _curriculum=>ActiveCurriculum(studentGrade,studentTrack);
  List<LiveRow> _rows(DateTime d)=>dailyPlan(d,tasks,widget.simulation?
      {'id':0,'tasks':[{'index':0,'title':'ریاضی','due':_samplePlanDay,'plannedMinutes':20,'completed':_demoTaskDone}]}:publishedForWeek(_published,d),
      [...reports,..._activities],curriculum:_curriculum);

  final _feedbackByEvent=<String>{};
  DateTime? _feedbackTime;
  bool _fetchingFeedback=false;
  Future<void> _refreshWeekFeedback()async{
    final id=widget.studentId,assignment=_assignment;
    if(id==null || assignment==null || _fetchingFeedback || _activities.isEmpty ||
       (_feedbackTime!=null && DateTime.now().difference(_feedbackTime!).inSeconds<45))return;
    _fetchingFeedback=true;
    try{
      final items=await MobileAuthService().fetchReportFeedback(id);
      if(!mounted || widget.studentId!=id || assignment!=_assignment)return;
      setState((){
        _feedbackTime=DateTime.now();
        _feedbackByEvent.clear();
        for(final item in items){
          if(item['event_id'] is String && item['message'] is String){
            _feedbackByEvent.add(item['event_id'] as String);
          }
        }
      });
    } catch(_){ /* Keep this assignment's previous hints when disconnected. */ }
    finally{_fetchingFeedback=false;}
  }

  Map<DateTime,List<LiveRow>> _sheet(){
    final first=_weekly?weekStart(_anchor):shiftDay(_anchor,0);
    final sheet={for(var i=0;i<(_weekly?7:1);i++)shiftDay(first,i):_rows(shiftDay(first,i))};
    for(final row in sheet.values.expand((x)=>x)){
      row.hasFeedback=row.eventIds.any(_feedbackByEvent.contains);
    }
    return sheet;
  }

  void _editLive([LiveRow? row]){
    final t=row?.task;
    setState((){
      _fromLive=true;
      _planPart=1;
      composingTask=true;
      editingTaskIndex=t==null?null:tasks.indexOf(t);
      _startMinute=row?.start;
      invalidTaskDuration=false;
      taskController.text=row?.subject??'';
      topicController.text=row?.topic??'';
      selectedDate=row==null?_anchor:DateTime.parse(row.day);
      plannedMinutes=row?.minutes??25;
      priority=t?['priority'] as int? ?? 2;
      _goalTests=row?.tests??0;
      _goalWritten=row?.written??0;
      planFormVersion++;
    });
    if(planScroll.hasClients)planScroll.jumpTo(0);
  }

  void _recordLive(LiveRow r){
    if(widget.studentId!=null){
      _openCentralReport(subject:r.reportSubject,ref:r.ref,day:r.day);
      return;
    }
    if(editingReportIndex!=null){
      setState(()=>tab=3);
      return;
    }
    setState((){
      linkedTaskIndex=r.task==null?null:tasks.indexOf(r.task!);
      _timerId=null;_reportRef=r.ref;_reportDay=r.day;
      subjectController.text=r.subject;
      completeLinkedTask=false;
      minutes=r.minutes>r.studied?(r.minutes-r.studied).clamp(1,600):0;
      tests=0;_answered=0;
      reportFormVersion++;
      tab=3;
    });
  }

  Set<String> _review={};
  void _updateAdvisorPlan(Map? plan) {
    _published=plan;

  }
  String _firstName = '';
  int? _startMinute;
  int plannedMinutes = 60, priority = 2;
  bool invalidTaskDuration = false;
  int? linkedTaskIndex;
  int? editingTaskIndex;
  int planFormVersion = 0;
  bool composingTask = false;
  String? filterDay;
  bool? completedTaskFilter;
  bool completeLinkedTask = false;
  int reportFormVersion = 0;
  int? editingReportIndex;
  DateTime selectedDate = DateTime.now();
  String get selectedDay => selectedDate.toIso8601String().substring(0, 10);
  int tab = 0, minutes = 45, tests = 0, satisfaction = 7, mood = 3, stress = 3;
  bool ready = false;
  bool loadFailed = false;
  final nameController = TextEditingController();
  final gradeController = TextEditingController();
  final trackController = TextEditingController();
  String studentName = '', studentGrade = '', studentTrack = '';
  List<Map<String, dynamic>> tasks = [], reports = [];
  String persianDate(String raw) {
    final date = DateTime.tryParse(raw);
    if (date == null) return raw;
    final j = Jalali.fromDateTime(date);
    return fa(
      '${j.year}/${j.month.toString().padLeft(2, '0')}/${j.day.toString().padLeft(2, '0')}',
    );
  }

  String get today => dayKey(DateTime.now());
  late String _displayDay=today;
  void _rollDay(){
    final current=today;
    if(_displayDay==current)return;
    if(filterDay==_displayDay)filterDay=current;
    if(dayKey(_anchor)==_displayDay)_anchor=DateTime.now();
    if(!composingTask && selectedDay==_displayDay)selectedDate=DateTime.now();
    _displayDay=current;
    _privateMood=null;
    unawaited(_loadPrivateMood());
    unawaited(_syncPlanAlarms());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _displayDay=today;
    _launch.setMethodCallHandler((call)async{
      if(call.method=='ready')unawaited(_startFromNotification());
    });
    _startDashboardTimer();
    _demoAppearance.addListener(_appearanceChanged);
    if (widget.openPlan) tab = 1;
    _loadPrivateMood();
    load();
  }

  static const _launch=MethodChannel('apex360/studyLaunch');
  bool _takingLaunch=false;
  Future<void> _startFromNotification() async {
    if(!mounted || !ready || loadFailed || _takingLaunch || _openingFocus ||
        ModalRoute.of(context)?.isCurrent!=true) return;
    _takingLaunch=true;
    try {
      final request=await _launch.invokeMapMethod<String,dynamic>('take',_scope);
      if(!mounted || request==null || ModalRoute.of(context)?.isCurrent!=true)return;
      final now=DateTime.now();
      final row=alarmTarget(_rows(now),request,now);
      if(row==null){
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('این نوبت تغییر کرده یا به پایان رسیده است. برنامهٔ امروز را ببین.')));
        return;
      }
      await openFocus(initialMinutes:(row.minutes-row.studied).clamp(1,720),
        autoStart:true,slot:row.slot,task:row.task,live:row);
    } on MissingPluginException {
      // Only Android provides notification actions.
    } on PlatformException {
      if(mounted)openTodayPlan();
    } finally { _takingLaunch=false; }
  }

  void _startDashboardTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!mounted || !ready || ModalRoute.of(context)?.isCurrent != true) return;
      setState(_rollDay);
      if (widget.studentId != null) unawaited(_refreshDashboard());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startDashboardTimer();
      if (ready && mounted) { unawaited(_startFromNotification()); _profileFresh=false;setState(_rollDay); unawaited(_refreshDashboard()); }
    } else { _refreshTimer?.cancel(); }
  }

  void _appearanceChanged() { if (mounted) setState(() {}); }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final preference = prefs.get(themeKey);
      if (preference is bool) darkMode ??= preference;
      final raw = await _readWorkspace(storageKey);
      if (raw == null && widget.simulation) {
        studentName = 'رها · حساب نمونه';
        studentGrade = 'نهم';
        tasks = [{'title': 'زبان', 'topic': 'مرور واژگان', 'date': today, 'plannedMinutes': 10, 'priority': 2, 'done': false}];
        reports = [{'subject': 'ریاضی', 'date': today,'live':{'day':today,'ref':'h-0-0'}, 'minutes': 15, 'tests': 2, 'satisfaction': 7, 'mood': 3, 'stress': 2, 'note': ''}];
        _demoDay = today;
        nameController.text = studentName;
        gradeController.text = studentGrade;
        if (!await save()) throw StateError('sample workspace unavailable');
      }
      if (widget.studentId != null) {
        Map<String, dynamic>? profile;
        try {
          profile = await MobileAuthService().cachedLearningProfile(widget.studentId!);
        } catch (_) {
          // A missing profile must not prevent opening the local plan.
        }
        _firstName = profile?['first_name']?.toString().trim() ?? '';
        studentGrade = profile?['grade']?.toString() ?? '';
        studentTrack = profile?['track']?.toString() ?? '';
        gradeController.text = studentGrade;
        trackController.text = studentTrack;
      }
      if (raw != null) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        if (widget.simulation) {
          _demoDay = data['demoDay'] as String? ?? today;
          _demoReceipt = data['demoReceipt'] == true;
          _demoTaskDone = data['demoTaskDone'] == true;
        }
        studentName = data['studentName']?.toString() ?? '';
        final identity=learningIdentity(studentGrade,studentTrack,data);
        studentGrade=identity.$1;studentTrack=identity.$2;
        nameController.text = studentName;
        gradeController.text = studentGrade;
        trackController.text = studentTrack;
        _weekRows=_storedWeeks(data);
        tasks = (data['tasks'] as List<dynamic>)
            .map((v) => Map<String, dynamic>.from(v as Map))
            .toList();
        reports = (data['reports'] as List<dynamic>)
            .map((v) => Map<String, dynamic>.from(v as Map))
            .toList();
      }
      // Freeze index-based v53 identities in memory before any reorder.
      for(final (i,t) in tasks.indexed){
        t['id']??='legacy-${localDay(t['date'].toString())}-${clockMinute(t['startMinute'])}-$i';
      }
      for(final item in [...tasks,...reports]){
        if(item['date'] is String)item['date']=localDay(item['date']);
      }
      if (mounted) setState(() => ready = true);
      unawaited(_readReview());
      await _syncPlanAlarms();
      if(widget.studentId==null)unawaited(_startFromNotification());
      await _refreshDashboard();

    } catch (_) {
      if (mounted) setState(() => loadFailed = true);
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'خواندن داده‌ها ممکن نشد. برای حفاظت از اطلاعات، ثبت غیرفعال است.',
            ),
          ),
        );
    }
  }

  DateTime? _lastProfile;
  bool _profileFresh=false;
  Future<void> _reloadProfile(MobileAuthService auth,int id) async {
    try {
      final profile=await auth.fetchStudentProfile(expectedId:id);
      if(!mounted||widget.studentId!=id)return;
      setState((){
        _lastProfile=DateTime.now();_profileFresh=true;
        final identity=learningIdentity(profile['grade']?.toString()??'',profile['track']?.toString()??'',
         {'studentGrade':studentGrade,'studentTrack':studentTrack});
        studentGrade=identity.$1;studentTrack=identity.$2;
        _reconcileDraft();
        gradeController.text=studentGrade;
        trackController.text=studentTrack;
      });
    } catch(_) { /* Keep this student's cached curriculum while offline. */ }
  }

  Future<void> _refreshDashboard() async {
    final id = widget.studentId;
    if (id == null || _refreshingDashboard) return;
    _refreshingDashboard = true;
    final auth = MobileAuthService();
    try {
      final entries = await auth.activityStore().read(id);
      final cached = await auth.cachedCounselor(id);
      if (!mounted) return;
      setState(() {
        _activities=entries;
        _updateAdvisorPlan(cached?['plan'] as Map?);
      });
      if(_assignment!=cached?['assignment']?['id']){_feedbackByEvent.clear();_feedbackTime=null;}
      _assignment=cached?['assignment']?['id'] as int?;
      unawaited(_startFromNotification());
      if (!mounted) return;
      await _syncPlanAlarms();
      final data = await auth.fetchCounselor(id);
      if(mounted && (!_profileFresh || _lastProfile==null ||
          DateTime.now().difference(_lastProfile!).inMinutes>=5))await _reloadProfile(auth,id);
      if (mounted) {
        if(_assignment!=data['assignment']?['id']){_feedbackByEvent.clear();_feedbackTime=null;}
        _assignment=data['assignment']?['id'] as int?;
        if(tab==1)unawaited(_refreshWeekFeedback());
        setState(() => _updateAdvisorPlan(data['plan'] as Map?));
        unawaited(_shareTargets());
        await _syncPlanAlarms();
        if(data['plan']==null)await PlanReminders.replace(_scope,'advisor',[],reviews:[]);
        if(mounted && _activities.any((row)=>row['sync_state']=='pending')){
          final store=auth.activityStore();
          try{
            await auth.syncStudyActivities(id,store);
          } finally {
            final updated=await store.read(id);
            if(mounted && await auth.cachedStudentId()==id && mounted){
              setState(()=>_activities=updated);
            }
          }
        }
      }
    } catch (_) { /* The cached plan and its on-device reminders remain available. */ } finally { _refreshingDashboard = false; }
  }

  Future<void> _syncPlanAlarms()async{
    final now=DateTime.now();
    final curriculum=_curriculum;
    final rows=_rows(now);
    final personal=reminderAgenda(curriculum,personal:tasks,completed:rows);
    if(widget.studentId!=null && await MobileAuthService().cachedStudentId()!=widget.studentId)return;
    await PlanReminders.replace(_scope,'personal',personal.slots,
      reviews:widget.simulation?const []:personal.reviews);
    if(widget.studentId!=null && _published!=null){
      final advisor=reminderAgenda(curriculum,advisor:publishedForWeek(_published,now),completed:rows);
      await PlanReminders.replace(_scope,'advisor',advisor.slots,reviews:advisor.reviews);
    }
    for(final row in rows.where((r)=>r.active&&r.slot!=null)){
      await PlanReminders.started(_scope,row.slot!,now,_scope,completed:row.complete);
    }
  }

  int? _assignment;
  bool _sending=false,_resend=false;
  String? _planNotice;
  Future<void> _shareTargets()async{
    final id=widget.studentId;
    if(id==null||widget.simulation||!ready||loadFailed||_assignment==null)return;
    if(_sending){_resend=true;return;}
    _sending=true;
    try{
      do{
        _resend=false;
        final assignment=_assignment;
        if(assignment==null)return;
        final curriculum=_curriculum;
        final cells=<PlanMap>[
          for(final (i,t) in tasks.indexed)if(curriculum.personal(t)){
            'ref':"p-${t['id']??'legacy-${t['date']}-${clockMinute(t['startMinute'])}-$i'}",
            'day':t['date'],'subject':t['title'],'topic':t['topic']??'',
            'start':clockMinute(t['startMinute']),'position':t['weekRow'],
            'minutes':t['plannedMinutes']??0,'tests':t['plannedTests']??0,
            'written':t['plannedWritten']??0,'checked':t['done']==true,
          }
        ];
        await MobileAuthService().shareTargets(id,assignment,cells);
        if(mounted&&_planNotice!=null)setState(()=>_planNotice=null);
      }while(mounted&&_resend);
    }catch(e){
      if(mounted)setState(()=>_planNotice=e is StateError?'نسخهٔ برنامه را با مشاور بررسی کن.':'برنامه روی گوشی ذخیره شده و در انتظار ارسال است.');
    }finally{_sending=false;}
  }

  Future<bool> save() async {
    final success = await _writeWorkspace(
      storageKey,
      jsonEncode({
        if (widget.simulation) ...{'demoDay': _samplePlanDay, 'demoReceipt': _demoReceipt, 'demoTaskDone': _demoTaskDone},
        if(_weekRows.isNotEmpty)'weekRows':_weekRows,'tasks': tasks,
        'reports': reports,
        'studentName': studentName,
        'studentGrade': studentGrade,
        'studentTrack': studentTrack,
      }),
    );
    if (!success && mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ذخیره اطلاعات ناموفق بود.')),
      );
    if (success) {await _syncPlanAlarms();unawaited(_shareTargets());}
    return success;
  }

  Future<void> addTask() async {
    final name = taskController.text.trim();
    if(!_curriculum.allows(name,day:selectedDay)){
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('این درس با پایه یا رشتهٔ فعلی هماهنگ نیست.')));
      return;
    }
    if (name.isEmpty || invalidTaskDuration || (_startMinute!=null && plannedMinutes<1)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
        name.isEmpty
            ? 'نام فعالیت را وارد کن.'
            : 'مدت فعالیت را با عدد معتبر وارد کن.',
      )));
      return;
    }
    setState(() {
      final task = <String, dynamic>{
        'id': editingTaskIndex == null ? DateTime.now().microsecondsSinceEpoch.toString()
            : tasks[editingTaskIndex!]['id'] ?? DateTime.now().microsecondsSinceEpoch.toString(),
        'startMinute': _startMinute,
        'title': name,
        'topic': topicController.text.trim(),
        'date': selectedDay,
        'plannedMinutes': plannedMinutes,
        'plannedTests':_goalTests,'plannedWritten':_goalWritten,
        'priority': priority,
        'done': false,
      };
      if (editingTaskIndex != null) {
        final i = editingTaskIndex!;
        tasks[i] = {...tasks[i], ...task, 'done': tasks[i]['done']};
      } else {
        tasks.insert(0, task);
      }
      editingTaskIndex = null;
      composingTask = false;
      if(_fromLive){_anchor=selectedDate; _planPart=3; _fromLive=false;}
      filterDay = selectedDay;
      completedTaskFilter = null;
      linkedTaskIndex = null;
      completeLinkedTask = false;
      reportFormVersion++;
      planFormVersion++;
    });
    taskController.clear();
    topicController.clear();
    await save();
  }

  String canonicalSubject(String value) {
    final name = value.trim().replaceAll('ي', 'ی').replaceAll('ك', 'ک');
    return name == 'ریاضیات' ? 'ریاضی' : name;
  }

  void _reconcileDraft(){
    if(editingReportIndex!=null || _curriculum.allows(subjectController.text,day:_reportDay))return;
    if(_timerId!=null){
      _reportRef='';linkedTaskIndex=null;completeLinkedTask=false;
    }else{
      resetReport();
    }
  }

  void resetReport() {
    editingReportIndex = null;
    linkedTaskIndex = null;
    completeLinkedTask = false;
    subjectController.clear();
    noteController.clear();
    minutes = 45;
    tests = 0;
    _answered=0; _timerId=null; _reportRef=null; _reportDay=null;
    satisfaction = 7;
    mood = 3;
    stress = 3;
    reportFormVersion++;
  }

  bool _savingReport=false;
  Future<void> addReport() async {
    if(_savingReport)return;
    _savingReport=true;
    try{await _commitReport();}finally{_savingReport=false;}
  }

  Future<void> _commitReport() async {
    final name = canonicalSubject(subjectController.text);
    if (name.isEmpty || (minutes==0 && tests==0 && _answered==0) ||
        minutes < 0 ||
        minutes > 600 ||
        tests < 0 ||
        tests > 1000 || _answered<0 || _answered>1000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'نام درس، مدت ۰ تا ۶۰۰ دقیقه و ۰ تا ۱۰۰۰ تست و تشریحی را وارد کنید.',
          ),
        ),
      );
      return;
    }
    final before = momentum;
    final isNew = editingReportIndex == null;
    if(isNew && _timerId!=null && reports.any((r)=>r['timer_id']==_timerId)){
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('زمان این نوبت قبلاً ثبت شده است.')));
      return;
    }
    final savedMood = mood;
    final oldReports=List<PlanMap>.of(reports);
    final oldIndex=editingReportIndex;
    final previous=editingReportIndex==null?null:reports[editingReportIndex!];
    final reportDay=(previous?['date']??_reportDay??today) as String;
    final rows=_rows(DateTime.parse(reportDay));
    final LiveRow? row;
    try{
      row=reportTarget(rows,reportDay,name,_reportRef??previous?['live']?['ref']);
    }on ArgumentError catch(e){
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.message.toString())));
      return;
    }
    final oldDone=row?.task?['done'];
    setState(() {
      final task=row?.task;
      if(task!=null)task['done']=false;
      final report = <String, dynamic>{
        ...?previous,
        if(_timerId!=null)'timer_id':_timerId,
        'subject': name,
        'date': reportDay,
        'linkedTitle': row?.task?['title'],
        'linkedDate': row?.task?['date'],
        'minutes': minutes,
        'tests': tests,'answered':_answered,
        'live':row?.link(_answered)??{'day':reportDay,'answered':_answered},
        'satisfaction': satisfaction,
        'mood': mood,
        'stress': stress,
        'note': noteController.text.trim(),
      };
      if (editingReportIndex == null) {
        reports.insert(0, report);
      } else {
        reports[editingReportIndex!] = report;
      }
      if(row!=null && task!=null){
        final updated=_rows(DateTime.parse(reportDay)).where((r)=>r.ref==row!.ref).firstOrNull;
        task['done']=updated?.complete==true || (completeLinkedTask && minutes>0 &&
          row.minutes+row.tests+row.written==0);
      }
      editingReportIndex = null;
    });
    final stored = await save();
    if(!mounted)return;
    if(!stored){
      setState((){
        reports=oldReports;
        editingReportIndex=oldIndex;
        if(row?.task!=null)row!.task!['done']=oldDone;
      });
      return;
    }
    setState(resetReport);
    final medal = StudyMedal.unlocked(before, momentum);
    if (medal != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 4),
        content: StudyMedalNotice(medal),
        action: SnackBarAction(
            label: 'پیشرفت', onPressed: () => setState(() => tab = 2)),
      ));
    } else if (isNew) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 3),
          action: SnackBarAction(
              label: 'پیشرفت', onPressed: () => setState(() => tab = 2)),
          content: Row(children: [
            TweenAnimationBuilder<double>(
                tween: Tween(begin: .7, end: 1),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 340),
                curve: Curves.easeOutBack,
                builder: (_, v, child) =>
                    Transform.scale(scale: v, child: child),
                child:
                    AvaCompanion(celebrating: true, mood: savedMood, size: 40)),
            const SizedBox(width: 10),
            const Expanded(child: Text('گزارش روی گوشی ذخیره شد.')),
          ])));
    }
  }

  @override
  void dispose() {
    _launch.setMethodCallHandler(null);
    _refreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _demoAppearance.dispose();
    planScroll.dispose();
    reportScroll.dispose();
    taskController.dispose();
    subjectController.dispose();
    topicController.dispose();
    noteController.dispose();
    nameController.dispose();
    gradeController.dispose();
    trackController.dispose();
    super.dispose();
  }

  Widget heading(String label) => ApexSection(label);

  List<StudyEntry> get studyEntries => [
    for(final r in uniqueReports([...reports,..._activities]))
      if (DateTime.tryParse(reportDay(r)??'') case final DateTime date)
        (day:date,minutes:(r['duration_minutes']??r['minutes']??0) as int,
         tests:(r['test_count']??r['tests']??0) as int),
  ];

  StudyMomentum get momentum => StudyMomentum(studyEntries, DateTime.now());

  void openTodayPlan() => setState(() {
        unawaited(_refreshWeekFeedback());
        if (editingTaskIndex == null) selectedDate = DateTime.now();
        filterDay = today;
        completedTaskFilter = null;
        tab = 1;
        _planPart=3; _anchor=DateTime.now(); _weekly=true;
      });

  void reportTask(int index) {
    final date=DateTime.tryParse(localDay(tasks[index]['date'].toString()));
    final row=date==null?null:_rows(date).where((r)=>identical(r.task,tasks[index])).firstOrNull;
    if(row!=null){_recordLive(row);return;}
    _selectSection(3);
  }

  bool _openingFocus = false;

  Future<void> openFocus(
      {int initialMinutes = 25,
      bool autoStart = false,
      Map<String, dynamic>? task, StudySlot? slot,LiveRow? live}) async {
    if (_openingFocus) return;
    if(live?.task!=null && live!.task!['id']==null){
      // Keep the legacy key stable through reordering. Starting or transferring
      // a timer must not write workspace bytes until the student saves.
      live.task!['id']=live.ref.substring(2);
    }
    if (editingReportIndex != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'برای انتقال زمان، ابتدا ویرایش گزارش قبلی را تمام کن.',
          ),
        ),
      );
      setState(() => tab = 3);
      return;
    }
    String? transferId,transferredSubject, transferredRef, transferredDay;
    final int? duration;
    _openingFocus = true;
    try {
      duration = await Navigator.of(context).push(
        MaterialPageRoute<int>(
          builder: (_) => Theme(
            data: offlineTheme,
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: FocusScreen(
                subjects:{..._rows(DateTime.now()).where((r)=>!r.free).map((r)=>r.reportSubject),...subjectChoices}.toList(),
                scope: initialMinutes == 5 ? 'challenge_$_scope' : _scope,
                challenge: initialMinutes == 5,
                initialMinutes: initialMinutes,
                autoStart: autoStart,
                onSubjectTransferred: (subject) => transferredSubject = subject,
                taskRef:live?.ref,taskDay:live?.day,
                onSessionTransferred:(session){
                  transferId=session.timerId??DateTime.now().microsecondsSinceEpoch.toString();transferredRef=session.ref;transferredDay=session.day;
                },
                intendedTask: live?.reportSubject??slot?.subject ?? task?['title']?.toString(),
                onStarted: (subject) async {
                  if (subject == null) return;
                  final now = DateTime.now();
                  final matching = _rows(now).where((r)=>!r.complete).map((r)=>r.slot).whereType<StudySlot>().where((s) {
                    final at = s.onDay(now);
                    return at != null && s.subject == subject && !now.isBefore(at.subtract(const Duration(minutes:10)))
                        && now.isBefore(at.add(Duration(minutes:s.duration)));
                  });
                  final selected = slot?.subject == subject ? slot : matching.length == 1 ? matching.single : null;
                  if (selected != null) await PlanReminders.started(_scope, selected, now, initialMinutes == 5 ? 'challenge_$_scope' : _scope);
                },
              ),
            ),
          ),
        ),
      );
    } finally {
      _openingFocus = false;
    }
    final elapsed = duration;
    if (!mounted || elapsed == null) return;
    final day=transferredDay??today;
    final options=_rows(DateTime.parse(day)).where((r)=>!r.free).toList();
    final selected=transferredRef==null?null:options.where((r)=>r.ref==transferredRef).firstOrNull;
    final subject=transferredSubject??live?.reportSubject??task?['title']?.toString();
    // Legacy timers without identity may match a single occurrence only.
    final candidate=selected??(transferredRef==null&&subject!=null?matchLive(options,subject):null);
    final linked=candidate!=null&&subjectKey(candidate.reportSubject)==subjectKey(subject??'')?candidate:null;
    if (widget.studentId != null) {
      await _openCentralReport(timerId:transferId,minutes:elapsed,subject:subject,ref:linked?.ref??'',day:day);
      return;
    }
    setState(() {
      minutes = elapsed;
      _reportDay=day;
      _timerId=transferId;
      _reportRef=linked?.ref??'';
      linkedTaskIndex=linked?.task==null?null:tasks.indexOf(linked!.task!);
      completeLinkedTask=false;
      if(subject!=null)subjectController.text=subject;
      reportFormVersion++;
      tab = 3;
    });
    if (reportScroll.hasClients) reportScroll.jumpTo(0);
  }

  int? _privateMood;

  Future<void> openMood() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => Theme(
        data: offlineTheme,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: WellbeingScreen(scope: _scope),
        ),
      ),
    ));
    await _loadPrivateMood();
  }

  Future<void> _loadPrivateMood() async {
    try {
      final mood = await WellbeingScreen.savedMood(_scope);
      if (mounted) setState(() => _privateMood = mood);
    } catch (_) {
      // Learning remains available when the optional mood cannot be read.
    }
  }

  Future<void> _openOfflineAdvisor() async {
    final actual=PlanTotals(_rows(DateTime.now()));
    final waiting=_activities.where((a)=>a['sync_state']=='pending').length;
    await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (route) => Directionality(
            textDirection: TextDirection.rtl,
            child: AdvisorScreen(
              studentId: widget.studentId,
              simulation: widget.simulation,
              demoScope: widget.simulation ? widget.accountScope : null,
              navigation: StudentNavigation(selected: 4, destinations: _destinations, onSelect: (index) {
                if (index == 4) return;
                Navigator.of(route).pop();
                _selectSection(index);
              }),
              reportSummary:'گزارش امروز · ${fa(actual.studied)} دقیقه${waiting>0?' · ${fa(waiting)} در صف':''}',
              onReport:(){
                Navigator.of(route).pop();
                _selectSection(3);
              },
              onPlanDetails:widget.studentId==null?null:()async{
                await Navigator.of(route).push(MaterialPageRoute<void>(
                  builder:(_)=>const Directionality(textDirection:TextDirection.rtl,child:StudyPlanScreen(active:true))));
              },
              onPlan: () {
                Navigator.of(route).pop();
                openTodayPlan();
              },
            ),
          ),
        ),
      );
    if (mounted && widget.studentId != null) await _refreshDashboard();
  }

  Future<void> _readReview() async {
    try{
      final raw=await _secureStorage.read(key:'apex_review_v1_$_scope');
      final ids=raw==null?const []:(jsonDecode(raw)['missed'] as List? ?? const []);
      if(mounted)setState(()=>_review={for(final card in reviewCards)
        if(!card.sample&&ids.contains(card.id))subjectKey(card.subject)});
    }catch(_){ /* Optional local evidence. */ }
  }

  void _openOfflinePractice({bool openMap = false}) => Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => Theme(
            data: offlineTheme,
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: LearningLab(
                openMap: openMap,
                scope: _scope,
                studentId: widget.studentId,
                initialGrade: studentGrade,
                initialTrack: studentTrack,
              ),
            ),
          ),
        ),
      ).then((_){if(mounted)unawaited(_readReview());});

  bool get _offlineLowEnergy => _privateMood != null && _privateMood! < 2;

  PlanChoice? _choice(List<LiveRow> rows,DateTime now){
    if(!rows.any((r)=>!r.free&&!r.complete&&!r.checked))return null;
    final lastMood=reports.where((r)=>r['date']==dayKey(now)).firstOrNull?['mood'];
    return chooseStudy(rows,now,review:_review,
      gentle:_offlineLowEnergy||(_privateMood==null&&lastMood is int&&lastMood<=2),
      upcoming:_nearbyRows(now),recent:_nearbyRows(now,direction:-1));
  }

  Iterable<LiveRow> _nearbyRows(DateTime now,{int direction=1})sync*{
    // Do not infer missed lessons from a recurring template whose original
    // publication date is unknown.
    for(int i=1;i<=7;i++){
      final d=shiftDay(now,direction*i);
      if(direction<0){
        yield* _rows(d).where((r)=>!r.advisor||_published?['from_week']!=null||widget.simulation);
      }else{
        yield* _rows(d);
      }
    }
  }

  Widget home() {
    final now=DateTime.now();
    final rows=_rows(now).where((r)=>!r.free).toList();
    final suggestion=_choice(rows,now);
    final activeRow=suggestion?.row;
    final nextMinutes=suggestion?.minutes??25;
    void start(int n){
      if(dayKey(now)!=today){setState(_rollDay);return;}
      openFocus(initialMinutes:n,autoStart:true,task:activeRow?.task,slot:activeRow?.slot,live:activeRow);
    }
    return ApexDashboard(
      rows:rows,nextRow:activeRow,nextMinutes:nextMinutes,reason:suggestion?.reason,
      studentName: studentName.trim().isNotEmpty ? studentName.trim()
          : _firstName.isNotEmpty ? _firstName : 'دوست من',
      recentMood: _privateMood == null ? null : _privateMood! + 1,
      dateLabel: persianDate(dayKey(now)),
      momentum: momentum,
      onAdvisor:openTodayPlan,
      onHelp:_openOfflineAdvisor,
      onGentleStart:()=>start(5),
      onQuickStart:()=>start(nextMinutes),
      onPractice: _openOfflinePractice,
      learningStart: Column(children: [
        LearningStart(
          scope: _scope,
          grade: studentGrade,
          track: studentTrack,
          fromBoard:true,
          boardReason:suggestion?.reason,
          plannedSubjects:[if(activeRow!=null)activeRow.title],
          history:const [],
          lowEnergy:_offlineLowEnergy,
          onFocus:start,
        ),
      ]),
      onPlan: openTodayPlan,
      onFocus:()=>openFocus(live:activeRow,slot:activeRow?.slot,task:activeRow?.task),
      onMood: openMood,
      onReport: () {
        if (widget.studentId != null) {
          _openCentralReport(subject:activeRow?.reportSubject,ref:activeRow?.ref);
        } else if (activeRow!=null&&subjectController.text.trim().isEmpty && editingReportIndex==null) {
          if(activeRow.task!=null){reportTask(tasks.indexOf(activeRow.task!));}
          else{_recordLive(activeRow);}
        } else {
          setState(() => tab = 3);
        }
      },
      onToggleTask: (task, value) =>reportTask(tasks.indexOf(task)),
      onStudyRow:_recordLive,
    );
  }

  Future<DateTime?> pickJalaliDate() async {
    final initial = Jalali.fromDateTime(selectedDate);
    int year = initial.year, month = initial.month, day = initial.day;
    const months = [
      'فروردین',
      'اردیبهشت',
      'خرداد',
      'تیر',
      'مرداد',
      'شهریور',
      'مهر',
      'آبان',
      'آذر',
      'دی',
      'بهمن',
      'اسفند',
    ];
    const weekdays = ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'];
    return showOfflineDialog<DateTime>(
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) {
          final first = Jalali(year, month, 1);
          final count = first.monthLength;
          final offset = (first.toDateTime().weekday + 1) % 7;
          void move(int delta) {
            final next = month + delta;
            final y = next == 0
                ? year - 1
                : next == 13
                    ? year + 1
                    : year;
            if (y < 1402 || y > 1415) return;
            refresh(() {
              year = y;
              month = next == 0
                  ? 12
                  : next == 13
                      ? 1
                      : next;
              day = day.clamp(1, Jalali(year, month, 1).monthLength).toInt();
            });
          }

          return AlertDialog(
            title: const Text('انتخاب تاریخ شمسی'),
            scrollable: true,
            content: SizedBox(
              width: 320,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        onPressed: () => move(-1),
                        icon: const Icon(Icons.chevron_right),
                        tooltip: 'ماه قبل',
                      ),
                      Flexible(
                        child: Text(
                          '${months[month - 1]} ${fa(year)}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      IconButton(
                        onPressed: () => move(1),
                        icon: const Icon(Icons.chevron_left),
                        tooltip: 'ماه بعد',
                      ),
                    ],
                  ),
                  Row(
                    children: weekdays
                        .map((w) => Expanded(child: Center(child: Text(w))))
                        .toList(),
                  ),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 7,
                    ),
                    itemCount: offset + count,
                    itemBuilder: (context, i) {
                      final d = i - offset + 1;
                      if (d < 1) return const SizedBox.shrink();
                      return Semantics(
                        selected: day == d,
                        button: true,
                        child: InkWell(
                          onTap: () => refresh(() => day = d),
                          child: Center(
                            child: CircleAvatar(
                              radius: 15,
                              backgroundColor: day == d
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.transparent,
                              foregroundColor: day == d
                                  ? Theme.of(context).colorScheme.onPrimary
                                  : Theme.of(context).colorScheme.onSurface,
                              child: Text(fa(d)),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('انصراف'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, DateTime.now()),
                child: const Text('امروز'),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.pop(ctx, Jalali(year, month, day).toDateTime()),
                child: const Text('تأیید'),
              ),
            ],
          );
        },
      ),
    );
  }

  List<String> get subjectChoices => curriculumSubjects(studentGrade,studentTrack);
  bool allSubjects = false;
  int get quickSubjectLimit => allSubjects ? subjectChoices.length : 5;

  Widget subjectSuggestions(TextEditingController controller) => Wrap(
        spacing: 8,
        children: [
          for (final name in subjectChoices
              .take(quickSubjectLimit))
            ActionChip(
              backgroundColor: Lesson.of(name).paper(context),
              side:BorderSide.none,
              label: Text(name,style:TextStyle(color:Lesson.of(name).ink(context))),
              onPressed: () => setState(() => controller.text = name),
            ),
          if (subjectChoices.length > 5)
            TextButton(
              onPressed: () => setState(() => allSubjects = !allSubjects),
              child: Text(allSubjects ? 'درس‌های کمتر' : 'همهٔ درس‌ها'),
            ),
        ],
      );

  Set<PlanMap> _completedPersonal(Iterable<PlanMap> items){
    final grouped=<String,List<PlanMap>>{};
    final results=<String,List<PlanMap>>{};
    for(final t in items){(grouped[t['date'].toString()]??=[]).add(t);}
    for(final r in [...reports,..._activities]){
      final date=r['live']?['day']??r['date'];
      if(grouped.containsKey(date))(results[date]??=[]).add(r);
    }
    return {for(final e in grouped.entries)if(DateTime.tryParse(e.key)!=null)
      for(final row in dailyPlan(DateTime.parse(e.key),e.value,null,results[e.key]??[]))
        if(row.task!=null && row.complete)row.task!};
  }

  Widget weekCalendar() {
    final now = DateTime.now();
    const weekdays = [
      'شنبه',
      'یکشنبه',
      'دوشنبه',
      'سه‌شنبه',
      'چهارشنبه',
      'پنجشنبه',
      'جمعه',
    ];
    final colors = offlineTheme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: constraints.maxWidth < 294 ? 294 : constraints.maxWidth,
          child: Row(
            children: [
              for (final (index, name) in weekdays.indexed)
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final day = DateTime(
                        now.year,
                        now.month,
                        now.day - (now.weekday + 1) % 7 + index,
                      );
                      final key = day.toIso8601String().substring(0, 10);
                      final selected = filterDay == key;
                      final entries = _rows(day).map((r)=>r.task).whereType<PlanMap>().where(
                        (task) => task['date'] == key,
                      );
                      final done =
                          _completedPersonal(entries).length;
                      return Semantics(
                        button: true,
                        selected: selected,
                        onTap: () => setState(() => filterDay = key),
                        label:
                            '$name ${persianDate(key)}، ${fa(done)} از ${fa(entries.length)} تکلیف انجام شد',
                        child: Material(
                          animationDuration: motionDuration(context, 220),
                          color: selected ? colors.primary : colors.surface,
                          borderRadius: BorderRadius.circular(16),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => setState(() => filterDay = key),
                            child: ExcludeSemantics(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                  horizontal: 2,
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      [
                                        'ش',
                                        'ی',
                                        'د',
                                        'س',
                                        'چ',
                                        'پ',
                                        'ج',
                                      ][index],
                                      style: TextStyle(
                                          color: selected
                                              ? colors.onPrimary
                                              : colors.onSurfaceVariant),
                                    ),
                                    FittedBox(
                                      child: Text(
                                        fa(Jalali.fromDateTime(day).day),
                                        style: TextStyle(
                                          color: selected
                                              ? colors.onPrimary
                                              : colors.onSurface,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 17,
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      entries.isEmpty
                                          ? Icons.remove
                                          : done == entries.length
                                              ? Icons.check_circle
                                              : Icons.circle,
                                      size: 13,
                                      color: selected
                                          ? colors.onPrimary
                                          : colors.primary,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _counter(String label,int n,int revision,ValueChanged<int> update) => TextFormField(
    key:ValueKey('$label-$revision'),initialValue:fa(n),keyboardType:TextInputType.number,
    inputFormatters:[persianNumber,FilteringTextInputFormatter.allow(RegExp('[۰-۹]')),LengthLimitingTextInputFormatter(4)],
    decoration:InputDecoration(labelText:label,errorText:n>1000?'تا ۱۰۰۰':null,contentPadding:const EdgeInsets.symmetric(horizontal:8,vertical:14)),
    onChanged:(v)=>setState(()=>update(int.tryParse(latinDigits(v))??0)));

  Widget planComposer() => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                editingTaskIndex == null ? 'یک تکلیف تازه' : 'ویرایش تکلیف',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              subjectSuggestions(taskController),
              TextField(
                controller: taskController,
                maxLength: 100,
                decoration: const InputDecoration(
                  labelText: 'درس یا تکلیف',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 8),
              LessonTime(
                start: _startMinute,
                minutes: invalidTaskDuration ? -1 : plannedMinutes,
                onChanged: (start, duration) => setState(() {
                  _startMinute = start;
                  if (duration >= 0) {
                    plannedMinutes = duration;
                    invalidTaskDuration = false;
                    planFormVersion++;
                  }
                }),
              ),
              MinuteChoices(
                selected: plannedMinutes,
                onSelect: (value) => setState(() {
                  plannedMinutes = value;
                  invalidTaskDuration = false;
                  planFormVersion++;
                }),
              ),
              Row(children:[
                Expanded(child:_counter('هدف تست',_goalTests,planFormVersion,(v)=>_goalTests=v)),
                const SizedBox(width:8),
                Expanded(child:_counter('هدف تشریحی',_goalWritten,planFormVersion,(v)=>_goalWritten=v)),
              ]),
              ExpansionTile(
                title: Text(
                  'زمان دقیق، مبحث و اولویت · ${fa(plannedMinutes)} دقیقه',
                ),
                children: [
                  TextField(
                    controller: topicController,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'مبحث یا نوع فعالیت',
                    ),
                  ),
                  TextFormField(
                    key: ValueKey(planFormVersion),
                    initialValue: fa(plannedMinutes),
                    keyboardType: TextInputType.number,
                    inputFormatters:[persianNumber],
                    decoration: InputDecoration(
                      labelText: 'زمان دقیق (دقیقه)',
                      errorText:
                          invalidTaskDuration ? 'عدد ۰ تا ۶۰۰ وارد کن.' : null,
                    ),
                    onChanged: (value) {
                      final n = int.tryParse(latinDigits(value));
                      setState(() {
                        invalidTaskDuration = n == null || n < 0 || n > 600;
                        if (n != null && !invalidTaskDuration)
                          plannedMinutes = n;
                      });
                    },
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (i, label) in ['زیاد', 'متوسط', 'کم'].indexed)
                        ChoiceChip(
                          label: Text('اولویت $label'),
                          selected: priority == i + 1,
                          onSelected: (_) => setState(() => priority = i + 1),
                        ),
                    ],
                  ),
                ],
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await pickJalaliDate();
                  if (picked != null && mounted)
                    setState(() => selectedDate = picked);
                },
                icon: const Icon(Icons.event),
                label: Text('تاریخ برنامه · ${persianDate(selectedDay)}'),
              ),
              FilledButton(
                onPressed: invalidTaskDuration||(_startMinute!=null && plannedMinutes<1)||_goalTests>1000||_goalWritten>1000 ? null : addTask,
                child: Text(
                  editingTaskIndex == null
                      ? 'افزودن به برنامه'
                      : 'ذخیره تغییرات',
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  composingTask = false;
                  if(_fromLive){ _planPart=3; _fromLive=false; }
                  editingTaskIndex = null;
                  taskController.clear();
                  topicController.clear();
                  planFormVersion++;
                }),
                child: const Text('انصراف'),
              ),
            ],
          ),
        ),
      );

  Future<void> _openCentralReport({String? timerId,int? minutes, String? subject,String? ref,String? day}) async {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Directionality(
        textDirection: TextDirection.rtl, child: DailyReportScreen(timerId:timerId,subjects:subjectChoices,timerMinutes: minutes, timerSubject: subject,
          liveRows:[for(final d in {today,if(day!=null)day})..._rows(DateTime.parse(d)).where((r)=>!r.free)],initialRef:ref,initialDay:day,
          onActivitiesChanged:(items){
            if(!mounted)return;
            setState((){
              _activities=items;
            });
            unawaited(_syncPlanAlarms());
          }))));
      if(mounted){
        await _refreshDashboard();
        if(!mounted)return;
        var linked=false;
        for(final row in _rows(day==null?DateTime.now():DateTime.parse(day))){
          if(row.active && row.task!=null && row.task!['id']==null){
            row.task!['id']=row.ref.substring(2);
            linked=true;
          }
        }
        if(linked)await save();
      }
  }

  int _planPart = 3;

  void _viewAdvisorPlan() async {
    if (widget.studentId != null) {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const StudyPlanScreen()));
      if (mounted) await _refreshDashboard();
      return;
    }
    setState(() { tab = 1; _planPart = 0; });
  }

  Map<String,int> _weekRows={};
  String get _weekKey=>dayKey(weekStart(_anchor));
  Map<String,int> _storedWeeks(Map data){
    final raw=data['weekRows'];
    if(raw is! Map)return {};
    return {for(final e in raw.entries)if(e.key is String && e.value is int && e.value>=4 && e.value<=100)e.key as String:e.value as int};
  }

  Future<bool> _writeCell(WeekChange change)async{
    final before=tasks;
    try{
      if(change.days.isNotEmpty && !_curriculum.allows(change.values['title'].toString()) &&
        change.days.any((i)=>dayKey(shiftDay(weekStart(_anchor),i)).compareTo(today)>=0)){
        throw StateError('این درس با پایه یا رشتهٔ فعلی هماهنگ نیست. درس را بررسی کن.');
      }
      final revised=applyWeekChange(tasks,WeekMatrix(_sheet(),minimum:_weekRows[_weekKey]??4),
        change,DateTime.now().microsecondsSinceEpoch);
      final draft=linkedTaskIndex==null?null:tasks[linkedTaskIndex!];
      setState((){
        tasks=revised;
        if(draft!=null){
          final pos=tasks.indexWhere((t)=>identical(t,draft)||(draft['id']!=null&&draft['id']==t['id']));
          linkedTaskIndex=pos<0?null:pos;
          if(pos<0){_reportRef=null;completeLinkedTask=false;}
          reportFormVersion++;
        }
        editingTaskIndex=null;composingTask=false;
      });
      if(await save())return true;
      if(mounted)setState(()=>tasks=before);
    }on StateError catch(e){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.message)));
    }
    return false;
  }

  Future<void> _lessonFeedback(LiveRow row) async {
    final id=widget.studentId;
    final sample=widget.simulation && row.advisor;
    final empty=id==null?'بازخورد اختصاصی با ورود دانش‌آموزی فعال می‌شود.':
      row.pending?'پس از ارسال گزارش، بازخورد این نوبت اینجا نمایش داده می‌شود.':
      'هنوز بازخوردی برای این نوبت ثبت نشده است.';
    await showAdvisorFeedback(context,
      sample?Future.value([<String,dynamic>{'subject':row.subject,'message':'نمونه · مرور کوتاه معادله را فردا هم تکرار کن.'}]):
      id==null || row.eventIds.isEmpty ? Future.value(<PlanMap>[]):
      MobileAuthService().fetchReportFeedback(id,day:row.day,ref:row.ref).then(
        (list)=>list.where((item)=>row.eventIds.contains(item['event_id'])).toList()),
      title:'بازخورد مشاور · ${row.title} · ${persianDate(row.day)}',empty:empty);
  }

  Widget _livePlan()=>LivePlanSheet(days:_sheet(),minimum:_weekRows[_weekKey]??4,change:_writeCell,
        onAdd:(n)async{
          final key=_weekKey;
          final old=_weekRows[key];
          setState(()=>_weekRows[key]=n);
          if(!await save() && mounted)setState(()=>_weekRows[key]=old??4);
        },anchor:_anchor,weekly:_weekly,
        onChange:(d,w)=>setState((){_anchor=d;_weekly=w;}),onNew:()=>_editLive(),
        onEdit:_editLive,onAdvisor:_viewAdvisorPlan,onFeedback:_lessonFeedback,onReport:_recordLive,
        onFocus:(r)=>openFocus(initialMinutes:r.minutes>r.studied?(r.minutes-r.studied).clamp(1,720):25,
          autoStart:true,slot:r.slot,task:r.task,live:r));

  Widget _planPage() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 6, children: [
        for (final (index, label) in [(3,'برنامهٔ زنده'),(1,'برنامهٔ شخصی'),(0,'برنامهٔ مشاور'),(2,'مقایسه با عملکرد')])
          ChoiceChip(label: Text(label), selected: _planPart == index,
            onSelected: (_) => setState(() => _planPart = index)),
      ]),
      if(_planPart==3)_livePlan(),
      if (_planPart == 1) if(composingTask&&_fromLive) planComposer() else plan(),
      if (_planPart == 0 && widget.simulation) ...[
        ListTile(title: const Text('مرور ریاضی و تمرین معادله'), subtitle: Text('${persianDate(_samplePlanDay)} · ۲۰ دقیقه')),
        if (!_demoReceipt) TextButton(onPressed: () async {
          setState(() => _demoReceipt = true); await save();
        }, child: const Text('دریافت کردم')) else const Text('دریافت برنامه تأیید شد'),
        CheckboxListTile(value: _demoTaskDone, title: const Text('حل دو تمرین معادله'), onChanged: (v) async {
          setState(() => _demoTaskDone = v ?? false); await save();
        }),
      ] else if (_planPart == 0 && widget.studentId == null)
        const ListTile(title: Text('دریافت برنامه با ورود دانش‌آموزی و تخصیص مشاور فعال می‌شود.'))
      else if (_planPart == 0)
        TextButton(onPressed: _viewAdvisorPlan, child: const Text('مشاهدهٔ برنامهٔ دریافتی')),
      if (_planPart == 2) ...[
        _todaySummary(),
        if(widget.simulation)for(final r in _rows(DateTime.now()).where((r)=>r.advisor))
          ListTile(title:Text('برنامهٔ مشاور · ${r.title}'),subtitle:Text(fa('برنامه ${r.minutes} دقیقه · عملکرد ${r.studied} دقیقه'))),
        if (widget.studentId != null) TextButton(onPressed: _viewAdvisorPlan, child: const Text('مقایسه در تقویم مشترک')),
        TextButton(onPressed: () => _selectSection(3), child: const Text('ثبت عملکرد امروز')),
        if(widget.studentId!=null)TextButton(onPressed:()=>setState(()=>tab=3),child:const Text('گزارش خصوصی روی گوشی')),
      ],
    ]);
  }

  Future<void> _openReminder() async {
    final now = DateTime.now();
    final dates = <DateTime>[];
    final current=_rows(now);
    final unfinished=current.where((r)=>!r.free&&!r.complete).length;
    final reported=current.any((r)=>r.active);
    if (widget.studentId case final id?) {
      final auth = MobileAuthService();
      try {
        final data = await auth.cachedCounselor(id);
        for (final raw in data?['meetings'] as List? ?? []) {
          final date = DateTime.tryParse(raw.toString());
          if (date != null) dates.add(date.toLocal());
        }
      } catch (_) {
        // Suggestions can still use this student's offline workspace.
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => StudyReminderScreen(scope: _scope,
        suggestion: suggestReminder(now, meetings: dates, unfinished: unfinished, reported: reported))));
  }

  Future<void> _openFamily() async {
    final id = widget.studentId;
    String? familyAdvice;
    var sharedReports = <StudyEntry>[];
    if (id != null) {
      final auth = MobileAuthService();
      try {
        final counselor = await auth.cachedCounselor(id);
        familyAdvice = counselor?['plan']?['family_advice'] as String?;
        sharedReports = studyEntriesFromActivities(await auth.activityStore().read(id));
      } catch (_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('خواندن گزارش‌های حساب ممکن نشد. خلاصهٔ شخصی در دسترس است.')));
      }
      if (!mounted) return;
    }
    final first = shiftDay(DateTime.now(),-6);
    final recent = [...studyEntries, if(_activities.isEmpty)...sharedReports].where((r) => !r.day.isBefore(first) && !r.day.isAfter(DateTime.now()));
    final weekTasks=[for(int i=0;i<7;i++)..._rows(shiftDay(DateTime.now(),-i)).where((r)=>!r.free)];
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => FamilySummaryScreen(
      minutes: recent.fold(0, (n,r) => n + r.minutes), tests: recent.fold(0,(n,r) => n + r.tests),
      completed: weekTasks.where((r)=>r.complete).length, planned: weekTasks.length,
      planLabel: 'تکلیف‌های شخصی و مشاور در هفت روز', demo: widget.simulation,
      advice: widget.simulation ? 'پیشنهاد نمونهٔ مشاور: پایان هفته دربارهٔ زمان مناسب مرور گفت‌وگو کنید.' : familyAdvice,
    )));
  }

  Widget plan() {
    final curriculum=_curriculum;
    final dayTasks = tasks
        .asMap()
        .entries
        .where((entry) => curriculum.personal(entry.value) && (filterDay == null || entry.value['date'] == filterDay))
        .toList();
    final finished=_completedPersonal(dayTasks.map((entry)=>entry.value));
    final completed=finished.length;
    final visible = dayTasks
        .where((entry) =>
            completedTaskFilter == null ||
            finished.contains(entry.value) == completedTaskFilter)
        .toList();
    final remaining = dayTasks
        .where((entry) => !finished.contains(entry.value))
        .fold<int>(
            0,
            (total, entry) =>
                total +
                ((entry.value['plannedMinutes'] as num?)?.toInt() ?? 0));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WorldScene(
            world: World.calendar,
            interactiveLight: false,
            title: 'برنامه شخصی روزانه',
            detail: filterDay == null ? 'همهٔ روزها' : persianDate(filterDay!),
            event: (filterDay, tasks.length)),
        ListTile(title: Text(filterDay == null ? 'برنامه و عملکرد · تمام روزها' : 'برنامه و عملکرد · ${persianDate(filterDay!)}'),
          subtitle: Text('برنامهٔ شخصی ${fa(dayTasks.fold<int>(0, (n, e) => n + ((e.value['plannedMinutes'] as num?)?.toInt() ?? 0)))} دقیقه'
            ' · مطالعهٔ ثبت‌شده ${fa(studyEntries.where((r) => filterDay == null || dayKey(r.day)==filterDay).fold<int>(0,(n,r)=>n+r.minutes))} دقیقه')),
        if (widget.studentId != null)
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const Directionality(textDirection: TextDirection.rtl, child: StudyPlanScreen()),
            )),
            icon: const Icon(Icons.calendar_month_outlined),
            label: const Text('تقویم مشترک من و مشاور'),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: weekCalendar(),
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('همه'),
              selected: filterDay == null,
              onSelected: (_) => setState(() => filterDay = null),
            ),
            ChoiceChip(
              label: const Text('نمای امروز'),
              selected: filterDay == today,
              onSelected: (_) => setState((){
                if(editingTaskIndex==null)selectedDate=DateTime.now();
                filterDay=today; completedTaskFilter=null;
              }),
            ),
            ActionChip(
              avatar: const Icon(Icons.calendar_month_outlined),
              label: const Text('تاریخ دیگر'),
              onPressed: () async {
                final picked = await pickJalaliDate();
                if (picked != null && mounted)
                  setState(
                    () => filterDay = picked.toIso8601String().substring(0, 10),
                  );
              },
            ),
          ],
        ),
        if (composingTask)
          planComposer()
        else
          FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('تکلیف تازه'),
            onPressed: () => setState(() {
              selectedDate =
                  DateTime.tryParse(filterDay ?? '') ?? DateTime.now();
              _startMinute = null;
              plannedMinutes = 25;
              _goalTests=0; _goalWritten=0; _fromLive=false;
              invalidTaskDuration = false;
              taskController.clear();
              topicController.clear();
              priority = 2;
              composingTask = true;
            }),
          ),
        ApexSection(
          'تکلیف‌ها',
          detail: filterDay == null ? null : persianDate(filterDay!),
        ),
        if (dayTasks.isNotEmpty) ...[
          Card(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                      '${fa(completed)} از ${fa(dayTasks.length)} تکلیف انجام شد'),
                  const SizedBox(height: 7),
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: completed / dayTasks.length),
                    duration: motionDuration(context, 230),
                    builder: (_, value, __) => LinearProgressIndicator(
                      value: value,
                      borderRadius: BorderRadius.circular(8),
                      semanticsLabel: 'پیشرفت تکلیف‌ها',
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(remaining == 0
                      ? 'زمانی برای تکلیف‌های باقی‌مانده ثبت نشده است.'
                      : '${fa(remaining)} دقیقه در برنامهٔ باقی‌مانده'),
                ],
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final (value, label) in const <(bool?, String)>[
                (null, 'همهٔ تکلیف‌ها'),
                (false, 'در انتظار انجام'),
                (true, 'انجام‌شده'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: completedTaskFilter == value,
                  onSelected: (_) =>
                      setState(() => completedTaskFilter = value),
                ),
            ],
          ),
        ],
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(dayTasks.isEmpty
                ? 'برای این بازه تکلیفی ثبت نشده است.'
                : 'در این دسته تکلیفی نیست.'),
          ),
        ...visible.map(
          (entry) => Card(
            color: Lesson.of(entry.value['title'].toString()).paper(context),
            child: Column(
              children: [
                CheckboxListTile(
                  title: Text(entry.value['title'] as String),
                  secondary: SubjectMark(entry.value['title'].toString()),
                  subtitle: Text([
                    persianDate(entry.value['date'].toString()),
                    if (entry.value['startMinute'] case final int minute)
                      fa(TimeOfDay(hour: minute ~/ 60, minute: minute % 60).format(context)),
                    if (entry.value['topic']?.toString().isNotEmpty == true) entry.value['topic'],
                    '${fa(entry.value['plannedMinutes'] ?? 'نامشخص')} دقیقه',
                    if(entry.value['done']==true && !finished.contains(entry.value))'عملکرد ناقص',
                    if(finished.contains(entry.value))'هدف کامل شد',
                  ].join(' · ')),
                  value: finished.contains(entry.value),
                  onChanged:finished.contains(entry.value)?null:(_)=>reportTask(entry.key),
                ),
                Wrap(
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton.icon(
                      icon: const Icon(Icons.edit_note),
                      label: const Text('ثبت مطالعه'),
                      onPressed: () => reportTask(entry.key),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('ویرایش'),
                      onPressed: () {
                        setState(() {
                          composingTask = true;
                          editingTaskIndex = entry.key;
                          _startMinute = clockMinute(entry.value['startMinute']);
                          _goalTests=entry.value['plannedTests']??0;
                          _goalWritten=entry.value['plannedWritten']??0;
                          _fromLive=false;
                          invalidTaskDuration = false;
                          taskController.text = entry.value['title'].toString();
                          topicController.text =
                              (entry.value['topic'] ?? '').toString();
                          selectedDate = DateTime.tryParse(
                                entry.value['date'].toString(),
                              ) ??
                              DateTime.now();
                          plannedMinutes =
                              (entry.value['plannedMinutes'] as num?)
                                      ?.toInt() ??
                                  60;
                          priority =
                              (entry.value['priority'] as num?)?.toInt() ?? 2;
                          planFormVersion++;
                        });
                        planScroll.jumpTo(0);
                      },
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('حذف'),
                      onPressed: () async {
                        final confirmed = await showOfflineDialog<bool>(
                          builder: (ctx) => AlertDialog(
                            title: const Text('حذف تکلیف؟'),
                            content: const Text(
                              'گزارش‌های مطالعه حذف نمی‌شوند.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('انصراف'),
                              ),
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('حذف'),
                              ),
                            ],
                          ),
                        );
                        if (confirmed != true || !mounted) return;
                        setState(() {
                          tasks.removeAt(entry.key);
                          editingTaskIndex = null;
                          composingTask = false;
                          linkedTaskIndex = null;
                          completeLinkedTask = false;
                          reportFormVersion++;
                        });
                        await save();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _todaySummary(){
    final rows=_rows(DateTime.now());
    final totals=PlanTotals(rows);
    return ExpansionTile(
      title:Text('عملکرد امروز · ${persianDate(today)}'),
      subtitle:Text(fa('${totals.breakdown} · ${totals.solved} تست · ${totals.answered} تشریحی')),
      children:[for(final row in rows)ListTile(
        title:Text(row.title),subtitle:Text(fa('${row.source} · ${row.status} · ${row.studied} از ${row.minutes} دقیقه')),
        onTap:row.free?null:()=>_recordLive(row),
      )]);
  }

  Widget _reportLink(){
    final day=editingReportIndex==null?_reportDay??today:reports[editingReportIndex!]['date'] as String;
    final options=_rows(DateTime.parse(day)).where((r)=>!r.free).toList();
    final selected=options.where((r)=>_reportRef!=null?r.ref==_reportRef:
        linkedTaskIndex!=null&&identical(r.task,tasks[linkedTaskIndex!])).firstOrNull;
    return Column(children:[
        ReportTaskPicker(rows:options,selected:selected,onChanged:(row)=>setState((){
            _reportRef=row?.ref??'';_reportDay=day;
            linkedTaskIndex=row?.task==null?null:tasks.indexOf(row!.task!);
            completeLinkedTask=false;
            subjectController.text=row?.reportSubject??'';
            if(_timerId==null && row!=null && editingReportIndex==null){
              minutes=(row.minutes-row.studied).clamp(0,600);
              reportFormVersion++;
            }
          })),
        if(selected!=null && selected.minutes+selected.tests+selected.written>0)
          Text('با ثبت عملکرد، وضعیت تکلیف خودکار به‌روز می‌شود.',style:Theme.of(context).textTheme.bodySmall),
        if(selected!=null && selected.task!=null && selected.minutes+selected.tests+selected.written==0)CheckboxListTile(
          title:const Text('این تکلیف را کامل انجام دادم'),value:completeLinkedTask,
          onChanged:(v)=>setState(()=>completeLinkedTask=v??false))
      ]);
  }

  Widget report() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ApexSection('ثبت گزارش روزانه'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_timerId==null?'ثبت دستی':'انتقال از زمان‌سنج · زمان را بررسی کن'),
                  if(_reportDay!=null&&_reportDay!=today)Text('تاریخ مطالعه · ${persianDate(_reportDay!)}'),
                  _reportLink(),
                  if (linkedTaskIndex == null && (_reportRef??'').isEmpty && editingReportIndex == null)
                    subjectSuggestions(subjectController),
                  const SizedBox(height: 8),
                  TextField(
                    controller: subjectController,
                    onChanged:(_)=>setState((){_reportRef=''; linkedTaskIndex=null;completeLinkedTask=false;}),
                    maxLength: 80,
                    decoration: const InputDecoration(isDense:true,labelText: 'نام درس', counterText: '', prefixIcon: Icon(Icons.auto_stories_outlined)),
                  ),
                  if(_timerId==null && (_reportRef??'').isEmpty)MinuteChoices(
                    selected: minutes,
                    onSelect: (value) => setState(() {
                      minutes = value;
                      reportFormVersion++;
                    }),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: ValueKey('minutes-$reportFormVersion'),
                          initialValue: fa(minutes),
                          keyboardType: TextInputType.number,
                    inputFormatters:[persianNumber],
                          decoration:
                              const InputDecoration(labelText: 'دقیقه مطالعه', contentPadding:EdgeInsets.symmetric(horizontal:8,vertical:14)),
                          onChanged: (value) =>
                              setState(() => minutes = int.tryParse(latinDigits(value)) ?? -1),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          key: ValueKey('tests-$reportFormVersion'),
                          initialValue: fa(tests),
                          keyboardType: TextInputType.number,
                    inputFormatters:[persianNumber],
                          decoration:
                              const InputDecoration(labelText: 'تعداد تست'),
                          onChanged: (value) =>
                              setState(() => tests = int.tryParse(latinDigits(value)) ?? -1),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Padding(padding:const EdgeInsets.symmetric(vertical:6),child:
            _counter('تعداد تشریحی',_answered,reportFormVersion,(v)=>_answered=v)),
          if (unusualStudyPace(minutes,tests)) const Text('تعداد تست نسبت به زمان زیاد است. اگر عددها درست‌اند، گزارشت را ثبت کن.'),
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('موقع مطالعه چه حسی داشتی؟',
                        style: Theme.of(context).textTheme.titleMedium),
                    Wrap(spacing: 4, runSpacing: 4, children: [
                      for (final (i, label) in [
                        'دل‌گرفته',
                        'خسته',
                        'معمولی',
                        'آرام',
                        'پرانرژی'
                      ].indexed)
                        Tooltip(
                            message: label,
                            excludeFromSemantics: true,
                            child: Semantics(
                                excludeSemantics: true,
                                button: true,
                                selected: mood == i + 1,
                                label: label,
                                onTap: () => setState(() => mood = i + 1),
                                child: InkWell(
                                    onTap: () => setState(() => mood = i + 1),
                                    borderRadius: BorderRadius.circular(14),
                                    child: DecoratedBox(
                                        decoration: BoxDecoration(
                                            color: mood == i + 1
                                                ? Theme.of(context)
                                                    .colorScheme
                                                    .secondaryContainer
                                                : Colors.transparent,
                                            borderRadius:
                                                BorderRadius.circular(14)),
                                        child: Padding(
                                            padding: const EdgeInsets.all(4),
                                            child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  AvaCompanion(
                                                      celebrating: false,
                                                      interactive: false,
                                                      mood: i + 1,
                                                      size: 40),
                                                  Text(label,
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .labelSmall)
                                                ])))))),
                    ]),
                  ])),

          ExpansionTile(
            title: const Text('جزئیات گزارش (اختیاری)'),
            initiallyExpanded: editingReportIndex != null,
            key: ValueKey('details-$reportFormVersion'),
            children: [
              Text('رضایت از عملکرد: ' + fa(satisfaction) + ' از ۱۰'),
              Slider(
                value: satisfaction.toDouble(),
                min: 0,
                max: 10,
                divisions: 10,
                onChanged: (value) =>
                    setState(() => satisfaction = value.round()),
              ),
              Text('استرس امروز: ' + fa(stress) + ' از ۵'),
              Slider(
                value: stress.toDouble(),
                min: 1,
                max: 5,
                divisions: 4,
                onChanged: (value) => setState(() => stress = value.round()),
              ),
              TextField(
                controller: noteController,
                maxLines: 3,
                maxLength: 400,
                decoration: const InputDecoration(
                  labelText: 'کارهای انجام‌نشده و علت آن / توضیحات',
                ),
              ),
            ],
          ),
          FilledButton.icon(
            icon: const Icon(Icons.check_rounded),
            onPressed: addReport,
            label: Text(
              editingReportIndex == null
                  ? 'ذخیره گزارش روی گوشی'
                  : 'ذخیره اصلاحات گزارش',
            ),
          ),
          if (editingReportIndex != null)
            TextButton(
              onPressed: () => setState(resetReport),
              child: const Text('انصراف از ویرایش گزارش'),
            ),
          const SizedBox(height: 16),
          heading('گزارش‌های ثبت‌شده'),
          ...reports.asMap().entries.take(30).map((entry) {
            final r = entry.value;
            return Card(
              child: ListTile(
                title: Text(
                  (r['timer_id']==null?'':'زمان‌سنج · ')+r['subject'].toString() +
                      ' • ' +
                      fa(r['minutes']) +
                      ' دقیقه • ' +
                      fa(r['tests']) +
                      ' تست',
                ),
                subtitle: Text(
                  persianDate(r['date'].toString()) +
                      ' | رضایت ' +
                      fa(r['satisfaction']) +
                      '/۱۰ | خلق ' +
                      fa(r['mood']) +
                      '/۵ | استرس ' +
                      fa(r['stress']) +
                      '/۵',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'حذف گزارش',
                      onPressed: () async {
                        final ok = await showOfflineDialog<bool>(
                          builder: (ctx) => AlertDialog(
                            title: const Text('حذف گزارش؟'),
                            content: const Text(
                              'این گزارش حذف می‌شود؛ وضعیت تکلیف تغییر نمی‌کند.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('انصراف'),
                              ),
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('حذف'),
                              ),
                            ],
                          ),
                        );
                        if (ok != true || !mounted) return;
                        setState(() {
                          reports.removeAt(entry.key);
                          final ref=r['live']?['ref'];
                          if(ref!=null)for(final t in tasks){
                            if('p-${t['id']}'==ref)t['done']=false;
                          }
                          resetReport();
                        });
                        await save();
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.edit_outlined),
                      tooltip: 'ویرایش گزارش',
                      onPressed: () {
                        setState(() {
                          _timerId=r['timer_id'];
                          linkedTaskIndex=null;
                          editingReportIndex = entry.key;
                          subjectController.text = r['subject'].toString();
                          noteController.text = (r['note'] ?? '').toString();
                          minutes = (r['minutes'] as num).toInt();
                          tests = (r['tests'] as num?)?.toInt() ?? 0;
                          _answered=r['live']?['answered']??r['answered']??0;
                          _reportRef=r['live']?['ref'];
                          satisfaction = (r['satisfaction'] as num).toInt();
                          mood = (r['mood'] as num).toInt();
                          stress = (r['stress'] as num).toInt();
                          linkedTaskIndex = null;
                          completeLinkedTask = false;
                          reportFormVersion++;
                        });
                        reportScroll.jumpTo(0);
                      },
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      );
  Widget _insightCard(DateTime now){
    final history=PlanInsights(now,(date)=>_rows(date).where((r)=>
      !r.advisor || r.active || widget.simulation || _published?['from_week']!=null || r.day==dayKey(now)).toList());
    final change=history.minutes-history.previous;
    final next=_choice(_rows(now),now);
    final totals=history.totals;
    final goal=history.goal;
    final todayMood=_privateMood;
    final lines=[
      '${fa(history.days)} روز فعال از ۷ روز · ${fa(history.minutes)} دقیقه مطالعه',
      if(history.previous>0)
        change==0?'هم‌اندازهٔ هفت روز قبل':'${fa(change.abs())} دقیقه ${change>0?'بیشتر':'کمتر'} از هفت روز قبل'
      else 'برای مقایسه، از هفت روز قبل زمان ثبت‌شده نداریم.',
      if(goal.total>0)'در چارچوب برنامه · ${fa(goal.credited)} از ${fa(goal.total)} دقیقه',
      if(totals.solved+totals.answered>0)'عملکرد · ${fa(totals.solved)} تست، ${fa(totals.answered)} تشریحی',
      if(history.strong case (final name,final score))'نقطهٔ قوت در اجرای برنامه · $name، ${fa(score)}٪ زمان هدف',
      if(history.behind case (final name,final score))'نیاز به پیگیری · $name، ${fa(score)}٪ زمان هدف ثبت شده',
      if(_review.isNotEmpty)'مرور اشتباهات تمرین · ${_review.take(3).join('، ')}',
      if(todayMood!=null)'حال امروزت · ${fa(todayMood+1)} از ۵${todayMood<2?'، با یک نوبت کوتاه شروع کن.':''}',
      if(next!=null)next.reason else if(history.behind!=null)'در برنامهٔ بعدی برای ${history.behind!.$1} یک مرور کوتاه بگذار.',
    ];
    return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(
      crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text('هفت روز تا امروز',style:Theme.of(context).textTheme.titleMedium),
        for(final line in lines)Padding(padding:const EdgeInsets.only(top:5),child:Text(line)),
        const SizedBox(height:8),
        FilledButton.tonal(onPressed:next==null?openTodayPlan:()=>openFocus(initialMinutes:next.minutes,
          live:next.row,task:next.row.task,slot:next.row.slot,autoStart:true),
          child:Text(next==null?'مرور برنامهٔ امروز':'شروع ${next.row.subject} · ${fa(next.minutes)} دقیقه')),
      ])));
  }

  Widget progress() {
    final now = DateTime.now();
    final todayChoice=_choice(_rows(now),now)?.row;
    final recentDates={for(int i=0;i<7;i++)dayKey(shiftDay(now,-i))};
    final rows=[for(int i=0;i<7;i++)..._rows(shiftDay(weekStart(now),i))];
    final recentTasks=rows.where((r)=>!r.free).toList();
    final totals=PlanTotals(rows);
    final completed=totals.completedCount;
    final planned=totals.minutes;
    final bySubject=<String,int>{},testsBySubject=<String,int>{};
    for(final r in rows.where((r)=>r.active)){
      final name=canonicalSubject(r.subject);
      bySubject[name]=(bySubject[name]??0)+r.studied;
      testsBySubject[name]=(testsBySubject[name]??0)+r.solved;
    }
    final percent = recentTasks.isEmpty
        ? 0
        : (100 * completed / recentTasks.length).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _todaySummary(),
        _insightCard(now),
        MissionBoard(
          momentum: momentum,
          lowEnergy: _offlineLowEnergy,
          onStartMission: (minutes) =>
              openFocus(initialMinutes: minutes, autoStart: true,live:todayChoice,task:todayChoice?.task,slot:todayChoice?.slot),
          onFocus: ()=>openFocus(live:todayChoice,task:todayChoice?.task,slot:todayChoice?.slot),
          onReport: () => _selectSection(3),
        ),
        StudyReportCharts(entries: studyEntries, now: now),
        ListTile(title: const Text('نقشه یادگیری من'), leading: const Icon(Icons.map_outlined), onTap: () => _openOfflinePractice(openMap: true)),
        StudyAchievements(momentum: momentum),
        Card(
          child: ListTile(
            title: const Text('مطالعهٔ این هفته از شنبه تا جمعه'),
            subtitle:Text(fa(totals.breakdown)),
          ),
        ),
        Card(
          child: ListTile(
            title: const Text('پایبندی به برنامه هفتگی'),
            subtitle: Text(
              recentTasks.isEmpty
                  ? 'هنوز برنامه‌ای ثبت نشده'
                  : fa(completed) +
                      ' تکلیف از ' +
                      fa(recentTasks.length),
            ),
            trailing: ProgressRing(
              value: percent / 100,
              label: recentTasks.isEmpty ? '—' : '${fa(percent)}٪',
            ),
          ),
        ),
        Card(
          child: ListTile(
            title: const Text('زمان برنامه‌ریزی‌شده هفتگی'),
            trailing: Text(fa(planned) + ' دقیقه'),
          ),
        ),
        heading('کیفیت عملکرد و حال عمومی'),
        if (reports.where((r) => recentDates.contains(r['date'])).isEmpty)
          const Text('برای مشاهده روند، گزارش مطالعه ثبت کنید.'),
        ...['satisfaction', 'mood', 'stress'].map((key) {
          final values = reports
              .where((r) => recentDates.contains(r['date']) && r[key] is num)
              .map((r) => (r[key] as num).toDouble())
              .toList();
          final limit = key == 'satisfaction' ? 10 : 5;
          final label = key == 'satisfaction'
              ? 'رضایت از عملکرد'
              : key == 'mood'
                  ? 'خلق خودگزارش‌شده'
                  : 'استرس خودگزارش‌شده';
          final average = values.isEmpty
              ? 0.0
              : values.reduce((a, b) => a + b) / values.length;
          return Card(
            child: ListTile(
              title: Text(label),
              subtitle: values.isEmpty
                  ? const Text('داده کافی نیست')
                  : LinearProgressIndicator(
                      value: (average / limit).clamp(0.0, 1.0).toDouble(),
                    ),
              trailing: Text(
                values.isEmpty
                    ? '—'
                    : fa('${average.toStringAsFixed(1)} از $limit').replaceAll('.', '٫'),
              ),
            ),
          );
        }),
        const Text(
          'این شاخص‌ها میانگین گزارش‌های شخصی هستند و تشخیص روان‌شناختی محسوب نمی‌شوند.',
        ),
        heading('عملکرد به تفکیک درس'),
        if (bySubject.isEmpty)
          const Text('هنوز گزارشی در این هفته ثبت نشده است.'),
        ...bySubject.entries.map(
          (e) => Card(
            child: ListTile(
              leading: SubjectMark(e.key),
              title: Text(e.key),
              subtitle: Text('${fa(testsBySubject[e.key])} تست'),
              trailing: Text('${fa(e.value)} دقیقه'),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> recoverPreviousBackup() async {
    final raw = await _readWorkspace('${storageKey}_before_restore');
    if (!mounted) return;
    if (raw == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('نسخه قبلی برای بازیابی وجود ندارد.')),
      );
      return;
    }
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      await restoreBackup(
        suppliedRaw: jsonEncode({...data, 'format': 'apex360-backup-v1'}),
      );
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('خواندن نسخه قبلی ناموفق بود.')),
        );
    }
  }

  Future<String?> backupPassword(bool creating) async {
    String password = '', confirmation = '';
    return showOfflineDialog<String>(
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: Text(creating ? 'رمز نسخه پشتیبان' : 'رمز بازیابی'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'رمز (حداقل ۱۲ نویسه)',
                ),
                onChanged: (v) => refresh(() => password = v),
              ),
              if (creating)
                TextField(
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(labelText: 'تکرار رمز'),
                  onChanged: (v) => refresh(() => confirmation = v),
                ),
              if (creating)
                const Text('رمز را در محل امن نگه دارید؛ قابل بازیابی نیست.'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed:
                  password.length < 12 || (creating && password != confirmation)
                      ? null
                      : () => Navigator.pop(ctx, password),
              child: const Text('ادامه'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> encryptedBackup() async {
    final password = await backupPassword(true);
    if (password == null || !mounted) return;
    try {
      final payload = jsonEncode({
        'format': 'apex360-backup-v1',
        if(_weekRows.isNotEmpty)'weekRows':_weekRows,'tasks': tasks,
        'reports': reports,
        'studentName': studentName,
        'studentGrade': studentGrade,
        'studentTrack': studentTrack,
      });
      final bytes = await EncryptedBackup.encode(payload, password);
      if (!mounted) return;
      final result = await FilePicker.platform.saveFile(
        dialogTitle: 'ذخیره پشتیبان رمزگذاری‌شده',
        fileName: 'apex360-$today.apexbackup',
        bytes: bytes,
      );
      if (result != null && mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('پشتیبان ذخیره شد. رمز را در محل امن نگه دارید.'),
          ),
        );
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ذخیره پشتیبان ناموفق بود.')),
        );
    }
  }

  Future<void> importEncryptedBackup() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        withData: false,
        withReadStream: true,
        allowMultiple: false,
      );
      if (result == null || !mounted) return;
      final file = result.files.single;
      final stream = file.readStream;
      if (stream == null || file.size > EncryptedBackup.maxEnvelopeBytes) {
        throw const FormatException();
      }
      final bytes = await EncryptedBackup.readEnvelope(stream);
      if (!mounted) return;
      final password = await backupPassword(false);
      if (password == null || !mounted) return;
      final plain = await EncryptedBackup.decode(bytes, password);
      if (mounted) await restoreBackup(suppliedRaw: plain);
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('رمز نادرست یا فایل پشتیبان نامعتبر است.'),
          ),
        );
    }
  }

  Future<void> exportBackup() async {
    final confirmed = await showOfflineDialog<bool>(
      builder: (ctx) => AlertDialog(
        title: const Text('پشتیبان‌گیری از اطلاعات شخصی'),
        content: const Text(
          'این نسخه شامل نام، برنامه و گزارش‌های شخصی است و رمزگذاری نشده است. فقط در محل خصوصی ذخیره کنید و برای دیگران نفرستید.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('کپی پشتیبان'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final payload = jsonEncode({
      'format': 'apex360-backup-v1',
      if(_weekRows.isNotEmpty)'weekRows':_weekRows,'tasks': tasks,
      'reports': reports,
      'studentName': studentName,
      'studentGrade': studentGrade,
      'studentTrack': studentTrack,
    });
    await Clipboard.setData(ClipboardData(text: payload));
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'نسخه پشتیبان کپی شد. آن را در محلی خصوصی ذخیره کنید؛ شامل اطلاعات شخصی است.',
          ),
        ),
      );
  }

  Future<void> restoreBackup({String? suppliedRaw}) async {
    final clip = suppliedRaw == null
        ? await Clipboard.getData(Clipboard.kTextPlain)
        : null;
    if (!mounted) return;
    try {
      final raw = suppliedRaw ?? clip?.text ?? '';
      if (raw.length > EncryptedBackup.maxPayloadCharacters)
        throw const FormatException();
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['format'] != 'apex360-backup-v1') throw const FormatException();
      for (final key in ['studentName', 'studentGrade', 'studentTrack']) {
        if (data[key] != null &&
            (data[key] is! String || (data[key] as String).length > 100))
          throw const FormatException();
      }
      if (data['tasks'] is! List ||
          data['reports'] is! List ||
          (data['tasks'] as List).length > 20000 ||
          (data['reports'] as List).length > 20000)
        throw const FormatException();
      final newTasks = (data['tasks'] as List)
          .map((v) => Map<String, dynamic>.from(v as Map))
          .toList();
      final newReports = (data['reports'] as List)
          .map((v) => Map<String, dynamic>.from(v as Map))
          .toList();
      for (final t in newTasks) {
        for(final key in ['plannedTests','plannedWritten']){
          if(t[key]!=null && (t[key] is! int || t[key]<0 || t[key]>1000))throw const FormatException();
        }
        if (t['startMinute'] != null && (t['startMinute'] is! int || t['startMinute'] < 0 ||
            t['startMinute'] >= 1440 || t['id'] is! String || !RegExp(r'^[a-zA-Z0-9_-]{1,80}$').hasMatch(t['id']))) {
          throw const FormatException();
        }
        if (t['plannedMinutes'] != null &&
            (t['plannedMinutes'] is! int ||
                (t['plannedMinutes'] as int) < 0 ||
                (t['plannedMinutes'] as int) > 600))
          throw const FormatException();
        if (t['priority'] != null && ![1, 2, 3].contains(t['priority']))
          throw const FormatException();
        if (t['title'] is! String ||
            t['date'] is! String ||
            DateTime.tryParse(t['date'] as String) == null ||
            t['done'] is! bool) throw const FormatException();
      }
      for (final r in newReports) {
        final live=r['live'];
        if(live!=null && (live is! Map || live['day']!=r['date'] ||
          (live['ref']!=null && live['ref'] is! String) ||
          live['answered'] is! int || live['answered']<0 || live['answered']>1000))throw const FormatException();
        if (r['subject'] is! String ||
            r['date'] is! String ||
            DateTime.tryParse(r['date'] as String) == null)
          throw const FormatException();
        for (final key in [
          'minutes',
          'tests',
          'satisfaction',
          'mood',
          'stress',
        ]) {
          if (r[key] is! int) throw const FormatException();
        }
        if ((r['minutes'] as int) < 0 ||
            (r['minutes'] as int) > 600 ||
            (r['tests'] as int) < 0 ||
            (r['tests'] as int) > 1000 ||
            (r['satisfaction'] as int) < 0 ||
            (r['satisfaction'] as int) > 10 ||
            (r['mood'] as int) < 1 ||
            (r['mood'] as int) > 5 ||
            (r['stress'] as int) < 1 ||
            (r['stress'] as int) > 5) throw const FormatException();
      }
      final confirmed = await showOfflineDialog<bool>(
        builder: (ctx) => AlertDialog(
          title: const Text('بازیابی اطلاعات؟'),
          content: Text(
            'این نسخه شامل ${newTasks.length} تکلیف و ${newReports.length} گزارش است. اطلاعات فعلی جایگزین می‌شوند. ابتدا از اطلاعات فعلی پشتیبان بگیرید.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('انصراف'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('بازیابی'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      final previousRaw = await _readWorkspace(storageKey);
      if (previousRaw != null &&
          !await _writeWorkspace('${storageKey}_before_restore', previousRaw))
        throw const FormatException();
      final payload = jsonEncode({
        if(_storedWeeks(data).isNotEmpty)'weekRows':_storedWeeks(data),'tasks': newTasks,
        'reports': newReports,
        'studentName': data['studentName']?.toString() ?? '',
        'studentGrade': data['studentGrade']?.toString() ?? '',
        'studentTrack': data['studentTrack']?.toString() ?? '',
      });
      if (!await _writeWorkspace(storageKey, payload))
        throw const FormatException();
      if (!mounted) return;
      setState(() {
        resetReport();
        taskController.clear();
        topicController.clear();
        filterDay = null;
        _weekRows=_storedWeeks(data);
        tasks = newTasks;
        reports = newReports;
        studentName = data['studentName']?.toString() ?? '';
        final identity=learningIdentity(widget.studentId==null?'':studentGrade,widget.studentId==null?'':studentTrack,data);
        studentGrade=identity.$1;studentTrack=identity.$2;
        nameController.text = studentName;
        gradeController.text = studentGrade;
        trackController.text = studentTrack;
        editingTaskIndex = null;
        editingReportIndex = null;
        linkedTaskIndex = null;
        completeLinkedTask = false;
        reportFormVersion++;
        planFormVersion++;
      });
      await _syncPlanAlarms();
      unawaited(_shareTargets());
      if(mounted)ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('اطلاعات بازیابی شد.')));
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'بازیابی ناموفق بود؛ نسخه پشتیبان معتبر را کپی کنید.',
            ),
          ),
        );
    }
  }

  static const tracks = [
    'ریاضی',
    'تجربی',
    'انسانی',
    'معارف',
    'فنی‌وحرفه‌ای',
    'کاردانش',
    'سایر',
  ];
  bool get profileComplete => widget.studentId != null ||
      studentName.trim().isNotEmpty &&
      grades.contains(normalizedGrade(studentGrade)) &&
      (!grades.skip(9).contains(normalizedGrade(studentGrade)) ||
          tracks.contains(studentTrack));
  Widget _inactiveLessons(){
    final curriculum=_curriculum;
    final plan=publishedForWeek(_published,DateTime.now());
    final labels=<String>[
      for(final t in tasks)if(!curriculum.personal(t))'شخصی · ${t['title']} · ${persianDate(t['date'])}',
      for(final s in counselorSlots(plan))if(!curriculum.allows(s.subject))'مشاور · ${s.subject} · ${dayNames[s.weekday!-1]}',
      for(final t in (plan?['tasks'] as List? ?? []).whereType<Map>())if(!curriculum.homework(t))'مشاور · ${t['title']}'
    ];
    if(labels.isEmpty)return const SizedBox.shrink();
    return ExpansionTile(title:Text('خارج از برنامهٔ فعال · ${fa(labels.length)}'),
      subtitle:const Text('با پایه یا رشتهٔ فعلی هماهنگ نیستند. سوابق محفوظ است.'),
      children:[for(final label in labels)ListTile(title:Text(label))]);
  }

  Widget account() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AboutApex(),
          ApexPanel(world: World.sanctuary,
            title: widget.studentId == null ? 'حساب محلی' : 'حساب دانش‌آموزی',
            subtitle: 'برنامهٔ شخصی روی این گوشی ذخیره می‌شود.',
            art: const AvaCompanion(celebrating: false, interactive: false, size: 58)),
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_rounded),
              title: Text(profileComplete ? studentName : 'پروفایل دانش‌آموز'),
              subtitle: Text(
                profileComplete
                    ? [
                        normalizedGrade(studentGrade),
                        if (!isNinthGrade(studentGrade)) studentTrack,
                      ].where((value) => value.isNotEmpty).join(' · ')
                    : 'مشخصات محلی این گوشی',
              ),
            ),
          ),
          _inactiveLessons(),
          if(widget.studentId==null)Card(
            child: ExpansionTile(
              title: const Text('ویرایش پروفایل'),
              initiallyExpanded: !profileComplete,
              childrenPadding: const EdgeInsets.all(12),
              children: [
                TextField(
                  controller: nameController,
                  maxLength: 80,
                  decoration: const InputDecoration(
                    labelText: 'نام و نام خانوادگی',
                  ),
                ),
                DropdownButtonFormField<String>(
                  key: ValueKey('grade-$studentGrade'),
                  initialValue:
                      grades.contains(normalizedGrade(gradeController.text))
                          ? normalizedGrade(gradeController.text)
                          : null,
                  decoration: const InputDecoration(labelText: 'پایه تحصیلی'),
                  items: grades
                      .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                      .toList(),
                  onChanged: (v) => setState(() {
                    gradeController.text = v ?? '';
                    if (!grades.skip(9).contains(v)) trackController.clear();
                  }),
                ),
                if (grades
                    .skip(9)
                    .contains(normalizedGrade(gradeController.text)))
                  DropdownButtonFormField<String>(
                    key: ValueKey('track-$studentTrack'),
                    initialValue: tracks.contains(trackController.text)
                        ? trackController.text
                        : null,
                    decoration: const InputDecoration(labelText: 'رشته تحصیلی'),
                    items: tracks
                        .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                        .toList(),
                    onChanged: (v) =>
                        setState(() => trackController.text = v ?? ''),
                  ),
                FilledButton(
                  onPressed: () async {
                    if (nameController.text.trim().isEmpty ||
                        !grades
                            .contains(normalizedGrade(gradeController.text)) ||
                        (grades.skip(9).contains(
                                normalizedGrade(gradeController.text)) &&
                            !tracks.contains(trackController.text))) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('نام و پایه تحصیلی را وارد کنید.'),
                        ),
                      );
                      return;
                    }
                    setState(() {
                      studentName = nameController.text.trim();
                      final nextGrade = normalizedGrade(gradeController.text);
                      if (grades.skip(9).contains(nextGrade)) {
                        studentTrack = trackController.text.trim();
                      } else if (nextGrade != normalizedGrade(studentGrade)) {
                        studentTrack = '';
                      }
                      studentGrade = nextGrade;
                      _reconcileDraft();
                      tab = 0;
                    });
                    await save();
                  },
                  child: const Text('ذخیره مشخصات روی گوشی'),
                ),
              ],
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: const Text('تنظیمات ظاهر'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PreferencesScreen(
                    dark: isDark, onThemeChanged: toggleTheme, localAppearance: widget.simulation ? _demoAppearance : null),
              )),
            ),
          ),
          Card(
            child: ExpansionTile(
              leading: const Icon(Icons.shield_outlined),
              title: const Text('پشتیبان‌گیری و بازیابی'),
              childrenPadding: const EdgeInsets.all(12),
              children: [
                FilledButton.icon(
                  onPressed: encryptedBackup,
                  icon: const Icon(Icons.lock_outline),
                  label: const Text('ذخیره فایل پشتیبان رمزدار'),
                ),
                OutlinedButton.icon(
                  onPressed: importEncryptedBackup,
                  icon: const Icon(Icons.folder_open),
                  label: const Text('بازیابی فایل رمزدار'),
                ),
                const Text(
                  'رمز پشتیبان را فراموش نکنید؛ بدون آن بازیابی ممکن نیست.',
                ),
                OutlinedButton.icon(
                  onPressed: exportBackup,
                  icon: const Icon(Icons.backup_outlined),
                  label: const Text('کپی نسخه پشتیبان'),
                ),
                OutlinedButton.icon(
                  onPressed: restoreBackup,
                  icon: const Icon(Icons.restore),
                  label: const Text('بازیابی از متن کپی‌شده'),
                ),
                TextButton.icon(
                  onPressed: recoverPreviousBackup,
                  icon: const Icon(Icons.undo),
                  label: const Text('بازگردانی اطلاعات قبل از آخرین بازیابی'),
                ),
                const Text(
                  'پشتیبان متنی رمزگذاری نشده است؛ آن را فقط در محل خصوصی نگه دارید.',
                ),
              ],
            ),
          ),
          Card(
            child: ListTile(
              title: const Text('تکالیف ذخیره‌شده'),
              trailing: Text(fa(tasks.length)),
            ),
          ),
          Card(
            child: ListTile(
              title: const Text('گزارش‌های ذخیره‌شده'),
              trailing: Text(fa(reports.length)),
            ),
          ),
        ],
      );
  bool get isDark =>
      darkMode ??
      (widget.onThemeChanged != null && Theme.of(context).brightness == Brightness.dark);

  ThemeData get offlineTheme {
    final theme = AppTheme.build(isDark ? Brightness.dark : Brightness.light,
        style: widget.simulation ? _demoAppearance.value.style : null);
    return widget.simulation ? theme.copyWith(extensions: [ScopedAppearance(_demoAppearance)]) : theme;
  }

  Future<T?> showOfflineDialog<T>({required WidgetBuilder builder}) {
    final theme = offlineTheme;
    return showDialog<T>(
      context: context,
      builder: (dialogContext) => Theme(
        data: theme,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(builder: builder),
        ),
      ),
    );
  }

  static const _destinations = [
          (FieldIcon.home, 'خانه'),
          (FieldIcon.plan, 'برنامه من'),
          (FieldIcon.map, 'پیشرفت'),
          (FieldIcon.report, 'گزارش'),
          (FieldIcon.chat, 'مشاور من'),
  ];

  void _selectSection(int index) {
    // A report confirmation belongs to the previous scaffold. It must not
    // intercept the first tap on the weekly sheet's bottom toolbar.
    if(index==3 && widget.studentId==null && _reportDay==null && editingReportIndex==null){
      final now=DateTime.now();
      final choice=_choice(_rows(now),now)?.row;
      if(choice!=null && subjectController.text.isEmpty){_recordLive(choice);return;}
      _reportDay=today;
    }
    if(index==3 && widget.studentId!=null){
      final now=DateTime.now();
      final choice=_choice(_rows(now),now)?.row;
      unawaited(_openCentralReport(subject:choice?.reportSubject,ref:choice?.ref));
      return;
    }
    if(index==1){ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();unawaited(_refreshWeekFeedback());}
    setState((){
      if(index==1){
        _planPart=3;
        _weekly=true;
        if(tab!=1)_anchor=DateTime.now();
      }
      tab=index;
    });
  }

  Widget offlineNavigation() => StudentNavigation(
        key: const ValueKey('apex-offline-navigation'),
        selected: tab == 4 ? -1 : tab,
        onSelect: (index) {
          if (index == 4) {
            _openOfflineAdvisor();
          } else {
            _selectSection(index);
          }
        },
        destinations: _destinations,
      );

  @override
  Widget build(BuildContext context) {
    final dark = isDark;
    final theme = offlineTheme;
    if(ready && !loadFailed && tab==1 && _planPart==3 && _weekly){
      return Theme(data:theme,child:Directionality(textDirection:TextDirection.rtl,child:PopScope(
        canPop:false,onPopInvokedWithResult:(popped,result){if(!popped)setState(()=>_weekly=false);},
        child:Scaffold(body:SafeArea(child:_livePlan()),
          bottomNavigationBar:MediaQuery.orientationOf(context)==Orientation.landscape?null:offlineNavigation()))));
    }
    return Theme(
      data: theme,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            title: const TaranomBrand(),
            actions: [
              if (ready)
                TextButton.icon(icon: const Icon(Icons.account_circle_outlined, size: 19),
                  label: const Text('حساب'), onPressed: () => setState(() => tab = 4)),
              IconButton(
                tooltip: dark ? 'حالت روز' : 'حالت شب',
                onPressed: ready ? () => toggleTheme(!dark) : null,
                icon: Icon(
                  dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                ),
              ),
            ],
          ),
          body: loadFailed
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'خواندن اطلاعات ناموفق بود. برای حفاظت از داده‌ها ثبت جدید متوقف شده است.',
                        ),
                        OutlinedButton(
                          onPressed: () {
                            setState(() => loadFailed = false);
                            load();
                          },
                          child: const Text('تلاش مجدد'),
                        ),
                      ],
                    ),
                  ),
                )
              : !ready
                  ? const Center(child: CircularProgressIndicator())
                  : SafeArea(
                      bottom: false,
                      child: MotionBeat(
                        event: tab,
                        playOnMount: false,
                        milliseconds: 225,
                        builder: motionArrival,
                        child: WorldBackdrop(
                          world: switch (tab) {
                            1 => World.calendar,
                            2 => World.progress,
                            3 => World.journal,
                            4 => World.sanctuary,
                            _ => World.observatory,
                          },
                          child: ListView(
                            key: ValueKey(tab),
                            controller: switch (tab) {
                              1 => planScroll,
                              3 => reportScroll,
                              _ => null,
                            },
                            padding: EdgeInsets.fromLTRB(
                              (MediaQuery.sizeOf(context).width-530).clamp(32, double.infinity)/2,
                              6, (MediaQuery.sizeOf(context).width-530).clamp(32, double.infinity)/2, 32),
                            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                            children: [
                              if (tab == 0) ...[
                                home(),
                                if(_planNotice!=null)Text(_planNotice!),
                                if (widget.simulation) const Text('حساب نمونه · آفلاین'),
                                ListTile(leading: const Icon(Icons.event_note), title: const Text('برنامهٔ ارسالی مشاور'),
                                  subtitle: widget.simulation ? const Text('مرور ریاضی و تمرین معادله · ۲۰ دقیقه') : null, onTap: widget.studentId==null?_viewAdvisorPlan:openTodayPlan),
                                ValueListenableBuilder<bool>(
                                  valueListenable: PlanReminders.unavailable,
                                  builder: (context, unavailable, child) => ListTile(
                                    leading: const Icon(Icons.notifications_active_outlined),
                                    title: const Text('یادآور مطالعه'),
                                    subtitle: unavailable ? const Text('تنظیم بعضی از اعلان‌ها روی گوشی انجام نشد.') : null,
                                    onTap: _openReminder,
                                  ),
                                ),
                                ListTile(leading: const Icon(Icons.family_restroom_rounded), title: const Text('خلاصه برای خانواده'), onTap: _openFamily),
                                ListTile(leading: const Icon(Icons.lock_outline_rounded), title: const Text('بازتاب خصوصی مطالعه'), onTap: () => Navigator.push(context,
                                  MaterialPageRoute<void>(builder: (_) => ReflectionScreen(scope: _scope)))),
                              ],
                              if (tab == 1) _planPage(),
                              if (tab == 2) progress(),
                              if (tab == 3) ...[
                                if(widget.studentId==null)report() else
                                  ListTile(title:const Text('ثبت گزارش روزانه'),onTap: _openCentralReport),
                                _todaySummary(),
                              ],
                              if (tab == 4) ...[
                                if (widget.onServices != null) ListTile(title: const Text('خدمات حساب دانش‌آموزی'),
                                  subtitle: const Text('پرونده، گزارش‌های سامانه و مدیریت ورود'), onTap: ()async{
                                    final next=await widget.onServices!(_rows);
                                    if(!mounted)return;
                                    if(next!=null)_selectSection(next);
                                    await _refreshDashboard();
                                    if(mounted){await _loadPrivateMood();await _readReview();}
                                  }),
                                account(),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
          bottomNavigationBar:
              !ready ? null : offlineNavigation(),
        ),
      ),
    );
  }
}
