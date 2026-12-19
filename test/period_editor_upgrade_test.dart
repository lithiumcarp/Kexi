import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoPicker;

import 'clock_wheel_driver.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/domain/occurrence_resolver.dart';
import 'package:ruqiclass_p0/domain/schedule_editing.dart';
import 'package:ruqiclass_p0/p2_grid.dart';
import 'package:ruqiclass_p0/p2_setup.dart';

List<PeriodSlot> slots() => [
  for (var i = 0; i < 3; i++)
    PeriodSlot(
      id: 'p$i',
      label: '第 ${i + 1} 节',
      startMinute: 480 + i * 60,
      endMinute: 525 + i * 60,
      order: i,
    ),
];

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

Future<void> showEditor(
  WidgetTester tester, {
  Size size = const Size(360, 1200),
  double scale = 1,
  double keyboardInset = 0,
  bool reducedMotion = false,
  required Future<void> Function(List<PeriodSlot>) onConfirm,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(scale),
          viewInsets: EdgeInsets.only(bottom: keyboardInset),
          disableAnimations: reducedMotion,
        ),
        child: Scaffold(
          body: P2SlotEditor(initial: slots(), onConfirm: onConfirm),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await scrollEditorTo(
    tester,
    find.byKey(const Key('slot-p0')),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await Scrollable.ensureVisible(
    tester.element(find.byKey(const Key('slot-p0'))),
    alignment: .05,
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    '320dp doubled text keeps summary actions usable without overflow',
    (tester) async {
      await showEditor(
        tester,
        size: const Size(320, 1100),
        scale: 2,
        onConfirm: (_) async {},
      );
      expect(find.byKey(const Key('slot-drag-p0')), findsOneWidget);
      expect(
        tester.getRect(find.byKey(const Key('slot-drag-p0'))).width,
        greaterThanOrEqualTo(48),
      );
      await tester.tap(find.byKey(const Key('slot-expand-p0')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('start-p0')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('collapsed period is a compact summary without hiding actions', (
    tester,
  ) async {
    await showEditor(tester, onConfirm: (_) async {});
    expect(
      tester.getSize(find.byKey(const Key('slot-p0'))).height,
      lessThanOrEqualTo(100),
    );
    expect(find.byKey(const Key('slot-drag-p0')), findsOneWidget);
    await tester.tap(find.byKey(const Key('slot-expand-p0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('start-p0')), findsOneWidget);
  });
  for (final (name, atEdge, hold) in [
    ('held center', false, const Duration(milliseconds: 700)),
    ('held edge', true, const Duration(milliseconds: 700)),
    ('immediate edge', true, Duration.zero),
  ]) {
    testWidgets(
      'drag handle works from $name without a tooltip stealing touch',
      (tester) async {
        List<PeriodSlot>? saved;
        await showEditor(
          tester,
          size: const Size(640, 1800),
          onConfirm: (value) async => saved = value,
        );
        final rect = tester.getRect(find.byKey(const Key('slot-drag-p0')));
        final start = atEdge ? rect.topLeft + const Offset(3, 3) : rect.center;
        final targetY =
            tester.getRect(find.byKey(const Key('slot-p2'))).bottom - 12;
        final gesture = await tester.startGesture(start);
        await tester.pump(hold);
        await gesture.moveTo(start + const Offset(0, 30));
        await tester.pump(const Duration(milliseconds: 30));
        await gesture.moveTo(Offset(start.dx, targetY));
        await tester.pump(const Duration(milliseconds: 400));
        await gesture.up();
        await tester.pumpAndSettle();
        await scrollEditorTo(
          tester,
          find.byKey(const Key('confirm-periods')),
          300,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirm-periods')));
        await tester.pumpAndSettle();
        expect(saved, isNull);
        expect(find.textContaining('排列和时间顺序不一致'), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(const Key('slot-label-p0'))).data,
          isNot('第 1 节'),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'narrow large-text start/end editors remain readable and save edits',
    (tester) async {
      List<PeriodSlot>? saved;
      await showEditor(
        tester,
        size: const Size(320, 1100),
        scale: 1.5,
        keyboardInset: 300,
        reducedMotion: true,
        onConfirm: (value) async => saved = value,
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('slot-expand-p0')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('slot-expand-p0')));
      await tester.pumpAndSettle();
      for (final (key, label, valid) in [
        ('start-p0', '开始', '08:35'),
        ('end-p0', '结束', '08:55'),
      ]) {
        final field = find.byKey(Key(key));
        if (field.evaluate().isEmpty) {
          await scrollEditorTo(
            tester,
            field,
            300,
            scrollable: find.byType(Scrollable).first,
          );
        }
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: field,
            matching: find.byKey(Key('$label-button')),
          ),
        );
        await tester.pumpAndSettle();
        final input = find.byType(CupertinoPicker);
        await tester.ensureVisible(input.first);
        await tester.pumpAndSettle();
        expect(input, findsNWidgets(2));
        expect(tester.getSize(input.first).width, greaterThan(85));
        final hours = tester.widget<CupertinoPicker>(input.first);
        final minutes = tester.widget<CupertinoPicker>(input.last);
        expect(
          hours.childDelegate.estimatedChildCount,
          label == '结束' ? 25 : 24,
        );
        expect(minutes.childDelegate.estimatedChildCount, 60);
        expect(tester.takeException(), isNull);
        final confirm = find.byKey(Key('clock-confirm-$label'));
        await selectClockWheel(tester, label, valid);
        await tester.ensureVisible(confirm);
        await tester.pumpAndSettle();
        await tester.tap(confirm);
        await tester.pumpAndSettle();
      }
      final saveButton = find.byKey(const Key('confirm-periods'));
      if (saveButton.evaluate().isEmpty) {
        await scrollEditorTo(
          tester,
          saveButton,
          300,
          scrollable: find.byType(Scrollable).first,
        );
      }
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-periods')));
      await tester.pumpAndSettle();
      expect(saved!.first.startMinute, 515);
      expect(saved!.first.endMinute, 535);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'dragging down then up preserves edited identity and linked course times',
    (tester) async {
      List<PeriodSlot>? saved;
      await showEditor(
        tester,
        size: const Size(640, 1800),
        onConfirm: (value) async => saved = value,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('slot-label-p0')),
          matching: find.byType(EditableText),
        ),
        findsNothing,
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final handle = find.byKey(const Key('slot-drag-p0'));
      expect(handle, findsOneWidget);
      final start = tester.getCenter(handle);
      final bottom = tester.getRect(find.byKey(const Key('slot-p2'))).bottom;
      await tester.timedDragFrom(
        start,
        Offset(0, bottom - start.dy - 12),
        const Duration(seconds: 1),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.byKey(const Key('slot-p0'))).dy,
        greaterThan(tester.getTopLeft(find.byKey(const Key('slot-p2'))).dy),
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('slot-label-p0'))).data,
        '第 3 节',
      );
      await scrollEditorTo(
        tester,
        find.byKey(const Key('confirm-periods')),
        300,
      );
      await tester.tap(find.byKey(const Key('confirm-periods')));
      await tester.pumpAndSettle();
      expect(saved, isNull);
      expect(find.textContaining('排列和时间顺序不一致'), findsOneWidget);
      final monday = CalendarDate(2026, 10, 5);
      final before = ScheduleSnapshot(
        term: TeachingTerm(id: 't', firstMonday: monday, totalWeeks: 2),
        periods: slots(),
        courses: [Course(id: 'c', fullName: '测试课', colorValue: 0xFFE8F5EE)],
        rules: [
          MeetingRule(
            id: 'r',
            courseId: 'c',
            weekday: 1,
            slotId: 'p0',
            weeks: WeekPattern.range(1, 2),
          ),
        ],
      );
      await tester.ensureVisible(handle);
      final upStart = tester.getCenter(handle);
      final top = tester.getRect(find.byKey(const Key('slot-p1'))).top;
      await tester.timedDragFrom(
        upStart,
        Offset(0, top - upStart.dy + 12),
        const Duration(seconds: 1),
      );
      await tester.pumpAndSettle();
      await scrollEditorTo(
        tester,
        find.byKey(const Key('confirm-periods')),
        300,
      );
      await tester.tap(find.byKey(const Key('confirm-periods')));
      await tester.pumpAndSettle();
      expect(saved!.map((slot) => slot.id), ['p0', 'p1', 'p2']);
      expect(saved!.first.label, '第 1 节');
      final after = ScheduleEditing.updatePeriods(before, saved!);
      final occurrence = OccurrenceResolver(after).forDate(monday).single;
      expect((occurrence.startMinute, occurrence.endMinute), (480, 525));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'seven-column grid shows full start - end ranges at narrow large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final monday = CalendarDate(2026, 10, 5);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: P2WeekGrid(
                  schedule: ScheduleSnapshot(
                    term: TeachingTerm(
                      id: 't',
                      firstMonday: monday,
                      totalWeeks: 2,
                    ),
                    periods: slots(),
                  ),
                  week: 1,
                  today: monday,
                  onEmptyCell: (_, _) {},
                  cardBuilder: (_, _) => const SizedBox(),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('08:00 - 08:45'), findsOneWidget);
      expect(find.text('09:00 - 09:45'), findsOneWidget);
      expect(find.byKey(const Key('p2-day-7')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
