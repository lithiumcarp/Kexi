import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/ai/ai_client.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_orb_layout.dart';
import 'package:ruqiclass_p0/ai/ai_orb_position_page.dart';
import 'package:ruqiclass_p0/ai/ai_settings_page.dart';

class PositionAi extends AiController {
  PositionAi() {
    ready = true;
    orbLongPressAction = AiOrbLongPressAction.quickAsk;
  }
  var saves = 0;
  bool fail = false;
  @override
  Future<void> configure({
    bool? consent,
    bool? enabled,
    bool? readSchedule,
    bool? right,
    double? orbFraction,
    AiOrbLongPressAction? orbLongPressAction,
    AiEffort? effort,
  }) async {
    if (fail) throw StateError('save failed');
    saves++;
    this.right = right ?? this.right;
    this.orbFraction = orbFraction ?? this.orbFraction;
    this.orbLongPressAction = orbLongPressAction ?? this.orbLongPressAction;
    notifyListeners();
  }
}

void main() {
  test('shared placement round trips and respects safe areas on rotation', () {
    for (final size in [
      const Size(390, 844),
      const Size(844, 390),
      const Size(90, 100),
    ]) {
      final layout = AiOrbLayout(
        size,
        const EdgeInsets.only(top: 30, bottom: 24),
      );
      for (final right in [true, false]) {
        for (final fraction in [0.0, .3, 1.0]) {
          final pos = layout.position(right, fraction);
          expect(pos.dx, inInclusiveRange(0, size.width - 56));
          expect(pos.dy, inInclusiveRange(0, size.height - 56));
          expect(
            layout.fractionOf(pos),
            closeTo(layout.top == layout.bottom ? .5 : fraction, .0001),
          );
        }
      }
    }
  });
  testWidgets('settings choose an exclusive long-press action', (t) async {
    final ai = PositionAi();
    addTearDown(ai.dispose);
    await t.pumpWidget(MaterialApp(home: AiSettingsPage(ai: ai)));
    await t.pumpAndSettle();
    final field = find.byKey(const Key('ai-long-press-action'));
    await t.ensureVisible(field);
    await t.pumpAndSettle();
    await t.tap(field);
    await t.pumpAndSettle();
    await t.tap(find.text('调节位置'));
    await t.pumpAndSettle();
    expect(ai.orbLongPressAction, AiOrbLongPressAction.move);
    expect(ai.saves, 1);
  });
  for (final size in [const Size(390, 844), const Size(844, 390)]) {
    testWidgets(
      'preview drag saves shared position while quick mode is selected at $size',
      (t) async {
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final ai = PositionAi();
        addTearDown(ai.dispose);
        await t.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: AiOrbPositionPage(ai: ai),
          ),
        );
        await t.pumpAndSettle();
        final handle = find.byKey(const Key('ai-position-handle'));
        await t.ensureVisible(handle);
        await t.pumpAndSettle();
        await t.drag(handle, const Offset(-220, -90));
        await t.pumpAndSettle();
        expect(ai.right, isFalse);
        expect(ai.orbFraction, lessThan(1));
        expect(ai.orbLongPressAction, AiOrbLongPressAction.quickAsk);
        await t.ensureVisible(find.byKey(const Key('ai-position-reset')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const Key('ai-position-reset')));
        await t.pumpAndSettle();
        expect(ai.right, isTrue);
        expect(ai.orbFraction, 1);
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'failed position save reverts the visual and keeps previous preference',
    (t) async {
      final ai = PositionAi()..fail = true;
      addTearDown(ai.dispose);
      await t.pumpWidget(MaterialApp(home: AiOrbPositionPage(ai: ai)));
      await t.pumpAndSettle();
      await t.drag(
        find.byKey(const Key('ai-position-handle')),
        const Offset(-220, -90),
      );
      await t.pumpAndSettle();
      expect(ai.right, isTrue);
      expect(ai.orbFraction, 1);
      expect(ai.saves, 0);
      expect(find.text('位置未保存，请稍后重试。'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
