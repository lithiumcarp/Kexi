import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';
import 'package:ruqiclass_p0/ai/ai_orb.dart';
import 'package:ruqiclass_p0/p2_haptics.dart';

void main() {
  sqfliteFfiInit();
  testWidgets('orb follows long drag, remembers side and keeps ordinary taps', (
    t,
  ) async {
    late AiController ai;
    await t.runAsync(() async {
      final repo = await AiRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      ai = AiController(openRepository: () async => repo);
      await ai.load();
    });
    var opened = 0;
    var hapticEnabled = true;
    final haptics = P2Haptics();
    final calls = <Object?>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            calls.add(call.arguments);
          }
          return null;
        });
    addTearDown(() {
      haptics.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AiOrb(
            ai: ai,
            onOpen: () => opened++,
            onDragStart: () => haptics.selection(enabled: hapticEnabled),
          ),
        ),
      ),
    );
    final orb = find.byTooltip('课汐助手 · 长按拖动');
    expect(t.getSize(orb).width, greaterThanOrEqualTo(54));
    final before = t.getCenter(orb);
    final gesture = await t.startGesture(before);
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 180));
    final lifted = t.widget<Transform>(find.byKey(const Key('ai-orb-visual')));
    expect(lifted.transform.storage[13], closeTo(-28, .1));
    expect(lifted.transform.storage[12].abs(), closeTo(14, .1));
    await gesture.moveBy(const Offset(-150, -50));
    await t.pump();
    await gesture.moveBy(const Offset(-150, 0));
    await t.pump();
    expect(t.getCenter(orb).dx, closeTo(before.dx - 300, 2));
    expect(calls, ['HapticFeedbackType.selectionClick']);
    await gesture.up();
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await t.pumpAndSettle();
    await t.tap(orb);
    expect(opened, 1);
    await t.tapAt(t.getTopLeft(orb) + const Offset(1, 1));
    expect(opened, 2);
    hapticEnabled = false;
    final second = await t.startGesture(t.getCenter(orb));
    await t.pump(const Duration(milliseconds: 600));
    await second.moveBy(const Offset(20, -20));
    await second.up();
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await t.pumpAndSettle();
    expect(calls, ['HapticFeedbackType.selectionClick']);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    ai.dispose();
  });
}
