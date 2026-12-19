import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:ruqiclass_p0/p2_week_picker.dart';
import 'package:ruqiclass_p0/p2_liquid_glass.dart';

Future<void> open(WidgetTester t) async {
  t.view.physicalSize = const Size(600, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () => showP2WeekPicker(
              context: c,
              anchor: const Rect.fromLTWH(120, 150, 300, 60),
              term: TeachingTerm(
                id: 't',
                firstMonday: CalendarDate(2026, 10, 5),
                totalWeeks: 60,
              ),
              viewedWeek: 40,
              currentWeek: 1,
            ),
            child: const Text('选周'),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('选周'));
  await t.pump();
}

void main() {
  testWidgets('week panel is compact but last week remains selectable', (
    t,
  ) async {
    await open(t);
    await t.pumpAndSettle();
    final rect = t.getRect(find.byKey(const Key('p2-week-picker-panel')));
    expect(rect.width, lessThanOrEqualTo(320));
    expect(rect.height, lessThanOrEqualTo(340));
    final grid = t.widget<GridView>(
      find.byKey(const Key('p2-week-picker-grid')),
    );
    grid.controller!.jumpTo(grid.controller!.position.maxScrollExtent);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('week-choice-60')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('p2-week-picker-panel')), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'local panel blur stays fixed during arrival and restores on dismissal',
    (t) async {
      await open(t);
      await t.pump(const Duration(milliseconds: 40));
      final filter = find.descendant(
        of: find.byKey(const Key('p2-week-picker-panel')),
        matching: find.byType(BackdropFilter),
      );
      final first = t.widget<BackdropFilter>(filter).filter.toString();
      expect(
        p2LiquidAllowsRefraction(
          t.renderObject(find.byKey(const Key('p2-week-picker-panel'))),
        ),
        true,
      );
      await t.pump(const Duration(milliseconds: 100));
      final middle = t.widget<BackdropFilter>(filter).filter.toString();
      await t.pumpAndSettle();
      final last = t.widget<BackdropFilter>(filter).filter.toString();
      double sigma(String filter) =>
          double.parse(RegExp(r'blur\(([^,]+)').firstMatch(filter)!.group(1)!);
      expect(sigma(first), sigma(middle));
      expect(sigma(middle), sigma(last));
      expect(sigma(last), greaterThan(14));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('p2-week-picker-panel')), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
}
