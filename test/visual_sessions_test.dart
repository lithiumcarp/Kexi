import 'clock_wheel_driver.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/local_preferences.dart';
import 'package:ruqiclass_p0/p2_setup.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'current_week_test.dart' show openWeek;

Future<void> scrollEditorTo(
  WidgetTester tester,
  Finder finder,
  double delta, {
  Finder? scrollable,
}) => tester.scrollUntilVisible(
  finder,
  delta,
  scrollable: scrollable ?? find.byType(Scrollable).first,
);

Future<void> clock(WidgetTester tester, String name, String time) async {
  await tester.ensureVisible(find.byKey(Key('$name-button')));
  await tester.tap(find.byKey(Key('$name-button')));
  await tester.pumpAndSettle();
  await selectClockWheel(tester, name, time);
  await tester.tap(find.text('确定'));
  await tester.pumpAndSettle();
}

Future<void> editor(
  WidgetTester tester,
  Future<void> Function(List<PeriodSlot>) save,
) async {
  tester.view.physicalSize = const Size(640, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: P2SlotEditor(onConfirm: save)),
    ),
  );
}

Future<void> generateAndSave(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.ensureVisible(find.byKey(const Key('generate-periods')));
  await tester.tap(find.byKey(const Key('generate-periods')));
  await tester.pumpAndSettle();
  await scrollEditorTo(tester, find.byKey(const Key('confirm-periods')), 350);
  await tester.tap(find.byKey(const Key('confirm-periods')));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(sqfliteFfiInit);
  testWidgets(
    'visual and haptics is an entry and contains the unchanged controls',
    (tester) async {
      await openWeek(
        tester,
        TeachingTerm(
          id: 't',
          firstMonday: CalendarDate(2026, 10, 5),
          totalWeeks: 20,
        ),
      );
      await tester.tap(find.byKey(const Key('p2-nav-3')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const Key('my-settings')), 200, scrollable: find.byType(Scrollable).at(1));
      await tester.tap(find.byKey(const Key('my-settings')));
      await tester.pumpAndSettle();
      final entry = find.byKey(const Key('settings-visual-haptics'));
      expect(entry, findsOneWidget);
      expect(find.byKey(const Key('settings-reduce-motion')), findsNothing);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('appearance-system')), findsOneWidget);
      expect(find.byKey(const Key('settings-materials')), findsOneWidget);
      expect(find.byKey(const Key('settings-reduce-motion')), findsOneWidget);
      expect(find.byKey(const Key('settings-haptic-feedback')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  test('legacy liquid intensity defaults independently and survives JSON roundtrip', () {
    final json = const LocalPreferences(glassLevel: FrostedGlassLevel.low)
        .toJson();
    expect(LocalPreferences.fromJson(json).toJson()['liquidLevel'], 'medium');
    json['liquidLevel'] = 'high';
    final restored = LocalPreferences.fromJson(json)
        .copyWith(nickname: '测试')
        .toJson();
    expect(restored['liquidLevel'], 'high');
    expect(restored['glassLevel'], 'low');
  });
  testWidgets('morning generation may start beyond noon and keep actual end', (
    tester,
  ) async {
    List<PeriodSlot>? saved;
    await editor(tester, (value) async => saved = value);
    await clock(tester, '上午第一节开始', '11:55');
    await tester.enterText(find.byKey(const Key('setup-morning-count')), '2');
    await tester.enterText(find.byKey(const Key('setup-morning-lesson')), '40');
    await tester.enterText(find.byKey(const Key('setup-morning-break')), '10');
    await generateAndSave(tester);
    expect(saved, isNotNull);
    expect(saved!.map((p) => p.startMinute), [715, 765]);
    expect(saved!.map((p) => p.endMinute), [755, 805]);
    expect(saved!.map((p) => p.session).toSet(), {SchoolSession.morning});
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: P2SlotEditor(
            key: UniqueKey(),
            initial: saved!,
            onConfirm: (_) async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('setup-morning-count')))
          .controller!
          .text,
      '2',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('setup-afternoon-count')))
          .controller!
          .text,
      '0',
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'optional and regular session overlap is rejected with specific names',
    (tester) async {
      var saves = 0;
      await editor(tester, (_) async => saves++);
      final early = find.byKey(const Key('setup-earlyReading-enabled'));
      await tester.ensureVisible(early);
      await tester.tap(early);
      await tester.pumpAndSettle();
      await clock(tester, '早读第一节开始', '07:00');
      await clock(tester, '上午第一节开始', '07:20');
      await tester.enterText(find.byKey(const Key('setup-morning-count')), '1');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.ensureVisible(find.byKey(const Key('generate-periods')));
      await tester.tap(find.byKey(const Key('generate-periods')));
      await tester.pumpAndSettle();
      expect(find.textContaining('早读第 1 节 和 上午第 1 节 时间重叠'), findsOneWidget);
      expect(saves, 0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'optional reading and evening generate alongside regular school periods',
    (tester) async {
      List<PeriodSlot>? saved;
      await editor(tester, (value) async => saved = value);
      final early = find.byKey(const Key('setup-earlyReading-enabled'));
      final evening = find.byKey(const Key('setup-eveningStudy-enabled'));
      expect(early, findsOneWidget);
      expect(evening, findsOneWidget);
      expect(tester.widget<SwitchListTile>(early).value, isFalse);
      await tester.ensureVisible(early);
      await tester.tap(early);
      await tester.pumpAndSettle();
      await clock(tester, '早读第一节开始', '07:00');
      await tester.enterText(
        find.byKey(const Key('setup-earlyReading-lesson')),
        '30',
      );
      await clock(tester, '上午第一节开始', '08:00');
      await tester.enterText(find.byKey(const Key('setup-morning-count')), '1');
      await tester.ensureVisible(evening);
      await tester.tap(evening);
      await tester.pumpAndSettle();
      await clock(tester, '晚自习第一节开始', '19:00');
      await tester.enterText(
        find.byKey(const Key('setup-eveningStudy-lesson')),
        '60',
      );
      await generateAndSave(tester);
      expect(saved!.map((p) => p.startMinute), [420, 480, 1140]);
      expect(saved!.map((p) => p.endMinute), [450, 525, 1200]);
      expect(saved!.map((p) => p.label), ['早读', '第 1 节', '晚自习']);
      expect(saved!.map((p) => p.session), [
        SchoolSession.earlyReading,
        SchoolSession.morning,
        SchoolSession.eveningStudy,
      ]);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: P2SlotEditor(
              key: UniqueKey(),
              initial: saved!,
              onConfirm: (_) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(
              find.byKey(const Key('setup-earlyReading-lesson')),
            )
            .controller!
            .text,
        '30',
      );
      expect(
        tester
            .widget<TextField>(
              find.byKey(const Key('setup-eveningStudy-lesson')),
            )
            .controller!
            .text,
        '60',
      );
      expect(tester.takeException(), isNull);
    },
  );
}
