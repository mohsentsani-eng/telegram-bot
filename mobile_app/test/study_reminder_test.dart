import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taranom_hamdeli/screens/study_reminder_screen.dart';

void main() {
  test('uses next meeting before unfinished tasks and missing reports', () {
    final now = DateTime(2026, 12, 11, 9);
    final first = now.add(const Duration(hours: 2));
    expect(suggestReminder(now, meetings: [now, first.add(const Duration(hours: 1)), first], unfinished: 2, reported: false).at,
      first.subtract(const Duration(minutes: 10)));
    expect(suggestReminder(now, meetings: [], unfinished: 2, reported: true).message, contains('تکلیف'));
    expect(suggestReminder(now, meetings: [], unfinished: 0, reported: false).message, contains('ثبت نکرده'));
  });

  testWidgets('sets and cancels a private scoped reminder with the selected device sound', (t) async {
    const channel = MethodChannel('apex360/focus');
    final updates = <Map>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'planOptions') return {'enabled':true,'allowed':true,'exact':true,'sound':'default'};
      if (call.method == 'studyStatus') return 0;
      updates.add(call.arguments as Map);
      return updates.last['at'] == null ? 'off' : 'scheduled';
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await t.pumpWidget(const MaterialApp(home: StudyReminderScreen(scope: 'fixture', suggestion: (message: 'یادآور', at: null))));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('تنظیم یادآور'),240,scrollable:find.byType(Scrollable).first);
    await t.ensureVisible(find.text('تنظیم یادآور'));
    await t.tap(find.text('تنظیم یادآور'));
    await t.pumpAndSettle();
    expect(updates.single['scope'], 'fixture');
    expect(updates.single.containsKey('voice'), false);
    expect(updates.single['at'], greaterThan(DateTime.now().millisecondsSinceEpoch));
    await t.ensureVisible(find.text('لغو یادآور'));
    await t.tap(find.text('لغو یادآور'));
    await t.pumpAndSettle();
    expect(updates.last['at'], isNull);
  });
  testWidgets('calm chime can be previewed, muted and selected again', (t) async {
    const channel = MethodChannel('apex360/focus');
    var sound = 'calm';
    var alarm=false;
    var lead=10,delay=5,hour=17;
    final previews = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'studyStatus':
          return 0;
        case 'planOptions':
          return {'enabled': true, 'allowed': true, 'exact': true, 'sound': sound,'alarm':alarm,'before':lead,'late':delay,'reviewHour':hour};
        case 'voiceFile':
          sound='content://fixture/recording';
          return sound;
        case 'planSet':
          alarm=call.arguments['alarm'];
          sound = call.arguments['sound'];
          lead=call.arguments['before'];
          delay=call.arguments['late'];
          hour=call.arguments['reviewHour'];
          return null;
        case 'planPreview':
          previews.add(sound);
          return true;
        default:
          fail('Unexpected method ${call.method}');
      }
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await t.pumpWidget(const MaterialApp(home: StudyReminderScreen(scope: 'fixture', suggestion: (message: 'یادآور', at: null))));
    await t.pumpAndSettle();
    expect(find.text('آهنگ آرام آپکس'), findsOneWidget);
    await t.tap(find.byTooltip('پیش‌شنیدن'));
    await t.pumpAndSettle();
    expect(previews, ['calm']);
    await t.tap(find.text('زنگ مطالعه'));
    await t.pumpAndSettle();
    expect(alarm,isTrue);
    await t.ensureVisible(find.text('صدای ضبط‌شده'));
    await t.tap(find.text('صدای ضبط‌شده'));
    await t.pumpAndSettle();
    expect(sound,'content://fixture/recording');
    expect(find.text('صدای انتخابی گوشی'), findsOneWidget);
    await t.tap(find.byTooltip('پیش‌شنیدن'));
    await t.pumpAndSettle();
    expect(previews, ['calm','content://fixture/recording']);
    await t.ensureVisible(find.text('بی‌صدا'));
    await t.tap(find.text('بی‌صدا'));
    await t.pumpAndSettle();
    expect(sound, 'silent');
    expect(t.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.volume_up_outlined)).onPressed, isNull);
    await t.tap(find.text('آهنگ آرام'));
    await t.pumpAndSettle();
    expect(sound, 'calm');
    await t.tap(find.text('زمان‌بندی اعلان‌ها'));
    await t.pumpAndSettle();
    for(final (index,v) in [(0,20),(1,3),(2,19)]){
      final field=t.widget<DropdownButton<int>>(find.byType(DropdownButton<int>).at(index));
      field.onChanged!(v);
      await t.pumpAndSettle();
    }
    expect([lead,delay,hour],[20,3,19]);
    await t.drag(find.byType(ListView).first,const Offset(0,800));
    await t.pumpAndSettle();
    expect(find.textContaining('۲۰ دقیقه پیش از شروع'),findsOneWidget);
  });

}
