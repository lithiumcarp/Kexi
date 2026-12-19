import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ruqiclass_p0/ai/ai_controller.dart';
import 'package:ruqiclass_p0/ai/ai_repository.dart';
import 'package:ruqiclass_p0/ai/ai_orb.dart';

void main() {
  sqfliteFfiInit();
  testWidgets('configured quick hold opens once and never relocates the orb', (
    t,
  ) async {
    late AiController ai;
    await t.runAsync(() async {
      final repo = await AiRepository.open(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      await repo.saveSettings({
        'orbLongPressAction': 'quickAsk',
        'right': true,
        'orbFraction': .5,
      });
      ai = AiController(openRepository: () async => repo);
      await ai.load();
    });
    addTearDown(ai.dispose);
    var opens = 0;
    var quicks = 0;
    var feedback = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AiOrb(
            ai: ai,
            onOpen: () => opens++,
            onQuickOpen: () => quicks++,
            onDragStart: () => feedback++,
          ),
        ),
      ),
    );
    final orb = find.byType(GestureDetector).last;
    final before = t.getCenter(orb);
    final gesture = await t.startGesture(before);
    await t.pump(const Duration(milliseconds: 600));
    expect(quicks, 1);
    expect(opens, 0);
    expect(feedback, 1);
    await gesture.moveBy(const Offset(-200, -100));
    await gesture.up();
    await t.pumpAndSettle();
    expect(quicks, 1);
    expect(opens, 0);
    expect(ai.right, isTrue);
    expect(ai.orbFraction, .5);
    await t.tapAt(before);
    expect(opens, 1);
    expect(t.takeException(), isNull);
  });
}
