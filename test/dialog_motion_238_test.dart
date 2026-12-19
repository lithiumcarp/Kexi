import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_motion.dart';

void main() {
  testWidgets('dialog keeps a fixed blur while its foreground arrives', (
    t,
  ) async {
    bool? result;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showP2Dialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Confirm'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Accept'),
                      ),
                    ],
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 40));
    final blur = find.byKey(const Key('p2-dialog-blur'));
    final first = t.widget<BackdropFilter>(blur).filter;
    await t.pump(const Duration(milliseconds: 60));
    expect(t.widget<BackdropFilter>(blur).filter, equals(first));
    await t.pumpAndSettle();
    await t.tap(find.text('Accept'));
    await t.pumpAndSettle();
    expect(result, isTrue);
    expect(blur, findsNothing);
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    await t.tapAt(const Offset(1, 1));
    await t.pumpAndSettle();
    expect(result, isNull);
    expect(blur, findsNothing);
    expect(t.takeException(), isNull);
  });
}
