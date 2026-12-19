import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_popup.dart';
import 'package:ruqiclass_p0/p2_forms.dart';
import 'package:ruqiclass_p0/domain/calendar.dart';
import 'package:ruqiclass_p0/domain/models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'current_week_test.dart' show openWeek;

void main() {
  setUpAll(sqfliteFfiInit);
  testWidgets('empty grid cell opens the existing prefilled form in a sheet', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await openWeek(
      t,
      TeachingTerm(
        id: 't',
        firstMonday: CalendarDate(2026, 10, 5),
        totalWeeks: 20,
      ),
      now: () => DateTime(2026, 10, 6, 8),
    );
    await t.ensureVisible(find.byKey(const Key('p2-empty-2-p1')));
    await t.tap(find.byKey(const Key('p2-empty-2-p1')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('p2-form-sheet')), findsOneWidget);
    expect(find.text('添加课程安排'), findsOneWidget);
    expect(
      t
          .widget<P2DropdownField<int>>(
            find.byKey(const Key('meeting-weekday')),
          )
          .initialValue,
      2,
    );
    expect(
      t
          .widget<P2DropdownField<String>>(
            find.byKey(const Key('meeting-slot')),
          )
          .initialValue,
      'p1',
    );
    expect(t.takeException(), isNull);
  });
  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets(
      'fixed save stays above keyboard and optional values survive collapse at text scale $scale',
      (t) async {
        t.view.physicalSize = const Size(320, 740);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.view.resetViewInsets);
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await openWeek(
          t,
          TeachingTerm(
            id: 't',
            firstMonday: CalendarDate(2026, 10, 5),
            totalWeeks: 20,
          ),
          now: () => DateTime(2026, 10, 6, 8),
        );
        await t.ensureVisible(find.byKey(const Key('p2-empty-2-p1')));
        await t.tap(find.byKey(const Key('p2-empty-2-p1')));
        await t.pumpAndSettle();
        final store = t.widget<P2MeetingPage>(find.byType(P2MeetingPage)).store;
        await t.tap(find.byKey(const Key('meeting-save')));
        await t.pumpAndSettle();
        expect(find.text('请填写课程完整名称'), findsWidgets);
        await t.ensureVisible(find.byKey(const Key('meeting-new-name')));
        await t.enterText(find.byKey(const Key('meeting-new-name')), '表单回归课程');
        t.view.viewInsets = const FakeViewPadding(bottom: 260);
        await t.pumpAndSettle();
        expect(
          t.getRect(find.byKey(const Key('meeting-save'))).bottom,
          lessThanOrEqualTo(480),
        );
        t.view.viewInsets = const FakeViewPadding();
        FocusManager.instance.primaryFocus?.unfocus();
        await t.pumpAndSettle();
        final details = find.byKey(const Key('meeting-details'));
        await t.scrollUntilVisible(
          details,
          250,
          scrollable: find
              .descendant(
                of: find.byKey(const Key('p2-form-sheet')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await t.pumpAndSettle();
        await t.tap(find.text('课程详细信息'));
        await t.pumpAndSettle();
        final room = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == '默认地点（选填）',
        );
        await t.ensureVisible(room);
        await t.enterText(room, '7号楼 A505');
        FocusManager.instance.primaryFocus?.unfocus();
        await t.pumpAndSettle();
        expect(find.text('雾蓝 · 7号楼 A505'), findsOneWidget);
        await Scrollable.ensureVisible(
          t.element(find.text('课程详细信息')),
          alignment: .35,
        );
        await t.pumpAndSettle();
        await t.tap(find.text('课程详细信息'));
        await t.pumpAndSettle();
        expect(room, findsNothing);
        await Scrollable.ensureVisible(
          t.element(find.text('课程详细信息')),
          alignment: .35,
        );
        await t.pumpAndSettle();
        await t.tap(find.text('课程详细信息'));
        await t.pumpAndSettle();
        expect(t.widget<TextField>(room).controller!.text, '7号楼 A505');
        await t.tap(find.byKey(const Key('meeting-save')));
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await t.pumpAndSettle();
        expect(store.snapshot!.courses.single.room, '7号楼 A505');
        expect(store.snapshot!.rules.single.weekday, 2);
        expect(t.takeException(), isNull);
      },
    );
  }
}
