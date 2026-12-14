import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taranom_hamdeli/screens/apex_dashboard.dart';
import 'package:taranom_hamdeli/screens/apex_demo_screen.dart';
import 'package:taranom_hamdeli/services/encrypted_backup.dart';

const legacyKey = 'apex360_offline_v1';

Future<void> openApp(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: ApexDemoScreen()));
  await tester.pumpAndSettle();
}

Future<void> tapInList(WidgetTester tester, Finder target) async {
  final visibleTarget = target.hitTestable();
  await tester.dragUntilVisible(
    visibleTarget,
    find.byType(ListView),
    const Offset(0, -180),
  );
  await tester.tap(visibleTarget);
  await tester.pumpAndSettle();
}

void main() {
  WidgetController.hitTestWarningShouldBeFatal = true;
  late Map<String, dynamic> legacyData;
  late String fixture;

  setUp(() {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    legacyData = {
      'studentName': 'دانش‌آموز آزمایشی',
      'studentGrade': 'هشتم',
      'studentTrack': 'تجربی',
      'tasks': [
        {
          'title': 'ریاضی',
          'date': today,
          'topic': 'کسرها',
          'plannedMinutes': 35,
          'priority': 1,
          'done': false,
        },
      ],
      'reports': [
        {
          'subject': 'علوم',
          'date': today,
          'minutes': 45,
          'tests': 21,
          'satisfaction': 7,
          'mood': 3,
          'stress': 3,
          'note': 'نمونه',
        },
        for (final (subject, minutes, tests) in [
          ('ریاضی', 60, 35),
          ('زیست', 75, 40),
          ('شیمی', 90, 60),
        ])
          {
            'subject': subject,
            'date': today,
            'minutes': minutes,
            'tests': tests,
            'satisfaction': 7,
            'mood': 3,
            'stress': 3,
            'note': '',
          },
      ],
    };
    fixture = jsonEncode(legacyData);
    SharedPreferences.setMockInitialValues({legacyKey: fixture});
  });

  testWidgets('older prefixed Persian grades keep the offline home accessible',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      legacyKey: jsonEncode({...legacyData, 'studentGrade': 'پایه ۸'}),
    });
    await openApp(tester);
    expect(find.byType(ApexDashboard), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(jsonDecode(prefs.getString(legacyKey)!)['reports'],
        legacyData['reports']);
  });

  testWidgets('study from a home task carries context into the report',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      legacyKey: fixture,
      'apex360_focus_v1_personal': '{"total":900,"paused":780,"endsAt":null}',
    });
    await openApp(tester);
    await tester.tap(find.text('شروع مطالعه'));
    await tester.pumpAndSettle();
    expect(find.text('تکلیف این نوبت'), findsOneWidget);
    await tapInList(tester, find.text('انتقال ۲ دقیقه به گزارش'));
    final subject = find.widgetWithText(TextField, 'نام درس');
    expect(tester.widget<TextField>(subject).controller!.text, 'ریاضی');
    expect(find.text('با ثبت عملکرد، وضعیت تکلیف خودکار به‌روز می‌شود.'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(legacyKey), fixture);
  });

  testWidgets('Live plan creates both targets, links the saved report and updates weekly results offline', (tester) async {
    tester.view.physicalSize=const Size(440,1600);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    await openApp(tester);
    Future<void> tap(String label)async{
      await tester.tap(find.text(label).first);
      await tester.pumpAndSettle();
    }
    Future<void> fill(String label,String value)async{
      await tester.enterText(find.widgetWithText(TextField,label),value);
      await tester.pumpAndSettle();
    }
    await tap('برنامه من');
    await tap('امروز');
    await tap('تکلیف تازه');
    await fill('درس یا تکلیف','شیمی');
    await fill('هدف تست','۱۲');
    await fill('هدف تشریحی','۳');
    await tester.tap(find.textContaining('زمان دقیق، مبحث'));
    await tester.pumpAndSettle();
    await fill('مبحث یا نوع فعالیت','پیوند');
    await tap('افزودن به برنامه');
    expect(find.text('شیمی · پیوند'),findsOneWidget);
    expect(find.textContaining('۰ از ۱۲ تست'), findsOneWidget);
    await tap('ثبت مطالعه');
    await fill('تعداد تست','۱۲');
    await fill('تعداد تشریحی','۳');
    await tap('ذخیره گزارش روی گوشی');
    await tap('برنامه من');
    await tap('امروز');
    expect(find.text('۱۰۰٪ · انجام شد'), findsOneWidget);
    await tap('هفته');
    expect(find.text('۳ از ۳ تشریحی'),findsOneWidget);
    final prefs=await SharedPreferences.getInstance();
    final data=jsonDecode(prefs.getString(legacyKey)!);
    expect(data['reports'].single['live']['ref'],'p-${data['tasks'].single['id']}');
    await tester.tap(find.byTooltip('هفتهٔ بعد'));
    await tester.pumpAndSettle();
    expect(find.text('شیمی · پیوند'),findsNothing);
  });

  testWidgets('blank matrix persists edit, repeat, move and copy without overwriting a neighbor', (tester) async {
    tester.view.physicalSize=const Size(1024,840);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    await openApp(tester);
    Future<void> tap(Finder f)async{
      await tester.ensureVisible(f.first);
      await tester.pumpAndSettle();
      await tester.tap(f.first);
      await tester.pumpAndSettle();
    }
    Future<void> field(String key,String text)async{
      await tester.enterText(find.byKey(ValueKey(key)),text);
      await tester.pumpAndSettle();
    }
    Future<void> cell(int d,int i)=>tap(find.byKey(ValueKey('cell-$d-$i')));
    await tap(find.text('برنامه من'));
    expect(find.text('برنامهٔ هفتگی'),findsOneWidget);
    await tap(find.text('نوبت جدید'));
    await cell(0,0);
    await field('درس','شیمی');
    await field('مبحث','پیوند');
    Future<void> choose(String key,int hour,int minute)async{
      await tap(find.byKey(ValueKey(key)));
      for(final (label,value) in [('ساعت',hour),('دقیقه',minute)]){
        final wheel=find.descendant(of:find.byKey(ValueKey('clock-$label')),matching:find.byType(ListWheelScrollView));
        final scroll=tester.widget<ListWheelScrollView>(wheel);
        (scroll.controller! as FixedExtentScrollController).jumpToItem(value);
      }
      await tester.pumpAndSettle();
      await tap(find.text('تأیید ساعت'));
    }
    await choose('شروع',16,10);
    expect(find.text('۱۶:۵۵'),findsOneWidget);
    await choose('پایان',16,10);
    expect(find.textContaining('بعد از شروع انتخاب کن'),findsOneWidget);
    await tap(find.text('لغو'));
    await choose('پایان',16,50);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('دقیقه'))).controller!.text,'۴۰');
    await field('دقیقه','۶۰');
    expect(find.text('۱۷:۱۰'),findsOneWidget);
    await field('دقیقه','40');
    expect(find.text('۱۶:۵۰'),findsOneWidget);
    await tap(find.byKey(const ValueKey('پایان')));
    await tap(find.text('لغو'));
    expect(find.text('۱۶:۵۰'),findsOneWidget);
    await field('تعداد تست','۱۲');
    await field('تشریحی','۳');
    await field('توضیحات','مرور فصل');
    await tap(find.widgetWithText(FilterChip,'یکشنبه'));
    await tap(find.text('ذخیره در جدول'));
    expect(find.text('شیمی'),findsNWidgets(2));
    await cell(1,0);
    await tap(find.text('کپی'));
    await cell(2,1);
    await tap(find.text('ذخیره در جدول'));
    await cell(0,0);
    await tap(find.text('جابه‌جایی'));
    await cell(3,2);
    await tap(find.text('انتقال به این خانه'));
    final prefs=await SharedPreferences.getInstance();
    final data=jsonDecode(prefs.getString(legacyKey)!);
    final tasks=data['tasks'] as List;
    expect(data['weekRows'].values.single,5);
    expect(tasks.length,3);
    expect(tasks.map((t)=>t['id']).toSet().length,3);
    expect(tasks.map((t)=>t['weekRow']),unorderedEquals([2,0,1]));
    for(final t in tasks){
      expect(t['description'],'مرور فصل');
      expect(t['startMinute'],970);
      expect(t['plannedMinutes'],40);
      expect(t['plannedTests'],12);
      expect(t['plannedWritten'],3);
    }
  });

  testWidgets('invalid task minutes cannot save the previous duration',
      (tester) async {
    await openApp(tester);
    await tester.tap(find.text('برنامه من'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('امروز'));
    await tester.pumpAndSettle();
    await tapInList(tester, find.text('تکلیف تازه'));
    await tapInList(tester, find.textContaining('زمان دقیق، مبحث'));
    final input = find.widgetWithText(TextFormField, 'زمان دقیق (دقیقه)');
    await tester.ensureVisible(input);
    await tester.enterText(input, '۶۰۱');
    await tester.pumpAndSettle();
    final button = find.widgetWithText(FilledButton, 'افزودن به برنامه');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(legacyKey), fixture);
    await tester.enterText(input, '۳۵');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
  });

  testWidgets('personal plan title fits the narrow navigation bar',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await openApp(tester);

    final label = find.text('برنامه من');
    final bar = find.byKey(const ValueKey('apex-offline-navigation'));
    final labelBounds = tester.getRect(label);
    final barBounds = tester.getRect(bar);
    expect(labelBounds.left, greaterThanOrEqualTo(barBounds.left));
    expect(labelBounds.right, lessThanOrEqualTo(barBounds.right));
    expect(labelBounds.top, greaterThanOrEqualTo(barBounds.top));
    expect(labelBounds.bottom, lessThanOrEqualTo(barBounds.bottom));
    await tester.tap(label);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('key screens fit a small viewport with enlarged text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openApp(tester);

    for (final label in ['برنامه من', 'گزارش', 'پیشرفت', 'حساب', 'خانه']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: label);
    }
  });

  testWidgets(
      'authenticated backup restores profile and reports after confirmation',
      (tester) async {
    const password = 'synthetic-backup-password';
    final previous =
        jsonEncode({...legacyData, 'studentName': 'پروفایل آزمایشی دیگر'});
    SharedPreferences.setMockInitialValues({legacyKey: previous});
    final payload = jsonEncode({...legacyData, 'format': 'apex360-backup-v1'});
    final restored = await tester.runAsync(() async {
      final bytes = await EncryptedBackup.encode(payload, password);
      final envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      expect(envelope['format'], 'apex360-encrypted-v1');
      expect(utf8.decode(bytes), isNot(contains('studentName')));
      await expectLater(EncryptedBackup.decode(bytes, 'incorrect-password'),
          throwsA(isA<Exception>()));
      final cipher = base64Decode(envelope['cipher'] as String);
      cipher[0] ^= 1;
      envelope['cipher'] = base64Encode(cipher);
      final tampered = utf8.encode(jsonEncode(envelope));
      await expectLater(EncryptedBackup.decode(tampered, password),
          throwsA(isA<Exception>()));
      return EncryptedBackup.decode(bytes, password);
    });
    expect(restored, payload);
    await openApp(tester);
    final dynamic screen = tester.state(find.byType(ApexDemoScreen));
    final prefs = await SharedPreferences.getInstance();

    final Future<void> canceled = screen.restoreBackup(suppliedRaw: restored);
    await tester.pumpAndSettle();
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();
    await canceled;
    expect(prefs.getString(legacyKey), previous);

    final Future<void> confirmed = screen.restoreBackup(suppliedRaw: restored);
    await tester.pumpAndSettle();
    await tester.tap(find.text('بازیابی'));
    await tester.pumpAndSettle();
    await confirmed;
    expect(jsonDecode(prefs.getString(legacyKey)!), legacyData);
    expect(prefs.getString('${legacyKey}_before_restore'), previous);
  });

  testWidgets(
      'v15-shaped data loads and switching theme leaves its bytes intact', (
    tester,
  ) async {
    await openApp(tester);
    expect(find.text('سلام، دانش‌آموز آزمایشی'), findsOneWidget);
    await tester.tap(find.text('پیشرفت'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(MissionBoard), matching: find.text('۲۷۰ دقیقه مطالعه')), findsOneWidget);
    expect(find.descendant(of: find.byType(MissionBoard), matching: find.text('۱۵۶ تست')), findsOneWidget);
    await tester.tap(find.text('خانه'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(ApexDashboard))).brightness,
      Brightness.light,
    );

    await tester.tap(find.byTooltip('حالت شب'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(ApexDashboard))).brightness,
      Brightness.dark,
    );

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(legacyKey), fixture);
    await tester.pumpWidget(const SizedBox.shrink());
    await openApp(tester);
    expect(find.byTooltip('حالت روز'), findsOneWidget);
    await tester.tap(find.byTooltip('حالت روز'));
    await tester.pumpAndSettle();
    expect(prefs.getString(legacyKey), fixture);
  });

  testWidgets('dashboard task updates preserve v15-shaped reports and profile',
      (
    tester,
  ) async {
    await openApp(tester);
    final task = find.byType(CheckboxListTile);
    await tapInList(tester, task);

    final prefs = await SharedPreferences.getInstance();
    final stored =
        jsonDecode(prefs.getString(legacyKey)!) as Map<String, dynamic>;
    expect(stored['reports'], legacyData['reports']);
    expect(stored['studentName'], legacyData['studentName']);
    expect(stored['studentGrade'], legacyData['studentGrade']);
    expect(stored['studentTrack'], legacyData['studentTrack']);
    // A check opens the shared draft. No minutes or medals before save.
    expect(stored['tasks'],legacyData['tasks']);
    expect(find.text('ثبت گزارش روزانه'),findsOneWidget);
    expect(find.text('اتصال گزارش به تکلیف برنامه'),findsOneWidget);
  });

  testWidgets('weekly charts aggregate minutes and tests from legacy reports', (
    tester,
  ) async {
    await openApp(tester);
    await tester.tap(find.text('پیشرفت'));
    await tester.pumpAndSettle();

    final charts =
        tester.widgetList<ApexWeekChart>(find.byType(ApexWeekChart)).toList();
    expect(charts, hasLength(2));
    final offset=(DateTime.now().weekday+1)%7;
    expect(charts[0].days.map((day) => day.value), List.generate(7,(i)=>i==offset?270:0));
    expect(charts[1].days.map((day) => day.value), List.generate(7,(i)=>i==offset?156:0));
  });

  testWidgets(
    'planner opens a linked study report and saves it with its task',
    (tester) async {
      await openApp(tester);
      await tester.tap(find.text('برنامه من'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('امروز'));
      await tester.pumpAndSettle();
      final reportAction = find.text('ثبت مطالعه');
      await tapInList(tester, reportAction);
      expect(find.text('اتصال گزارش به تکلیف برنامه'), findsOneWidget);
      expect(find.text('با ثبت عملکرد، وضعیت تکلیف خودکار به‌روز می‌شود.'),findsOneWidget);
      final save = find.text('ذخیره گزارش روی گوشی');
      await tester.dragUntilVisible(
          save.hitTestable(), find.byType(ListView), const Offset(0, -120));
      await tester.tap(save);
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      final stored =
          jsonDecode(prefs.getString(legacyKey)!) as Map<String, dynamic>;
      expect((stored['tasks'] as List).single['done'], true);
      expect((stored['reports'] as List).first['linkedTitle'], 'ریاضی');
      expect(
        (stored['reports'] as List).skip(1),
        legacyData['reports'],
      );
    },
  );
}
